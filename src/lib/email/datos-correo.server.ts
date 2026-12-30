// Contenido de los correos que se envían desde la app, montado en el SERVIDOR a partir de la base (C1a, B-025).
// El navegador solo indica la plantilla, el documento y el destinatario; nunca el contenido. El cliente de
// Supabase que se recibe es el del usuario: la RLS limita la consulta a su empresa (si no ve el documento, null).
import type { SupabaseClient } from "@supabase/supabase-js";
import { datosFacturaPdf } from "@/lib/factura-pdf-datos";
import { fmtDate, fmtMoney } from "@/lib/format";

/** Plantillas que el navegador puede pedir, con el documento del que salen. */
export const PLANTILLAS_DESDE_APP = ["factura", "recibo-cobro"] as const;
export type PlantillaDesdeApp = (typeof PLANTILLAS_DESDE_APP)[number];

const METODOS: Record<string, string> = {
  efectivo: "Efectivo",
  transferencia: "Transferencia",
  deposito: "Depósito",
  cheque: "Cheque",
};

/** Datos de la plantilla "factura" (mismos campos que montaba antes el navegador). */
export async function datosCorreoFactura(
  sb: SupabaseClient<any, any>,
  facturaId: string,
): Promise<Record<string, unknown> | null> {
  const d = await datosFacturaPdf(sb, facturaId);
  if (!d) return null;
  const total = Number(d.total ?? 0);
  // Las facturas de contado nacen "pagada" sin cobro registrado (monto_pagado 0): lo resuelve datosFacturaPdf.
  const pagado = Number(d.montoPagado ?? 0);
  return {
    companyName: d.companyName,
    companyRnc: d.companyRnc,
    companyAddress: d.companyAddress,
    companyPhone: d.companyPhone,
    clientName: d.clienteNombre || "—",
    ncf: d.ncf,
    fechaEmision: d.fechaEmision,
    fechaVencimiento: d.fechaVencimiento,
    estado: d.estado,
    subtotal: fmtMoney(d.subtotal),
    descuento: Number(d.descuento ?? 0) > 0 ? fmtMoney(d.descuento) : null,
    itbis: fmtMoney(d.itbis ?? 0),
    total: fmtMoney(total),
    montoPagado: pagado > 0 ? fmtMoney(pagado) : null,
    saldoPendiente: total - pagado > 0 ? fmtMoney(total - pagado) : null,
    lineas: (d.lineas ?? []).map((l) => ({
      descripcion: l.descripcion,
      cantidad: Number(l.cantidad),
      subtotal: fmtMoney(l.subtotal),
    })),
  };
}

/** Datos de la plantilla "recibo-cobro" a partir del cobro (mismos campos que montaba el navegador). */
export async function datosCorreoRecibo(
  sb: SupabaseClient<any, any>,
  cobroId: string,
): Promise<Record<string, unknown> | null> {
  const { data: c } = await sb
    .from("cobros")
    .select(
      "id, monto, fecha, metodo, nota, banco_id, facturas(ncf, total, monto_pagado, clientes(razon_social))",
    )
    .eq("id", cobroId)
    .maybeSingle();
  if (!c) return null;
  const [{ data: tenantRows }, { data: banco }] = await Promise.all([
    sb.from("tenants").select("razon_social, rnc, direccion, telefono").limit(1),
    (c as any).banco_id
      ? sb
          .from("bancos")
          .select("nombre")
          .eq("id", (c as any).banco_id)
          .maybeSingle()
      : Promise.resolve({ data: null }),
  ]);
  const t: any = (tenantRows ?? [])[0] ?? {};
  const f: any = (c as any).facturas ?? {};
  const totalFact = Number(f.total ?? 0);
  const pendiente = Math.max(totalFact - Number(f.monto_pagado ?? 0), 0);
  return {
    companyName: t.razon_social ?? "Empresa",
    companyRnc: t.rnc ?? null,
    companyAddress: t.direccion ?? null,
    companyPhone: t.telefono ?? null,
    clientName: f.clientes?.razon_social ?? "Cliente",
    invoiceNcf: f.ncf,
    invoiceTotal: fmtMoney(totalFact),
    amountPaid: fmtMoney(Number((c as any).monto)),
    amountPending: fmtMoney(pendiente),
    paymentDate: fmtDate((c as any).fecha),
    paymentMethod: METODOS[(c as any).metodo] ?? (c as any).metodo,
    bankName: (banco as any)?.nombre ?? null,
    note: (c as any).nota || null,
    receiptNumber: `REC-${String((c as any).id ?? "")
      .slice(0, 8)
      .toUpperCase()}`,
  };
}

export async function datosCorreoDesdeApp(
  sb: SupabaseClient<any, any>,
  plantilla: PlantillaDesdeApp,
  documentoId: string,
) {
  return plantilla === "factura"
    ? datosCorreoFactura(sb, documentoId)
    : datosCorreoRecibo(sb, documentoId);
}
