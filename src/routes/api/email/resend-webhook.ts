// Webhooks de Resend (rebotes y quejas) → lista de supresión (S4, ADR-010). Solo infraestructura propia.
// Se configura en Resend → Webhooks con los eventos email.bounced y email.complained; el secreto de firma
// (whsec_...) va en RESEND_WEBHOOK_SECRET. En producción sigue /lovable/email/suppression (ADR-014).
import { createClient } from "@supabase/supabase-js";
import { createFileRoute } from "@tanstack/react-router";
import { FirmaWebhookError, verificarWebhook } from "@/lib/email/firma-webhook.server";
import { registrarSupresion, supresionDeEventoResend } from "@/lib/email/supresion.server";

export const Route = createFileRoute("/api/email/resend-webhook")({
  server: {
    handlers: {
      POST: async ({ request }) => {
        const secreto = process.env.RESEND_WEBHOOK_SECRET;
        const supabaseUrl = process.env.SUPABASE_URL;
        const serviceKey = process.env.SUPABASE_SERVICE_ROLE_KEY;
        if (!secreto || !supabaseUrl || !serviceKey) {
          console.error("[resend-webhook] Falta configuración del servidor");
          return Response.json({ error: "Server configuration error" }, { status: 500 });
        }

        const cuerpo = await request.text();
        try {
          await verificarWebhook(request.headers, cuerpo, secreto);
        } catch (e) {
          if (e instanceof FirmaWebhookError) return Response.json({ error: "Invalid signature" }, { status: 401 });
          throw e;
        }

        let supresiones;
        try {
          supresiones = supresionDeEventoResend(JSON.parse(cuerpo));
        } catch {
          return Response.json({ error: "Invalid webhook payload" }, { status: 400 });
        }
        if (!supresiones) return Response.json({ success: true, ignored: true });

        const supabase = createClient(supabaseUrl, serviceKey);
        try {
          for (const s of supresiones) await registrarSupresion(supabase, s);
        } catch {
          return Response.json({ error: "Failed to write suppression" }, { status: 500 });
        }
        return Response.json({ success: true });
      },
    },
  },
});
