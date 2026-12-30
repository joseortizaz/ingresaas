// Envío de un correo ya renderizado de la cola (S4, ADR-010).
//
// Envía por la API de Resend (ADR-016). Desde S7 es el único proveedor: sin RESEND_API_KEY no se envía.

/** Mensaje tal como lo guardan en la cola auth_emails / transactional_emails. */
export interface CorreoEnCola {
  run_id?: string;
  message_id?: string;
  to: string;
  from: string;
  sender_domain?: string;
  subject: string;
  html: string;
  text?: string;
  purpose?: string;
  label?: string;
  idempotency_key?: string;
  unsubscribe_token?: string;
  /** Adjuntos en base64 (B-071: PDF de la factura). */
  attachments?: { filename: string; content: string }[];
}

/** Error con estado HTTP y espera sugerida (status, retryAfterSeconds) que interpreta el procesador de la cola. */
export class ErrorEnvioCorreo extends Error {
  constructor(
    public readonly status: number,
    mensaje: string,
    public readonly retryAfterSeconds: number | null = null,
  ) {
    super(mensaje);
    this.name = "ErrorEnvioCorreo";
  }
}

/** Construye la petición a Resend. Exportada para las pruebas. */
export function peticionResend(
  m: CorreoEnCola,
  env: Record<string, string | undefined> = process.env,
) {
  const base = (env.EMAIL_UNSUBSCRIBE_BASE_URL || "https://ingresaas.net").replace(/\/$/, "");
  const headers: Record<string, string> = {};
  if (m.unsubscribe_token) {
    // RFC 8058 (baja en un clic): la ruta /email/unsubscribe ya acepta GET y POST con ?token=.
    headers["List-Unsubscribe"] =
      `<${base}/email/unsubscribe?token=${encodeURIComponent(m.unsubscribe_token)}>`;
    headers["List-Unsubscribe-Post"] = "List-Unsubscribe=One-Click";
  }
  const cuerpo: Record<string, unknown> = {
    from: env.EMAIL_FROM || m.from,
    to: [m.to],
    subject: m.subject,
    html: m.html,
    ...(m.text ? { text: m.text } : {}),
    ...(Object.keys(headers).length ? { headers } : {}),
    // message_id viaja como etiqueta para relacionar rebotes y quejas con email_send_log.
    ...(m.message_id ? { tags: [{ name: "message_id", value: m.message_id }] } : {}),
    ...(m.attachments?.length
      ? { attachments: m.attachments.map((a) => ({ filename: a.filename, content: a.content })) }
      : {}),
  };
  const idem = m.idempotency_key || m.message_id;
  return {
    url: `${(env.RESEND_API_URL || "https://api.resend.com").replace(/\/$/, "")}/emails`,
    init: {
      method: "POST",
      headers: {
        Authorization: `Bearer ${env.RESEND_API_KEY}`,
        "Content-Type": "application/json",
        ...(idem ? { "Idempotency-Key": idem } : {}),
      },
      body: JSON.stringify(cuerpo),
    } satisfies RequestInit,
  };
}

async function enviarPorResend(
  m: CorreoEnCola,
  env: Record<string, string | undefined>,
): Promise<void> {
  const { url, init } = peticionResend(m, env);
  const r = await fetch(url, init);
  if (r.ok) return;
  const texto = (await r.text().catch(() => "")).slice(0, 500);
  const ra = Number(r.headers.get("retry-after"));
  throw new ErrorEnvioCorreo(
    r.status,
    `Resend ${r.status}: ${texto}`,
    Number.isFinite(ra) && ra > 0 ? ra : null,
  );
}

export async function enviarCorreo(
  m: CorreoEnCola,
  env: Record<string, string | undefined> = process.env,
): Promise<void> {
  if (!env.RESEND_API_KEY)
    throw new ErrorEnvioCorreo(500, "Falta RESEND_API_KEY en el Worker", null);
  return enviarPorResend(m, env);
}
