// Inspecciona el índice de la exportación de Lovable Cloud (.backup) SIN leer datos.
// Responde: ¿incluye las cuentas (auth.users con hash), las identidades y los factores 2FA?
// ¿Están las 45 tablas de la app? ¿Qué más trae?
//
// Uso: node infra/migracion/inspeccionar.mjs <ruta/al/archivo.backup>
import { args, fallar, indice, tablasPublic, TABLAS_AUTH, EXCLUIDAS_POR_DEFECTO } from "./lib.mjs";

const { pos } = args();
if (!pos[0]) fallar("uso: node infra/migracion/inspeccionar.mjs <archivo.backup>");
const { cab, entradas } = await indice(pos[0]);

console.log("== Archivo");
for (const k of ["Format", "Compression", "Dumped from database version", "Dumped by pg_dump version", "TOC Entries"]) console.log(`   ${k}: ${cab[k] ?? "?"}`);

const datos = entradas.filter((e) => e.tipo === "TABLE DATA");
const porEsquema = datos.reduce((a, e) => ((a[e.esquema] = (a[e.esquema] || 0) + 1), a), {});
console.log("\n== Tablas con datos por esquema");
for (const [s, n] of Object.entries(porEsquema).sort()) console.log(`   ${s}: ${n}`);

const auth = new Set(datos.filter((e) => e.esquema === "auth").map((e) => e.nombre));
console.log("\n== Cuentas de usuario (U-004)");
for (const t of TABLAS_AUTH) console.log(`   auth.${t}: ${auth.has(t) ? "SÍ" : "NO"}`);
const veredicto = TABLAS_AUTH.every((t) => auth.has(t))
  ? "Se pueden copiar las cuentas con su contraseña y su 2FA (plan A)."
  : auth.has("users") && auth.has("identities")
    ? "Se copian cuentas y contraseñas, pero NO los factores 2FA: los usuarios con 2FA tendrán que activarla de nuevo."
    : "NO trae las cuentas: hace falta el plan B (restablecimiento de contraseña). No sigas con la carga; avisa.";
console.log(`   → ${veredicto}`);

const esperadas = tablasPublic();
const pub = new Set(datos.filter((e) => e.esquema === "public").map((e) => e.nombre));
const faltan = esperadas.filter((t) => !pub.has(t));
const sobran = [...pub].filter((t) => !esperadas.includes(t));
console.log(`\n== Tablas de la app (public): ${esperadas.length - faltan.length} de ${esperadas.length}`);
if (faltan.length) console.log(`   faltan (sin datos en el archivo o inexistentes): ${faltan.join(", ")}`);
if (sobran.length) console.log(`   en el archivo pero no en el esquema propio: ${sobran.join(", ")}`);
console.log(`   excluidas por defecto en la carga (ADR-012): ${EXCLUIDAS_POR_DEFECTO.join(", ")}`);
const seq = entradas.filter((e) => e.tipo === "SEQUENCE SET" && e.esquema === "public").length;
console.log(`   secuencias de public con valor: ${seq}`);

const st = datos.filter((e) => e.esquema === "storage").map((e) => e.nombre);
console.log(`\n== Storage: ${st.length ? st.join(", ") : "sin tablas"} (los archivos NO van en el .backup: se descargan aparte)`);
const otros = Object.keys(porEsquema).filter((s) => !["public", "auth", "storage"].includes(s));
if (otros.length) console.log(`== Otros esquemas con datos (no se cargan): ${otros.join(", ")}`);
