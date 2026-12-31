import { describe, expect, it } from "vitest";
import {
  CONFIG_FISCAL_POR_DEFECTO as CFG,
  esPersonaFisica,
  opcionesItbis,
  retencionIsrSugerida,
} from "@/lib/fiscal";

// B-054: uso de la configuración fiscal de la empresa.

describe("opcionesItbis", () => {
  it("principal, reducida y exento, de mayor a menor", () => {
    expect(opcionesItbis(CFG)).toEqual([18, 16, 0]);
  });
  it("con otras tasas configuradas usa esas", () => {
    expect(opcionesItbis({ ...CFG, itbisPrincipal: 20, itbisReducida: 12 })).toEqual([20, 12, 0]);
  });
  it("conserva la tasa de una línea antigua aunque ya no esté en la configuración", () => {
    expect(opcionesItbis(CFG, 8)).toEqual([18, 16, 8, 0]);
    expect(opcionesItbis(CFG, 18)).toEqual([18, 16, 0]);
  });
});

describe("retencionIsrSugerida", () => {
  const base = { subtotal: 10000, cfg: CFG };
  it("persona física en servicios (02) o alquiler (03): 10 % del subtotal", () => {
    expect(
      retencionIsrSugerida({
        ...base,
        categoria: "02_trabajos_suministros",
        tipoDocumentoProveedor: "cedula",
      }),
    ).toEqual({ porcentaje: 10, monto: 1000 });
    expect(
      retencionIsrSugerida({
        ...base,
        categoria: "03_arrendamientos",
        tipoDocumentoProveedor: "rnc_persona",
        cfg: { ...CFG, retencionAlquileres: 15 },
      }),
    ).toEqual({ porcentaje: 15, monto: 1500 });
  });
  it("no aplica a empresas, a otras categorías, con 0 % ni sin importe", () => {
    const q = (extra: object) =>
      retencionIsrSugerida({
        ...base,
        categoria: "02_trabajos_suministros",
        tipoDocumentoProveedor: "cedula",
        ...extra,
      });
    expect(q({ tipoDocumentoProveedor: "rnc_empresa" })).toBeNull();
    expect(q({ categoria: "05_operacionales" })).toBeNull();
    expect(q({ cfg: { ...CFG, retencionServicios: 0 } })).toBeNull();
    expect(q({ subtotal: 0 })).toBeNull();
  });
  it("redondea a 2 decimales", () => {
    expect(
      retencionIsrSugerida({
        subtotal: 333.33,
        cfg: CFG,
        categoria: "02_trabajos_suministros",
        tipoDocumentoProveedor: "cedula",
      })?.monto,
    ).toBe(33.33);
  });
});

describe("esPersonaFisica", () => {
  it("cédula y RNC de persona sí; RNC de empresa o sin dato no", () => {
    expect([esPersonaFisica("cedula"), esPersonaFisica("rnc_persona")]).toEqual([true, true]);
    expect([esPersonaFisica("rnc_empresa"), esPersonaFisica(null)]).toEqual([false, false]);
  });
});
