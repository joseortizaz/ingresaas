// Biblioteca común de los scripts de migración de datos (S5, ADR-012).
//
// REGLA: estos scripts los ejecuta el usuario con los datos reales. NUNCA imprimen filas ni valores:
// solo nombres de tablas, números y códigos SQLSTATE. Cualquier salida de psql que no sea un recuento
// o un código de error se descarta sin mostrarla.
//
// Las herramientas de PostgreSQL (pg_restore, psql) se ejecutan en un contenedor de Docker, así que no
// hace falta instalarlas. La cadena de conexión del destino viaja en una variable de entorno, nunca en
// la línea de órdenes.
import { spawn, spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

const AQUI = path.dirname(fileURLToPath(import.meta.url));
export const ESQUEMA_BASE = path.join(AQUI, "..", "supabase", "migrations", "20261220000000_esquema_base.sql");

/** Tablas de auth que se copian: cuentas con su hash de contraseña, identidades y factores 2FA. */
export const TABLAS_AUTH = ["users", "identities", "mfa_factors"];
/** Excluidas por defecto (ADR-012): claves de API y secretos de webhook se regeneran; certificados e-CF fuera de la réplica. */
export const EXCLUIDAS_POR_DEFECTO = ["api_keys", "webhook_endpoints", "webhook_deliveries", "tenant_certificados_digitales"];

/** Las 45 tablas de public, leídas del esquema base. */
export function tablasPublic() {
  const sql = fs.readFileSync(ESQUEMA_BASE, "utf8");
  return [...sql.matchAll(/^CREATE TABLE public\.([a-z_0-9]+) \(/gm)].map((m) => m[1]).sort();
}

export function fallar(msg) { console.error(`ERROR: ${msg}`); process.exit(1); }

export function args(argv = process.argv.slice(2)) {
  const pos = []; const opc = {};
  for (const a of argv) {
    const m = a.match(/^--([a-z-]+)(?:=(.*))?$/);
    if (m) opc[m[1]] = m[2] ?? true; else pos.push(a);
  }
  return { pos, opc };
}

/** Imagen con pg_restore/psql 17: la de Supabase si ya está descargada; si no, postgres:17-alpine. */
export function imagenPg() {
  if (process.env.PG_IMAGE) return process.env.PG_IMAGE;
  const r = spawnSync("docker", ["images", "--format", "{{.Repository}}:{{.Tag}}"], { encoding: "utf8" });
  if (r.status !== 0) fallar("Docker no responde. Abre Docker Desktop y vuelve a intentarlo.");
  const sb = r.stdout.split(/\r?\n/).filter((x) => /supabase\/postgres:17\./.test(x)).sort().pop();
  return sb || "postgres:17-alpine";
}

/**
 * Ejecuta una orden en un contenedor efímero. `montajes`: [{ origen, destino }] (solo lectura).
 * `env`: nombres de variables de entorno que se pasan tal cual (su valor no aparece en la orden).
 */
export function docker(orden, { montajes = [], env = [], entrada = null } = {}) {
  const a = ["run", "--rm", "-i", "--add-host=host.docker.internal:host-gateway"];
  for (const m of montajes) a.push("--mount", `type=bind,source=${m.origen},target=${m.destino},readonly`);
  for (const e of env) a.push("-e", e);
  a.push("--entrypoint", "sh", imagenPg(), "-c", orden);
  return spawn("docker", a, { stdio: [entrada ? "pipe" : "ignore", "pipe", "pipe"], env: process.env });
}

export function recoger(proc) {
  return new Promise((ok) => {
    let out = "", err = "";
    proc.stdout.on("data", (d) => (out += d));
    proc.stderr.on("data", (d) => (err += d));
    proc.on("close", (code) => ok({ code, out, err }));
  });
}

/** Monta el archivo .backup y devuelve { montaje, ruta } dentro del contenedor. */
export function montarArchivo(archivo) {
  const abs = path.resolve(archivo);
  if (!fs.existsSync(abs) || !fs.statSync(abs).isFile()) fallar(`no existe el archivo ${abs}`);
  return { montaje: { origen: path.dirname(abs), destino: "/datos" }, ruta: `/datos/${path.basename(abs)}` };
}

/** Índice (TOC) del archivo: solo metadatos (tipo, esquema, nombre), nunca datos. */
export async function indice(archivo) {
  const { montaje, ruta } = montarArchivo(archivo);
  const r = await recoger(docker(`pg_restore -l '${ruta}'`, { montajes: [montaje] }));
  if (r.code !== 0) fallar(`pg_restore no pudo leer el índice: ${limpiarPgRestore(r.err)}`);
  const cab = {}; const entradas = [];
  for (const l of r.out.split(/\r?\n/)) {
    const c = l.match(/^;\s+(Archive created at|dbname|TOC Entries|Compression|Dump Version|Format|Dumped from database version|Dumped by pg_dump version):\s*(.*)$/);
    if (c) { cab[c[1]] = c[2].trim(); continue; }
    // "1234; 0 16789 TABLE DATA public facturas postgres"  ·  "567; 0 0 SEQUENCE SET public x_seq postgres"
    const m = l.match(/^(\d+);\s+\d+\s+\d+\s+(TABLE DATA|SEQUENCE SET|TABLE|SEQUENCE|[A-Z][A-Z ]*?)\s+(\S+)\s+(\S+)\s/);
    if (m) entradas.push({ linea: l, id: m[1], tipo: m[2], esquema: m[3], nombre: m[4] });
  }
  return { cab, entradas };
}

/** Mensajes de pg_restore: solo la primera línea de cada error, recortada (no contienen filas). */
export function limpiarPgRestore(err) {
  if (/bind source path does not exist/.test(err)) {
    return "Docker no ve la carpeta del archivo. Si la unidad (p. ej. V:) se montó después de abrir Docker Desktop, cierra Docker Desktop (Quit) y vuelve a abrirlo.";
  }
  return err.split(/\r?\n/).filter((l) => /pg_restore: (error|warning)|^docker: /.test(l)).map((l) => l.slice(0, 200)).slice(0, 5).join(" | ") || "(sin detalle)";
}

/**
 * Ejecuta SQL en el destino (DESTINO_DB_URL) y devuelve las filas como arrays (separador |).
 * SOLO para consultas que devuelven nombres y números.
 */
export async function consultar(sql) {
  exigirDestino();
  const p = docker(`exec psql "$DESTINO_DB_URL" -X -q -A -t -F '|' -v ON_ERROR_STOP=1 -v VERBOSITY=sqlstate`, { env: ["DESTINO_DB_URL"], entrada: true });
  p.stdin.end(sql);
  const r = await recoger(p);
  if (r.code !== 0) fallar(`la consulta al destino falló (${codigos(r.err).join(", ") || "sin código; revisa DESTINO_DB_URL"})`);
  return r.out.split(/\r?\n/).filter(Boolean).map((l) => l.split("|"));
}

/** Extrae solo los códigos SQLSTATE de la salida de error de psql (con VERBOSITY=sqlstate). */
export function codigos(err) {
  return [...new Set([...err.matchAll(/ERROR:\s+([0-9A-Z]{5})\b/g)].map((m) => m[1]))];
}

export function exigirDestino() {
  if (!process.env.DESTINO_DB_URL) fallar("falta la variable DESTINO_DB_URL (cadena de conexión del proyecto Supabase PROPIO; ver README).");
  if (/lovable/i.test(process.env.DESTINO_DB_URL)) fallar("DESTINO_DB_URL parece apuntar a Lovable Cloud: el destino debe ser el proyecto propio.");
}

export function dirTemporal() { return fs.mkdtempSync(path.join(os.tmpdir(), "ingresaas-migracion-")); }

/** SQL de conteo exacto, idéntico para el origen (editor SQL de Lovable) y el destino. */
export function sqlConteos() {
  const partes = tablasPublic().map((t) => `select 'public.${t}' as tabla, count(*) as filas from public.${t}`);
  partes.push(
    "select 'auth.users', count(*) from auth.users",
    "select 'auth.identities', count(*) from auth.identities",
    "select 'auth.mfa_factors (verificados)', count(*) from auth.mfa_factors where status = 'verified'",
    "select 'storage.objects ' || b.id, (select count(*) from storage.objects o where o.bucket_id = b.id) from storage.buckets b",
  );
  return `-- Conteos por tabla para S5 (solo números; ninguna fila). Ordenado por nombre.\nselect tabla, filas from (\n  ${partes.join("\n  union all ")}\n) c order by tabla;\n`;
}
