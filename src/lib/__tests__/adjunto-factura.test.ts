import { describe, expect, it } from "vitest";
import zlib from "node:zlib";
import { dimensionesImagen, imagenDesdeBytes } from "../imagen-bytes";
import { adjuntoFactura, nombreAdjunto } from "../email/adjunto-factura.server";
import { peticionResend } from "../email/proveedor.server";

// PNG real de 3×2 píxeles construido a mano (firma, IHDR, IDAT, IEND).
function png(w: number, h: number): Uint8Array {
  const crcTabla = Array.from({ length: 256 }, (_, n) => {
    let c = n;
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    return c >>> 0;
  });
  const crc = (b: Buffer) => {
    let c = 0xffffffff;
    for (const x of b) c = crcTabla[(c ^ x) & 0xff] ^ (c >>> 8);
    return (c ^ 0xffffffff) >>> 0;
  };
  const trozo = (tipo: string, datos: Buffer) => {
    const t = Buffer.from(tipo);
    const l = Buffer.alloc(4);
    l.writeUInt32BE(datos.length);
    const c = Buffer.alloc(4);
    c.writeUInt32BE(crc(Buffer.concat([t, datos])));
    return Buffer.concat([l, t, datos, c]);
  };
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(w, 0);
  ihdr.writeUInt32BE(h, 4);
  ihdr[8] = 8;
  ihdr[9] = 2;
  const filas = Buffer.concat(
    Array.from({ length: h }, () => Buffer.concat([Buffer.from([0]), Buffer.alloc(w * 3, 200)])),
  );
  return new Uint8Array(
    Buffer.concat([
      Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
      trozo("IHDR", ihdr),
      trozo("IDAT", zlib.deflateSync(filas)),
      trozo("IEND", Buffer.alloc(0)),
    ]),
  );
}

/** Cliente de Supabase simulado: responde con las filas dadas por tabla (o nada si la RLS no deja ver la factura). */
function sbFalso(f: Record<string, any> | null, logo?: Uint8Array) {
  const filas: Record<string, any> = {
    facturas: f,
    factura_lineas: [{ descripcion: "[SINT] Servicio", cantidad: 1, precio: 1000, subtotal: 1000 }],
    tenants: [
      { razon_social: "[SINT] Empresa", rnc: "101000001", logo_url: logo ? "t/logo.png" : null },
    ],
  };
  const consulta = (tabla: string) => {
    const r = { data: filas[tabla] };
    const q: any = {
      select: () => q,
      eq: () => q,
      limit: () => Promise.resolve(r),
      maybeSingle: () => Promise.resolve(r),
      then: (ok: any) => Promise.resolve(r).then(ok),
    };
    return q;
  };
  return {
    from: consulta,
    storage: {
      from: () => ({
        download: async () => ({ data: logo ? new Blob([logo as Uint8Array<ArrayBuffer>]) : null }),
      }),
    },
  } as any;
}
const FACTURA = {
  id: "f1",
  ncf: "B0100000042",
  fecha: "2026-12-20",
  fecha_vencimiento: null,
  condicion_pago: "contado",
  estado: "pagada",
  subtotal: 1000,
  descuento: 0,
  itbis: 180,
  total: 1180,
  monto_pagado: 0,
  clientes: { razon_social: "[SINT] Cliente" },
};

describe("PDF de la factura adjunto al correo (B-071)", () => {
  it("lee las dimensiones de PNG y JPEG sin APIs del navegador", () => {
    expect(dimensionesImagen(png(3, 2))).toEqual({ w: 3, h: 2, tipo: "png" });
    const jpeg = new Uint8Array([
      0xff, 0xd8, 0xff, 0xe0, 0, 4, 0, 0, 0xff, 0xc0, 0, 11, 8, 0, 50, 0, 80, 3, 0, 0, 0, 0,
    ]);
    expect(dimensionesImagen(jpeg)).toEqual({ w: 80, h: 50, tipo: "jpeg" });
    expect(dimensionesImagen(new Uint8Array([1, 2, 3]))).toBeNull();
    expect(imagenDesdeBytes(png(3, 2))?.data.startsWith("data:image/png;base64,")).toBe(true);
  });
  it("genera un PDF válido con el logo y lo nombra por el NCF", async () => {
    const a = await adjuntoFactura(sbFalso(FACTURA, png(3, 2)), "f1");
    expect(a?.filename).toBe("B0100000042.pdf");
    expect(Buffer.from(a!.content, "base64").subarray(0, 5).toString()).toBe("%PDF-");
  });
  it("sin acceso a la factura (RLS) no hay adjunto", async () => {
    expect(await adjuntoFactura(sbFalso(null), "f1")).toBeNull();
  });
  it("limpia el nombre del archivo", () => {
    expect(nombreAdjunto("../B01/000;1")).toBe("..B010001.pdf");
    expect(nombreAdjunto(null)).toBe("factura.pdf");
  });
  it("el adjunto llega a la petición a Resend", () => {
    const { init } = peticionResend(
      {
        to: "a@x.test",
        from: "IngreSaaS <noreply@ingresaas.net>",
        subject: "S",
        html: "<p/>",
        attachments: [{ filename: "B01.pdf", content: "JVBERi0=" }],
      },
      { RESEND_API_KEY: "re_x" },
    );
    expect(JSON.parse(init.body as string).attachments).toEqual([
      { filename: "B01.pdf", content: "JVBERi0=" },
    ]);
  });
});
