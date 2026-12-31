import { describe, expect, it } from "vitest";
import { calcularTotales } from "@/lib/totales";

// D1 (U-023): ITBIS después del descuento (mismo cálculo que la base).

describe("calcularTotales", () => {
  it("sin descuento: igual que antes", () => {
    expect(calcularTotales([{ cantidad: 2, precio: 500, tasa_itbis: 18 }], "monto", 0)).toEqual({
      subtotal: 1000,
      itbis: 180,
      descuento: 0,
      total: 1180,
    });
  });
  it("10 % de descuento: ITBIS sobre 900 (162) y total 1062", () => {
    const t = calcularTotales([{ cantidad: 1, precio: 1000, tasa_itbis: 18 }], "porcentaje", 10);
    expect(t.descuento).toBe(100);
    expect(t.itbis).toBeCloseTo(162, 10);
    expect(t.total).toBeCloseTo(1062, 10);
  });
  it("descuento por monto repartido entre líneas con tasas distintas", () => {
    // 600 al 18 % y 400 exento; descuento 100 → factor 0,9 → ITBIS 600·0,9·0,18 = 97,2
    const t = calcularTotales(
      [
        { cantidad: 1, precio: 600, tasa_itbis: 18 },
        { cantidad: 4, precio: 100, tasa_itbis: 0 },
      ],
      "monto",
      100,
    );
    expect(t.itbis).toBeCloseTo(97.2, 10);
    expect(t.total).toBeCloseTo(997.2, 10);
  });
  it("porcentaje con redondeo a 2 decimales, como calcular_descuento_abs", () => {
    expect(
      calcularTotales([{ cantidad: 1, precio: 333.33, tasa_itbis: 18 }], "porcentaje", 15)
        .descuento,
    ).toBe(50);
  });
  it("sin líneas: todo en cero", () => {
    expect(calcularTotales([], "monto", 0)).toEqual({
      subtotal: 0,
      itbis: 0,
      descuento: 0,
      total: 0,
    });
  });
});
