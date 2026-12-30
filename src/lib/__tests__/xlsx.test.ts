import { describe, expect, it } from "vitest";
import * as XLSX from "xlsx";

// C5a (B-010): xlsx pasa de 0.18.5 (npm, abandonada) a 0.20.3 (distribución oficial de SheetJS).
// Comprueba que las funciones que usa downloadXlsx (src/lib/dgii.ts) siguen generando el mismo libro.
describe("exportación a Excel con xlsx 0.20.3", () => {
  it("genera un libro con encabezados, filas y anchos de columna", () => {
    const encabezados = ["RNC", "NCF", "Monto"];
    const filas: (string | number)[][] = [
      ["999000101", "B0100000001", 1180],
      ["999000202", "B0200000002", 590.5],
    ];
    const ws = XLSX.utils.aoa_to_sheet([encabezados, ...filas]);
    ws["!cols"] = encabezados.map((h) => ({ wch: h.length + 2 }));
    const wb = XLSX.utils.book_new();
    XLSX.utils.book_append_sheet(wb, ws, "Reporte 606");
    const datos = XLSX.write(wb, { type: "array", bookType: "xlsx" }) as ArrayBuffer;

    const leido = XLSX.read(datos, { type: "array" });
    expect(leido.SheetNames).toEqual(["Reporte 606"]);
    const filasLeidas = XLSX.utils.sheet_to_json(leido.Sheets["Reporte 606"], { header: 1 });
    expect(filasLeidas).toEqual([encabezados, ...filas]);
  });
});
