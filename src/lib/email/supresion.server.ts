// Supresiones por rebote o queja (S4, ADR-010), con la misma escritura que el original
// (suppressed_emails + email_send_log), pero a partir de los eventos de webhook de Resend.
import type { SupabaseClient } from "@supabase/supabase-js";

export type MotivoSupresion = "bounce" | "complaint";

export interface Supresion {
  email: string;
  reason: MotivoSupresion;
  message_id: string | null;
  metadata: Record<string, unknown>;
}

/**
 * Traduce un evento de Resend. Devuelve null si no suprime: otros eventos, o rebotes transitorios
 * (el original solo recibía rebotes permanentes: "Permanent bounce").
 */
export function supresionDeEventoResend(evento: any): Supresion[] | null {
  const tipo = evento?.type;
  const d = evento?.data ?? {};
  let reason: MotivoSupresion;
  if (tipo === "email.complained") reason = "complaint";
  else if (tipo === "email.bounced") {
    const t = String(d?.bounce?.type ?? "").toLowerCase();
    if (t && t !== "permanent") return null;
    reason = "bounce";
  } else return null;

  const para: string[] = Array.isArray(d.to) ? d.to : d.to ? [d.to] : [];
  const tags = d.tags;
  const messageId =
    (Array.isArray(tags)
      ? tags.find((t: any) => t?.name === "message_id")?.value
      : tags?.message_id) ?? null;
  const metadata = {
    proveedor: "resend",
    evento: tipo,
    email_id: d.email_id ?? null,
    bounce: d.bounce ?? null,
  };
  return para
    .filter(Boolean)
    .map((email) => ({ email: email.toLowerCase(), reason, message_id: messageId, metadata }));
}

const ESTADO: Record<MotivoSupresion, "bounced" | "complained"> = {
  bounce: "bounced",
  complaint: "complained",
};
const MENSAJE: Record<MotivoSupresion, string> = {
  bounce: "Permanent bounce — email address is invalid or rejected",
  complaint: "Spam complaint — recipient marked email as spam",
};

export async function registrarSupresion(
  supabase: SupabaseClient<any, any>,
  s: Supresion,
): Promise<void> {
  const { error } = await supabase
    .from("suppressed_emails")
    .upsert({ email: s.email, reason: s.reason, metadata: s.metadata }, { onConflict: "email" });
  if (error) throw new Error("No se pudo registrar la supresión");
  const { error: logError } = await supabase.from("email_send_log").insert({
    message_id: s.message_id,
    template_name: "system",
    recipient_email: s.email,
    status: ESTADO[s.reason],
    error_message: MENSAJE[s.reason],
    metadata: s.metadata,
  });
  if (logError)
    console.warn("[supresión] No se pudo escribir email_send_log", { code: logError.code });
}
