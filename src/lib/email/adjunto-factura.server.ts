// PDF de la factura como adjunto del correo (B-071). Se genera en el servidor a partir de la base, con
// el cliente de Supabase del usuario que envía: si la RLS no le deja ver la factura, no hay adjunto.
// Así nadie puede adjuntar un archivo arbitrario a un correo que sale de noreply@ingresaas.net.
import type { Database } from "@/integrations/supabase/types";
import type { SupabaseClient } from "@supabase/supabase-js";
import { generateFacturaPdf } from "@/lib/factura-pdf";
import { datosFacturaPdf } from "@/lib/factura-pdf-datos";
import { imagenDesdeBytes } from "@/lib/imagen-bytes";

export interface AdjuntoCorreo {
  filename: string;
  /** Contenido en base64 (formato de la API de Resend). */
  content: string;
}

/** Tamaño máximo del PDF adjunto (bytes). Una factura con logo ocupa unos pocos cientos de KB. */
export const MAX_ADJUNTO = 4 * 1024 * 1024;

function aBase64(bytes: Uint8Array): string {
  let bin = "";
  for (let i = 0; i < bytes.length; i += 0x8000)
    bin += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  return btoa(bin);
}

/** Nombre de archivo seguro a partir del NCF (solo letras, dígitos, guion y punto). */
export function nombreAdjunto(ncf: string | null | undefined): string {
  const limpio = String(ncf ?? "")
    .replace(/[^A-Za-z0-9.-]/g, "")
    .slice(0, 40);
  return `${limpio || "factura"}.pdf`;
}

/** null si la factura no existe o el usuario no puede verla. Lanza si el PDF supera MAX_ADJUNTO. */
export async function adjuntoFactura(
  sbUsuario: SupabaseClient<Database>,
  facturaId: string,
): Promise<AdjuntoCorreo | null> {
  const datos = await datosFacturaPdf(sbUsuario, facturaId, {
    logo: async (ruta) => {
      const { data } = await sbUsuario.storage.from("tenant-assets").download(ruta);
      return data ? imagenDesdeBytes(new Uint8Array(await data.arrayBuffer())) : null;
    },
  });
  if (!datos) return null;
  const doc = await generateFacturaPdf(datos);
  const bytes = new Uint8Array(doc.output("arraybuffer"));
  if (bytes.length > MAX_ADJUNTO)
    throw new Error(`El PDF de la factura supera ${MAX_ADJUNTO} bytes`);
  return { filename: nombreAdjunto(datos.ncf), content: aBase64(bytes) };
}
