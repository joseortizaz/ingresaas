// Sube al bucket del proyecto PROPIO los archivos descargados de Lovable Cloud (More → Storage),
// conservando sus rutas relativas (que son las que guardan las tablas, p. ej. logos y firmas).
// Solo imprime recuentos y códigos HTTP; con --detalle, también las rutas que fallan.
//
// Uso: DESTINO_URL=https://<ref>.supabase.co DESTINO_SERVICE_ROLE_KEY=… \
//      node infra/migracion/subir-archivos.mjs <carpeta-del-bucket> <bucket> [--detalle]
//   <carpeta-del-bucket>: la carpeta cuyo contenido es la raíz del bucket (p. ej. la que contiene las
//   carpetas con el id de cada empresa).
import fs from "node:fs";
import path from "node:path";
import { args, fallar } from "./lib.mjs";

const { pos, opc } = args();
const [carpeta, bucket] = pos;
if (!carpeta || !bucket) fallar("uso: node infra/migracion/subir-archivos.mjs <carpeta-del-bucket> <bucket> [--detalle]");
const URL_ = process.env.DESTINO_URL?.replace(/\/$/, ""); const KEY = process.env.DESTINO_SERVICE_ROLE_KEY;
if (!URL_ || !KEY) fallar("faltan DESTINO_URL y DESTINO_SERVICE_ROLE_KEY (del proyecto PROPIO; ver README).");
if (/lovable/i.test(URL_)) fallar("DESTINO_URL parece de Lovable Cloud: el destino debe ser el proyecto propio.");
if (!fs.existsSync(carpeta) || !fs.statSync(carpeta).isDirectory()) fallar(`no existe la carpeta ${carpeta}`);

const TIPOS = { ".png": "image/png", ".jpg": "image/jpeg", ".jpeg": "image/jpeg", ".gif": "image/gif", ".webp": "image/webp", ".svg": "image/svg+xml", ".pdf": "application/pdf", ".p12": "application/x-pkcs12", ".pfx": "application/x-pkcs12", ".txt": "text/plain", ".json": "application/json" };
function* recorrer(dir) {
  for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
    const p = path.join(dir, e.name);
    if (e.isDirectory()) yield* recorrer(p);
    else if (e.isFile() && !/^(\.DS_Store|Thumbs\.db|desktop\.ini)$/i.test(e.name)) yield p;
  }
}

const archivos = [...recorrer(carpeta)];
console.log(`== ${archivos.length} archivos en la carpeta; subiendo a "${bucket}"`);
let ok = 0, bytes = 0; const fallos = {};
for (const a of archivos) {
  const rel = path.relative(carpeta, a).split(path.sep).join("/");
  const cuerpo = fs.readFileSync(a);
  // reintentos con espera ante errores 5xx o de red (hasta 5 intentos)
  let r;
  for (let intento = 1; intento <= 5; intento++) {
    r = await fetch(`${URL_}/storage/v1/object/${bucket}/${rel.split("/").map(encodeURIComponent).join("/")}`, {
      method: "POST",
      headers: { authorization: `Bearer ${KEY}`, apikey: KEY, "x-upsert": "true", "content-type": TIPOS[path.extname(a).toLowerCase()] || "application/octet-stream" },
      body: cuerpo,
    }).catch((e) => ({ status: `red:${e.code || "error"}` }));
    if (typeof r.status === "number" && r.status < 500) break;
    await new Promise((ok) => setTimeout(ok, 2000 * intento));
  }
  if (r.status === 200 || r.status === 201) { ok++; bytes += cuerpo.length; }
  else { (fallos[r.status] ||= []).push(rel); }
}
console.log(`== Subidos ${ok} de ${archivos.length} (${(bytes / 1048576).toFixed(1)} MB)`);
for (const [s, l] of Object.entries(fallos)) {
  console.log(`   HTTP ${s}: ${l.length} archivos`);
  if (opc.detalle) l.forEach((x) => console.log(`      ${x}`));
}
process.exit(Object.keys(fallos).length ? 1 : 0);
