import { createElement } from "react";
import { render } from "@react-email/components";
import { describe, expect, it } from "vitest";
import { generateReciboPdf } from "@/lib/recibo-pdf";
import { generateConducePdf } from "@/lib/conduce-pdf";
import { TEMPLATES } from "@/lib/email-templates/registry";

// C5e: PDF del recibo y del conduce, y plantillas de correo transaccional (asunto y cuerpo).
// jsPDF guarda el texto sin comprimir: se busca en la salida del documento.

const recibo = {
  companyName: "[SINT] Alfa SRL",
  companyRnc: "999000101",
  receiptNumber: "REC-ABCD1234",
  paymentDate: "10/03/2027",
  clientName: "[SINT] Cliente Uno",
  invoiceNcf: "B0100000007",
  invoiceTotal: "RD$ 1,180.00",
  amountPaid: "RD$ 500.00",
  amountPending: "RD$ 680.00",
  paymentMethod: "Transferencia",
  bankName: "Banco Ficticio",
  note: "Abono parcial",
};

describe("PDF del recibo", () => {
  it("incluye número, NCF, cliente, importes y método", async () => {
    const out = (await generateReciboPdf(recibo)).output();
    for (const t of [
      "REC-ABCD1234",
      "B0100000007",
      "Cliente Uno",
      "500.00",
      "680.00",
      "Transferencia",
      "Banco Ficticio",
    ])
      expect(out, t).toContain(t);
    expect(out).toContain("PAGADO");
  });
  it("marca el estado indicado (anulado)", async () => {
    const out = (await generateReciboPdf({ ...recibo, estado: "anulado" })).output();
    expect(out).toContain("ANULADO");
  });
});

describe("PDF del conduce", () => {
  it("incluye número, cliente, factura relacionada y las líneas", async () => {
    const doc = await generateConducePdf({
      conduce: {
        numero: "CD-000012",
        fecha: "2027-03-10",
        direccion_entrega: "Calle Entrega 5",
        transportista: "[SINT] Transportes",
        clientes: { razon_social: "[SINT] Cliente Dos", documento: "999300001" },
        facturas: { ncf: "B0100000009" },
      },
      lineas: [{ descripcion: "Caja de prueba", cantidad: 3, unidad: "caja" }],
      empresa: { razon_social: "[SINT] Alfa SRL", rnc: "999000101" },
    });
    const out = doc.output();
    for (const t of [
      "CONDUCE",
      "CD-000012",
      "Cliente Dos",
      "B0100000009",
      "Caja de prueba",
      "Calle Entrega 5",
    ])
      expect(out, t).toContain(t);
  });
});

describe("plantillas de correo transaccional", () => {
  const casos: [string, RegExp][] = [
    ["factura", /^Factura B0100000001/],
    ["recibo-cobro", /^Recibo de pago .*B0100000001/],
    ["recordatorio-cuota", /^Recordatorio: cuota .*vence pronto$/],
    ["aviso-mora", /^Aviso de atraso en el pago/],
  ];
  it.each(casos)("%s: asunto y cuerpo con los datos de ejemplo", async (nombre, asunto) => {
    const t = TEMPLATES[nombre];
    expect(t, nombre).toBeDefined();
    const datos = t.previewData ?? {};
    const s = typeof t.subject === "function" ? t.subject(datos) : t.subject;
    expect(s).toMatch(asunto);
    const html = await render(createElement(t.component, datos));
    expect(html).toContain("Cliente Ejemplo");
    expect(html).toContain(String(datos.invoiceNcf ?? datos.ncf));
  });
  it("sin datos no rompe el asunto", () => {
    for (const [nombre] of casos) {
      const t = TEMPLATES[nombre];
      const s = typeof t.subject === "function" ? t.subject({}) : t.subject;
      expect(typeof s).toBe("string");
      expect(s).not.toContain("undefined");
    }
  });
});
