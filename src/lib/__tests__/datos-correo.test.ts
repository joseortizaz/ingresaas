import { describe, expect, it } from "vitest";
import {
  datosCorreoFactura,
  datosCorreoRecibo,
  PLANTILLAS_DESDE_APP,
} from "../email/datos-correo.server";

/** Cliente simulado: filas por tabla (null = la RLS no deja ver el documento). */
function sbFalso(filas: Record<string, any>) {
  const consulta = (tabla: string) => {
    const r = { data: filas[tabla] ?? null };
    const q: any = {
      select: () => q,
      eq: () => q,
      limit: () => Promise.resolve(r),
      maybeSingle: () => Promise.resolve(r),
      then: (ok: any) => Promise.resolve(r).then(ok),
    };
    return q;
  };
  return { from: consulta } as any;
}
const TENANT = [
  {
    razon_social: "[SINT] Empresa",
    nombre_comercial: "[SINT] Comercial",
    rnc: "101000001",
    direccion: "Calle 1",
    telefono: "809-000-0000",
  },
];

describe("contenido de los correos montado en el servidor (C1a, B-025)", () => {
  it("solo factura y recibo-cobro se pueden pedir desde la app", () => {
    expect([...PLANTILLAS_DESDE_APP]).toEqual(["factura", "recibo-cobro"]);
  });
  it("factura: datos de la base, no del navegador", async () => {
    const d = await datosCorreoFactura(
      sbFalso({
        facturas: {
          id: "f",
          ncf: "B0200000009",
          fecha: "2026-12-20",
          fecha_vencimiento: null,
          condicion_pago: "credito",
          estado: "pendiente",
          subtotal: 1000,
          descuento: 0,
          itbis: 180,
          total: 1180,
          monto_pagado: 180,
          clientes: { razon_social: "[SINT] Cliente" },
        },
        factura_lineas: [
          { descripcion: "[SINT] Servicio", cantidad: 1, precio: 1000, subtotal: 1000 },
        ],
        tenants: TENANT,
      }),
      "f",
    );
    expect(d).toMatchObject({
      companyName: "[SINT] Comercial",
      clientName: "[SINT] Cliente",
      ncf: "B0200000009",
      descuento: null,
    });
    expect(String(d!.total)).toMatch(/1,180\.00/);
    expect(String(d!.saldoPendiente)).toMatch(/1,000\.00/);
    expect((d!.lineas as any[]).length).toBe(1);
  });
  it("recibo: datos del cobro y de su factura; número de recibo derivado del id", async () => {
    const d = await datosCorreoRecibo(
      sbFalso({
        cobros: {
          id: "abcdef12-0000-4000-8000-000000000000",
          monto: 500,
          fecha: "2026-12-21",
          metodo: "transferencia",
          nota: null,
          banco_id: null,
          facturas: {
            ncf: "B0100000003",
            total: 1180,
            monto_pagado: 500,
            clientes: { razon_social: "[SINT] Cliente" },
          },
        },
        tenants: TENANT,
      }),
      "abcdef12-0000-4000-8000-000000000000",
    );
    expect(d).toMatchObject({
      companyName: "[SINT] Empresa",
      invoiceNcf: "B0100000003",
      paymentMethod: "Transferencia",
      receiptNumber: "REC-ABCDEF12",
      bankName: null,
    });
    expect(String(d!.amountPending)).toMatch(/680\.00/);
  });
  it("sin acceso al documento (RLS) no hay correo", async () => {
    expect(await datosCorreoFactura(sbFalso({ tenants: TENANT }), "x")).toBeNull();
    expect(await datosCorreoRecibo(sbFalso({ tenants: TENANT }), "x")).toBeNull();
  });
});
