// Conteos exactos por tabla en el destino (solo números) y comparación con los del origen.
//
// Uso:
//   node infra/migracion/contar.mjs --sql                       → imprime la consulta (es la de conteos.sql)
//   DESTINO_DB_URL=… node infra/migracion/contar.mjs             → conteos del destino (tabla,filas)
//   DESTINO_DB_URL=… node infra/migracion/contar.mjs --comparar=conteos-origen.csv [--salida=destino.csv]
//
// conteos-origen: el resultado de conteos.sql en el editor SQL de Lovable Cloud, como CSV (tabla,filas,
// con o sin cabecera) o como el JSON que devuelve el editor ([{ "tabla": …, "filas": … }]).
import fs from "node:fs";
import { args, fallar, consultar, sqlConteos, EXCLUIDAS_POR_DEFECTO } from "./lib.mjs";

const { opc } = args();
if (opc.sql) { process.stdout.write(sqlConteos()); process.exit(0); }

const destino = new Map((await consultar(sqlConteos())).map(([t, n]) => [t, Number(n)]));
if (opc.salida) fs.writeFileSync(opc.salida, "tabla,filas\n" + [...destino].map(([t, n]) => `${t},${n}`).join("\n") + "\n");

if (!opc.comparar) {
  for (const [t, n] of destino) console.log(`${t},${n}`);
  process.exit(0);
}

const origen = new Map();
if (!fs.existsSync(opc.comparar)) {
  const alt = [".json", ".csv", ".md", ".json.txt", ".csv.txt", ".txt"].map((e) => opc.comparar.replace(/\.(json|csv|md|txt)(\.txt)?$/i, "") + e).filter((x) => fs.existsSync(x));
  fallar(`no existe ${opc.comparar}${alt.length ? `. ¿Quisiste decir ${alt.join(" o ")}?` : ""}`);
}
const texto = fs.readFileSync(opc.comparar, "utf8").replace(/^\uFEFF/, "");
// JSON tal como lo devuelve el editor SQL de Lovable Cloud: [{ "tabla": …, "filas": … }, …]
if (texto.trim().startsWith("[")) for (const x of JSON.parse(texto)) origen.set(String(x.tabla), Number(x.filas));
else for (const l of texto.split(/\r?\n/)) {
  // CSV (tabla,filas), separado por ; o tabulador, o tabla markdown (| tabla | filas |) en cualquier orden de columnas
  const celdas = l.replace(/"/g, "").split(/[,;\t|]/).map((c) => c.trim()).filter(Boolean);
  const t = celdas.find((c) => /^[a-z_]+\.[a-z_]/.test(c)); const n = celdas.find((c) => /^\d+$/.test(c));
  const m = t && n ? [null, t, n] : null;
  if (m) origen.set(m[1], Number(m[2]));
}
if (!origen.size) fallar(`no se encontraron filas "tabla,filas" en ${opc.comparar}`);

const excl = new Set(EXCLUIDAS_POR_DEFECTO.map((t) => `public.${t}`));
let iguales = 0, distintas = 0, esperadas = 0;
console.log(`${"tabla".padEnd(44)} ${"origen".padStart(9)} ${"destino".padStart(9)}`);
for (const t of [...new Set([...origen.keys(), ...destino.keys()])].sort()) {
  const o = origen.get(t), d = destino.get(t);
  let estado;
  if (o === d) { estado = "ok"; iguales++; }
  else if (/^storage\.objects database_export/.test(t) && d === undefined) { estado = "exportación de Lovable (no se migra)"; esperadas++; }
  else if (excl.has(t) && d === 0) { estado = "excluida (ADR-012)"; esperadas++; }
  else if (t.startsWith("storage.objects") && d !== undefined && o !== undefined) { estado = d < o ? "FALTAN archivos (sube los del bucket)" : "DISTINTO"; distintas++; }
  else { estado = "DISTINTO"; distintas++; }
  console.log(`${t.padEnd(44)} ${String(o ?? "—").padStart(9)} ${String(d ?? "—").padStart(9)}  ${estado}`);
}
console.log(`\n== ${iguales} iguales, ${esperadas} excluidas o no migrables a propósito, ${distintas} distintas`);
process.exit(distintas ? 1 : 0);
