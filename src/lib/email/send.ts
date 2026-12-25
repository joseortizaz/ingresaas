import { supabase } from "@/integrations/supabase/client";

export interface SendTransactionalEmailParams {
  templateName: string;
  recipientEmail: string;
  idempotencyKey?: string;
  templateData?: Record<string, any>;
  /** Solo con templateName "factura": el servidor genera y adjunta el PDF de esa factura (B-071). */
  adjuntarFacturaId?: string;
}

export async function sendTransactionalEmail(params: SendTransactionalEmailParams) {
  const { data: { session } } = await supabase.auth.getSession();
  const res = await fetch("/api/email/transactional/send", {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Authorization: `Bearer ${session?.access_token ?? ""}`,
    },
    body: JSON.stringify(params),
  });
  if (!res.ok) {
    const text = await res.text().catch(() => "");
    throw new Error(text || `Failed to send email (${res.status})`);
  }
  return res.json();
}