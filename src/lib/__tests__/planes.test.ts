import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { describe, expect, it } from "vitest";
import { PLANES } from "../planes";

// C4 (B-055): los precios que se cobran los fija public.precio_plan en la base. La pantalla muestra los de
// planes.ts: si se cambia uno, hay que cambiar el otro (nueva migración) o el cliente vería un precio distinto.
const migracion = readFileSync(
  resolve(__dirname, "../../../infra/supabase/migrations/20261229160000_planes_facturas.sql"),
  "utf8",
);

function preciosDeLaBase(): Record<string, [number, number, number]> {
  const out: Record<string, [number, number, number]> = {};
  const re =
    /\('(\w+)'::public\.plan_codigo,\s*(\d+)::numeric,\s*(\d+)::numeric,\s*(\d+)::numeric\)/g;
  for (const m of migracion.matchAll(re)) out[m[1]] = [Number(m[2]), Number(m[3]), Number(m[4])];
  return out;
}

describe("precios de los planes", () => {
  it("planes.ts coincide con public.precio_plan", () => {
    const base = preciosDeLaBase();
    expect(Object.keys(base).sort()).toEqual(PLANES.map((p) => p.codigo).sort());
    for (const p of PLANES) {
      expect(base[p.codigo]).toEqual([p.precio, p.precioNomina, p.limiteFacturacion]);
    }
  });
});
