import { describe, expect, it } from "vitest";
import { buscarTerceros, etiquetaTercero, normalizar } from "@/lib/buscar-terceros";

// Buscador predictivo de clientes y proveedores.

const T = [
  { id: "1", nombre: "[SINT] Papelería Central SRL", documento: "131-00000-1" },
  { id: "2", nombre: "[SINT] José Pérez", documento: "001-1234567-8" },
  { id: "3", nombre: "[SINT] Servicios Pérez SA", documento: "101987654" },
  { id: "4", nombre: "[SINT] Sin documento", documento: null },
];
const ids = (r: { id: string }[]) => r.map((x) => x.id);

describe("buscarTerceros", () => {
  it("sin texto devuelve todos", () => {
    expect(ids(buscarTerceros(T, ""))).toEqual(["1", "2", "3", "4"]);
  });
  it("por nombre, sin acentos ni mayúsculas", () => {
    expect(ids(buscarTerceros(T, "perez"))).toEqual(["2", "3"]);
    expect(ids(buscarTerceros(T, "PAPELERIA"))).toEqual(["1"]);
  });
  it("por RNC o cédula, con o sin guiones", () => {
    expect(ids(buscarTerceros(T, "13100000"))).toEqual(["1"]);
    expect(ids(buscarTerceros(T, "001-123"))).toEqual(["2"]);
    expect(ids(buscarTerceros(T, "987654"))).toEqual(["3"]);
  });
  it("no busca documentos con menos de 3 dígitos (evita coincidencias sueltas)", () => {
    expect(ids(buscarTerceros(T, "01"))).toEqual([]);
  });
  it("primero los que empiezan por el texto", () => {
    const r = buscarTerceros(
      [
        { id: "a", nombre: "Banco Pérez" },
        { id: "b", nombre: "Pérez Banco" },
      ],
      "perez",
    );
    expect(ids(r)).toEqual(["b", "a"]);
  });
  it("respeta el límite", () => {
    expect(buscarTerceros(T, "", 2)).toHaveLength(2);
  });
});

describe("normalizar y etiqueta", () => {
  it("quita acentos y espacios de los extremos", () => {
    expect(normalizar("  José Ñandú ")).toBe("jose nandu");
  });
  it("nombre — documento, o solo el nombre", () => {
    expect(etiquetaTercero(T[0])).toBe("[SINT] Papelería Central SRL — 131-00000-1");
    expect(etiquetaTercero(T[3])).toBe("[SINT] Sin documento");
  });
});
