import { supabase } from "@/integrations/supabase/client";

export interface SendTransactionalEmailParams {
  /** Plantillas permitidas desde la app: "factura" y "recibo-cobro" (C1a). */
  templateName: "factura" | "recibo-cobro";
  recipientEmail: string;
  /** Id de la factura o del cobro: el servidor monta el contenido desde la base. */
  documentoId: string;
}

export async function sendTransactionalEmail(params: SendTransactionalEmailParams) {
  const {
    data: { session },
  } = await supabase.auth.getSession();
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
