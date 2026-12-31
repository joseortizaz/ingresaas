// Datos del PDF de una factura a partir de la base (B-071). Los comparten el botón "Descargar PDF"
// (navegador) y el adjunto del correo (servidor), para que ambos PDF sean idénticos. El cliente de
// Supabase que se recibe es el del usuario: la RLS limita la consulta a su empresa.
import type { SupabaseClient } from "@supabase/supabase-js";
import type { Database } from "@/integrations/supabase/types";
import type { FacturaPdfData } from "@/lib/factura-pdf";
import type { ImagenPdf } from "@/lib/imagen-bytes";
import { fmtDate, condicionFacturaTexto } from "@/lib/format";

export interface OpcionesLogo {
  /** Navegador: URL firmada del logo. */
  logoUrl?: (ruta: string) => Promise<string | null>;
  /** Servidor: logo ya cargado. */
  logo?: (ruta: string) => Promise<ImagenPdf | null>;
}

export async function datosFacturaPdf(
  sb: SupabaseClient<Database>,
  facturaId: string,
  opciones: OpcionesLogo = {},
): Promise<FacturaPdfData | null> {
  const [{ data: f }, { data: lineas }, { data: tenantRows }] = await Promise.all([
    sb
      .from("facturas")
      .select("*, clientes(razon_social, documento, email, telefono, direccion)")
      .eq("id", facturaId)
      .maybeSingle(),
    sb
      .from("factura_lineas")
      .select("descripcion, cantidad, precio, subtotal")
      .eq("factura_id", facturaId),
    sb
      .from("tenants")
      .select("razon_social, nombre_comercial, rnc, direccion, telefono, logo_url")
      .limit(1),
  ]);
  if (!f) return null;
  const t = tenantRows?.[0];
  const c = f.clientes;
  let companyLogoUrl: string | null = null;
  let companyLogo: ImagenPdf | null = null;
  if (t?.logo_url) {
    if (opciones.logo) companyLogo = await opciones.logo(t.logo_url).catch(() => null);
    else if (opciones.logoUrl)
      companyLogoUrl = await opciones.logoUrl(t.logo_url).catch(() => null);
  }
  return {
    companyName: t?.nombre_comercial || t?.razon_social || "",
    companyRnc: t?.rnc,
    companyAddress: t?.direccion,
    companyPhone: t?.telefono,
    companyEmail: null,
    companyLogoUrl,
    companyLogo,
    ncf: f.ncf,
    fechaEmision: fmtDate(f.fecha),
    fechaVencimiento: f.fecha_vencimiento ? fmtDate(f.fecha_vencimiento) : null,
    condicionTexto: condicionFacturaTexto(f.condicion_pago, f.fecha, f.fecha_vencimiento),
    estado: f.estado,
    clienteNombre: c?.razon_social || "—",
    clienteDocumento: c?.documento,
    clienteEmail: c?.email,
    clienteTelefono: c?.telefono,
    clienteDireccion: c?.direccion,
    lineas: (lineas ?? []).map((l) => ({
      descripcion: l.descripcion,
      cantidad: Number(l.cantidad),
      precio: Number(l.precio),
      subtotal: Number(l.subtotal),
    })),
    subtotal: Number(f.subtotal),
    descuento: Number(f.descuento ?? 0),
    itbis: Number(f.itbis ?? 0),
    total: Number(f.total),
    // Las facturas de contado nacen "pagada" sin cobro registrado (monto_pagado 0).
    montoPagado: f.estado === "pagada" ? Number(f.total) : Number(f.monto_pagado ?? 0),
    saldoPendiente:
      f.estado === "pagada" ? 0 : Math.max(Number(f.total) - Number(f.monto_pagado ?? 0), 0),
  } as FacturaPdfData;
}
