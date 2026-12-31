// Correos de autenticación para el hook nativo "Send Email" de Supabase Auth (S4, ADR-010).
//
// Renderiza las plantillas de autenticación y las encola en auth_emails a partir del hook nativo "Send Email"
// de Supabase (S4). Desde B-070, en español y con el nombre IngreSaaS.

import * as React from "react";
import { render } from "@react-email/components";
import type { Database } from "@/integrations/supabase/types";
import type { SupabaseClient } from "@supabase/supabase-js";
import { SignupEmail } from "@/lib/email-templates/signup";
import { InviteEmail } from "@/lib/email-templates/invite";
import { MagicLinkEmail } from "@/lib/email-templates/magic-link";
import { RecoveryEmail } from "@/lib/email-templates/recovery";
import { EmailChangeEmail } from "@/lib/email-templates/email-change";
import { ReauthenticationEmail } from "@/lib/email-templates/reauthentication";

// En español y con el nombre IngreSaaS (B-070; el original estaba en inglés con el nombre antiguo).
export const ASUNTOS: Record<string, string> = {
  signup: "Confirma tu correo en IngreSaaS",
  invite: "Te han invitado a IngreSaaS",
  magiclink: "Tu enlace de acceso a IngreSaaS",
  recovery: "Restablece tu contraseña de IngreSaaS",
  email_change: "Confirma tu nuevo correo en IngreSaaS",
  reauthentication: "Tu código de verificación de IngreSaaS",
};

// Cada plantilla tiene sus propias props obligatorias y se elige por el tipo de correo en tiempo de ejecución.
// eslint-disable-next-line @typescript-eslint/no-explicit-any -- ver arriba
const PLANTILLAS: Record<string, React.ComponentType<any>> = {
  signup: SignupEmail,
  invite: InviteEmail,
  magiclink: MagicLinkEmail,
  recovery: RecoveryEmail,
  email_change: EmailChangeEmail,
  reauthentication: ReauthenticationEmail,
};

const SITE_NAME = "IngreSaaS";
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
export function urlVerificacion(
  supabaseUrl: string,
  tokenHash: string,
  tipo: string,
  redirectTo?: string,
): string {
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
    if (d.token_hash)
      out.push(uno(carga.user.email ?? carga.user.new_email, d.token_hash, d.token));
    if (!out.length) out.push(uno(carga.user.new_email, undefined, d.token));
    return out;
  }
  const para = carga.user.email;
  if (!para) throw new Error("La carga del hook no trae el correo del usuario");
  return [uno(para, d.token_hash, d.token)];
}

/** Renderiza un correo de autenticación: HTML, texto plano y asunto. */
export async function renderizarCorreoAuth(
  c: CorreoAuth,
): Promise<{ html: string; text: string; asunto: string }> {
  const elemento = React.createElement(PLANTILLAS[c.tipo], c.props);
  return {
    html: await render(elemento),
    text: await render(elemento, { plainText: true }),
    asunto: ASUNTOS[c.tipo],
  };
}

/** Renderiza y encola un correo de autenticación. */
export async function encolarCorreoAuth(
  supabase: SupabaseClient<Database>,
  c: CorreoAuth,
  runId: string,
): Promise<void> {
  const { html, text } = await renderizarCorreoAuth(c);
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
