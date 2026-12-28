// Carga los datos de la exportación de Lovable Cloud (.backup) en el proyecto Supabase PROPIO.
//
// - Copia auth.users, auth.identities y auth.mfa_factors (contraseñas y 2FA) y las tablas de public,
//   con los valores de las secuencias. No toca el esquema: el destino ya lo tiene (supabase db push).
// - Todo va en UNA transacción con los disparadores desactivados (session_replication_role = replica):
//   si algo falla no queda nada a medias, y no se disparan altas de empresas ni correos.
// - Antes de cargar vacía las tablas de public del destino (las migraciones siembran algunas filas).
//   Si el destino ya tiene empresas o cuentas, se niega salvo que pases --vaciar.
// - Solo imprime nombres de tablas, recuentos y códigos SQLSTATE.
//
// Uso:  DESTINO_DB_URL=… node infra/migracion/cargar.mjs <archivo.backup> [--vaciar] [--incluir=t1,t2] [--sin=t1,t2]
//   --incluir: carga también tablas excluidas por defecto (p. ej. --incluir=api_keys,webhook_endpoints)
//   --sin:     no carga estas tablas de public
import fs from "node:fs";
import path from "node:path";
import {
  args, fallar, indice, tablasPublic, TABLAS_AUTH, EXCLUIDAS_POR_DEFECTO, docker, recoger, montarArchivo,
  consultar, codigos, exigirDestino, dirTemporal, limpiarPgRestore,
} from "./lib.mjs";

const { pos, opc } = args();
if (!pos[0]) fallar("uso: DESTINO_DB_URL=… node infra/migracion/cargar.mjs <archivo.backup> [--vaciar] [--incluir=…] [--sin=…]");
exigirDestino();
const lista = (v) => (typeof v === "string" ? v.split(",").map((x) => x.trim()).filter(Boolean) : []);
const incluir = lista(opc.incluir); const sin = lista(opc.sin);
const excluidas = new Set([...EXCLUIDAS_POR_DEFECTO.filter((t) => !incluir.includes(t)), ...sin]);
const esperadas = tablasPublic();

// 1. Qué cargar, según el índice del archivo
const { entradas } = await indice(pos[0]);
const selec = entradas.filter((e) =>
  (e.tipo === "TABLE DATA" && e.esquema === "auth" && TABLAS_AUTH.includes(e.nombre)) ||
  (e.tipo === "TABLE DATA" && e.esquema === "public" && esperadas.includes(e.nombre) && !excluidas.has(e.nombre)) ||
  (e.tipo === "SEQUENCE SET" && e.esquema === "public"));
const authEn = TABLAS_AUTH.filter((t) => selec.some((e) => e.esquema === "auth" && e.nombre === t));
if (!authEn.includes("users")) fallar("el archivo no trae auth.users: no se puede cargar sin las cuentas (plan B de ADR-012). Ejecuta inspeccionar.mjs.");
const tablas = selec.filter((e) => e.tipo === "TABLE DATA");
console.log(`== Se cargarán ${tablas.length} tablas (${authEn.length} de auth, ${tablas.length - authEn.length} de public) y ${selec.length - tablas.length} secuencias`);
console.log(`   excluidas: ${[...excluidas].sort().join(", ") || "ninguna"}`);

// 2. Comprobaciones previas en el destino
// Tablas reales (no vistas) de public en el destino: se vacían TODAS, también las añadidas después del esquema base
// (p. ej. invitaciones_miembro, que referencia a tenants: sin ella, TRUNCATE falla con 0A000).
const tablasDestino = (await consultar("select table_name from information_schema.tables where table_schema = 'public' and table_type = 'BASE TABLE' order by 1;")).map((f) => f[0]);
const existentes = new Set(tablasDestino);
const faltan = esperadas.filter((t) => !existentes.has(t));
if (faltan.length) fallar(`el destino no tiene el esquema completo (faltan ${faltan.length} tablas, p. ej. ${faltan.slice(0, 3).join(", ")}). Aplica antes las migraciones de infra/.`);
const [[nEmp, nCtas]] = await consultar("select (select count(*) from public.tenants), (select count(*) from auth.users);");
console.log(`== Destino: esquema completo; ${nEmp} empresas y ${nCtas} cuentas antes de cargar`);
if ((Number(nEmp) > 0 || Number(nCtas) > 0) && !opc.vaciar) fallar("el destino ya tiene datos. Si es un ensayo que quieres repetir, vuelve a ejecutar con --vaciar (BORRA todo lo del destino).");

// 3. Lista de entradas para pg_restore (solo metadatos) en un directorio temporal
const tmp = dirTemporal();
fs.writeFileSync(path.join(tmp, "lista.txt"), selec.map((e) => e.linea).join("\n") + "\n");
const { montaje, ruta } = montarArchivo(pos[0]);

// 4. Una sola sesión: vaciar + cargar + confirmar
const vaciar = [
  `TRUNCATE ${tablasDestino.map((t) => `public.${t}`).join(", ")};`,
  "DELETE FROM auth.mfa_factors; DELETE FROM auth.identities; DELETE FROM auth.users;",
].join("\n");
const t0 = Date.now();
const restore = docker(`exec pg_restore --data-only --no-owner --no-privileges -L /lista/lista.txt -f - '${ruta}'`,
  { montajes: [montaje, { origen: tmp, destino: "/lista" }] });
const psql = docker(`exec psql "$DESTINO_DB_URL" -X -v ON_ERROR_STOP=1 -v VERBOSITY=sqlstate -v SHOW_CONTEXT=never`, { env: ["DESTINO_DB_URL"], entrada: true });
psql.stdin.on("error", () => {});
psql.stdin.write(`\\set ON_ERROR_STOP 1\nBEGIN;\nSET LOCAL session_replication_role = replica;\n${vaciar}\n`);
restore.stdout.pipe(psql.stdin, { end: false });
const rRestore = recoger(restore);
restore.stdout.on("end", () => psql.stdin.end("\nCOMMIT;\n"));
const [rr, rp] = await Promise.all([rRestore, recoger(psql)]);
fs.rmSync(tmp, { recursive: true, force: true });

// 5. Informe: un "COPY n" por tabla, en el orden de la lista
const copias = [...rp.out.matchAll(/^COPY (\d+)$/gm)].map((m) => Number(m[1]));
const nombres = tablas.map((e) => `${e.esquema}.${e.nombre}`);
const ok = rp.code === 0 && rr.code === 0 && /^COMMIT$/m.test(rp.out) && copias.length === nombres.length;
console.log("\n== Filas cargadas por tabla");
nombres.forEach((n, i) => console.log(`   ${n.padEnd(42)} ${i < copias.length ? copias[i] : i === copias.length && !ok ? "FALLÓ aquí" : "—"}`));
if (!ok) {
  const cod = codigos(rp.err);
  console.log(`\nERROR: carga cancelada, el destino queda como estaba (transacción revertida).`);
  console.log(`   códigos SQLSTATE: ${cod.join(", ") || "ninguno"}; pg_restore: ${rr.code === 0 ? "ok" : limpiarPgRestore(rr.err)}`);
  console.log("   Comparte solo estas líneas. Guía de códigos en infra/migracion/README.md.");
  process.exit(1);
}
console.log(`\n== Carga confirmada en ${Math.round((Date.now() - t0) / 1000)} s: ${copias.reduce((a, b) => a + b, 0)} filas en ${copias.length} tablas.`);
console.log("   Siguiente: node infra/migracion/contar.mjs --comparar=<conteos-origen.csv>");
