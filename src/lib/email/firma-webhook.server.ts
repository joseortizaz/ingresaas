// Verificación de firmas "Standard Webhooks" (S4, ADR-010).
//
// La usan el hook nativo "Send Email" de Supabase Auth (cabeceras webhook-*) y los webhooks de
// Resend, que firma con Svix (mismo esquema, cabeceras svix-*).
//
// Esquema: firma = base64(HMAC-SHA256(secreto, `${id}.${timestamp}.${cuerpo}`)); la cabecera de firma
// lleva una o varias entradas "v1,<firma>" separadas por espacios. El secreto se entrega como
// "whsec_<base64>" o "v1,whsec_<base64>".

export const TOLERANCIA_SEGUNDOS = 5 * 60;

export class FirmaWebhookError extends Error {
  constructor(
    public readonly codigo:
      | "sin_cabeceras"
      | "marca_de_tiempo"
      | "firma_invalida"
      | "secreto_invalido",
    mensaje: string,
  ) {
    super(mensaje);
    this.name = "FirmaWebhookError";
  }
}

function base64ABytes(b64: string): Uint8Array<ArrayBuffer> {
  const bin = atob(b64);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}

function bytesABase64(bytes: ArrayBuffer): string {
  let bin = "";
  const u = new Uint8Array(bytes);
  for (let i = 0; i < u.length; i++) bin += String.fromCharCode(u[i]);
  return btoa(bin);
}

function igualesEnTiempoConstante(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let r = 0;
  for (let i = 0; i < a.length; i++) r |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return r === 0;
}

export function claveDelSecreto(secreto: string): Uint8Array<ArrayBuffer> {
  const limpio = secreto
    .trim()
    .replace(/^v1,/, "")
    .replace(/^whsec_/, "");
  if (!limpio) throw new FirmaWebhookError("secreto_invalido", "Secreto de webhook vacío");
  try {
    return base64ABytes(limpio);
  } catch {
    throw new FirmaWebhookError("secreto_invalido", "Secreto de webhook con formato no válido");
  }
}

export async function firmar(
  secreto: string,
  id: string,
  timestamp: string,
  cuerpo: string,
): Promise<string> {
  const clave = await crypto.subtle.importKey(
    "raw",
    claveDelSecreto(secreto),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const firma = await crypto.subtle.sign(
    "HMAC",
    clave,
    new TextEncoder().encode(`${id}.${timestamp}.${cuerpo}`),
  );
  return bytesABase64(firma);
}

/**
 * Verifica la firma y devuelve el cuerpo ya leído. Acepta cabeceras webhook-* (Supabase) o svix-* (Resend).
 * `ahora` (segundos) solo para pruebas.
 */
export async function verificarWebhook(
  cabeceras: Headers,
  cuerpo: string,
  secreto: string,
  ahora: number = Math.floor(Date.now() / 1000),
): Promise<void> {
  const id = cabeceras.get("webhook-id") ?? cabeceras.get("svix-id");
  const ts = cabeceras.get("webhook-timestamp") ?? cabeceras.get("svix-timestamp");
  const firmas = cabeceras.get("webhook-signature") ?? cabeceras.get("svix-signature");
  if (!id || !ts || !firmas)
    throw new FirmaWebhookError("sin_cabeceras", "Faltan cabeceras de firma");

  const t = Number(ts);
  if (!Number.isFinite(t) || Math.abs(ahora - t) > TOLERANCIA_SEGUNDOS) {
    throw new FirmaWebhookError("marca_de_tiempo", "Marca de tiempo ausente o fuera de tolerancia");
  }

  const esperada = await firmar(secreto, id, ts, cuerpo);
  const valida = firmas
    .split(" ")
    .map((e) => e.trim())
    .filter((e) => e.startsWith("v1,"))
    .some((e) => igualesEnTiempoConstante(e.slice(3), esperada));
  if (!valida) throw new FirmaWebhookError("firma_invalida", "Firma no válida");
}
