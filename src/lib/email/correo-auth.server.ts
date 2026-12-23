// Correos de autenticación para el hook nativo "Send Email" de Supabase Auth (S4, ADR-010).
//
// Reproduce lo que hace src/routes/lovable/email/auth/webhook.ts (mismas plantillas, asuntos, remitente y
// cola auth_emails), pero a partir del formato nativo del hook de Supabase en vez del de Lovable.
// La ruta de Lovable sigue intacta para producción hasta el corte (ADR-014).

import * as React from "react";
import { render } from "@react-email/components";
import type { SupabaseClient } from "@supabase/supabase-js";
import { SignupEmail } from "@/lib/email-templates/signup";
import { InviteEmail } from "@/lib/email-templates/invite";
import { MagicLinkEmail } from "@/lib/email-templates/magic-link";
import { RecoveryEmail } from "@/lib/email-templates/recovery";
import { EmailChangeEmail } from "@/lib/email-templates/email-change";
import { ReauthenticationEmail } from "@/lib/email-templates/reauthentication";

// Igual que en la ruta de Lovable (réplica).
export const ASUNTOS: Record<string, string> = {
  signup: "Confirm your email",
  invite: "You've been invited",
  magiclink: "Your login link",
  recovery: "Reset your password",
  email_change: "Confirm your new email",
  reauthentication: "Your verification code",
};

const PLANTILLAS: Record<string, React.ComponentType<any>> = {
  signup: SignupEmail,
  invite: InviteEmail,
  magiclink: MagicLinkEmail,
  recovery: RecoveryEmail,
  email_change: EmailChangeEmail,
  reauthentication: ReauthenticationEmail,
};

const SITE_NAME = "balanceactivo";
const SENDER_DOMAIN = "notify.ingresaas.net";
const ROOT_DOMAIN = "ingresaas.net";
const FROM_DOMAIN = "ingresaas.net";

/** Carga del hook "Send Email" de Supabase Auth (campos que se usan). */
export interface CargaHookEnvio {
  user: { email?: string; new_email?: string };
  email_data: {
    token?: string;
    token_hash?: string;
    redirect_to?: string;
    email_action_type: string;
    site_url?: string;
    token_new?: string;
    token_hash_new?: string;
  };
}

export interface CorreoAuth {
  tipo: string;
  para: string;
  props: Record<string, unknown>;
}

/** Enlace de verificación de Supabase Auth (GET /auth/v1/verify). */
export function urlVerificacion(supabaseUrl: string, tokenHash: string, tipo: string, redirectTo?: string): string {
  const u = new URL("/auth/v1/verify", supabaseUrl);
  u.searchParams.set("token", tokenHash);
  u.searchParams.set("type", tipo);
  if (redirectTo) u.searchParams.set("redirect_to", redirectTo);
  return u.toString();
}

/**
 * Traduce la carga del hook a uno o dos correos. En el cambio de correo con doble confirmación Supabase
 * envía dos tokens: token_hash_new para la dirección nueva y token_hash para la actual.
 */
export function correosDelHook(carga: CargaHookEnvio, supabaseUrl: string): CorreoAuth[] {
  const d = carga.email_data;
  const tipo = d.email_action_type;
  if (!PLANTILLAS[tipo]) throw new Error(`Tipo de correo desconocido: ${tipo}`);
  const base = {
    siteName: SITE_NAME,
    siteUrl: `https://${ROOT_DOMAIN}`,
    oldEmail: carga.user.email,
    newEmail: carga.user.new_email,
  };
  const uno = (para: string, hash: string | undefined, token: string | undefined): CorreoAuth => ({
    tipo,
    para,
    props: {
      ...base,
      recipient: para,
      email: para,
      token,
      confirmationUrl: hash ? urlVerificacion(supabaseUrl, hash, tipo, d.redirect_to) : undefined,
    },
  });

  if (tipo === "email_change" && carga.user.new_email) {
    const out: CorreoAuth[] = [];
    if (d.token_hash_new) out.push(uno(carga.user.new_email, d.token_hash_new, d.token_new));
    if (d.token_hash) out.push(uno(carga.user.email ?? carga.user.new_email, d.token_hash, d.token));
    if (!out.length) out.push(uno(carga.user.new_email, undefined, d.token));
    return out;
  }
  const para = carga.user.email;
  if (!para) throw new Error("La carga del hook no trae el correo del usuario");
  return [uno(para, d.token_hash, d.token)];
}

/** Renderiza y encola un correo de autenticación (mismo formato que la ruta de Lovable). */
export async function encolarCorreoAuth(supabase: SupabaseClient<any, any>, c: CorreoAuth, runId: string): Promise<void> {
  const elemento = React.createElement(PLANTILLAS[c.tipo], c.props);
  const html = await render(elemento);
  const text = await render(elemento, { plainText: true });
  const messageId = crypto.randomUUID();

  await supabase.from("email_send_log").insert({
    message_id: messageId,
    template_name: c.tipo,
    recipient_email: c.para,
    status: "pending",
  });

  const { error } = await supabase.rpc("enqueue_email", {
    queue_name: "auth_emails",
    payload: {
      run_id: runId,
      message_id: messageId,
      to: c.para,
      from: `${SITE_NAME} <noreply@${FROM_DOMAIN}>`,
      sender_domain: SENDER_DOMAIN,
      subject: ASUNTOS[c.tipo] || "Notification",
      html,
      text,
      purpose: "transactional",
      label: c.tipo,
      queued_at: new Date().toISOString(),
    },
  });

  if (error) {
    await supabase.from("email_send_log").insert({
      message_id: messageId,
      template_name: c.tipo,
      recipient_email: c.para,
      status: "failed",
      error_message: "Failed to enqueue email",
    });
    throw new Error("No se pudo encolar el correo de autenticación");
  }
}
