// Hook nativo "Send Email" de Supabase Auth (S4, ADR-010). Solo infraestructura propia: en Supabase propio
// se configura Auth → Hooks → Send Email (HTTPS) apuntando aquí, con el secreto en SEND_EMAIL_HOOK_SECRET.
// En producción (Lovable Cloud) el hook sigue llamando a /lovable/email/auth/webhook (ADR-014).
import { createClient } from "@supabase/supabase-js";
import { createFileRoute } from "@tanstack/react-router";
import { FirmaWebhookError, verificarWebhook } from "@/lib/email/firma-webhook.server";
import { correosDelHook, encolarCorreoAuth, type CargaHookEnvio } from "@/lib/email/correo-auth.server";

// Formato de error que espera Supabase Auth de un hook HTTP.
const errorHook = (http_code: number, message: string) =>
  Response.json({ error: { http_code, message } }, { status: http_code });

export const Route = createFileRoute("/api/auth/email-hook")({
  server: {
    handlers: {
      POST: async ({ request }) => {
        const secreto = process.env.SEND_EMAIL_HOOK_SECRET;
        const supabaseUrl = process.env.SUPABASE_URL;
        const serviceKey = process.env.SUPABASE_SERVICE_ROLE_KEY;
        if (!secreto || !supabaseUrl || !serviceKey) {
          console.error("[email-hook] Falta configuración del servidor");
          return errorHook(500, "Server configuration error");
        }

        const cuerpo = await request.text();
        try {
          await verificarWebhook(request.headers, cuerpo, secreto);
        } catch (e) {
          if (e instanceof FirmaWebhookError) {
            console.error("[email-hook] Firma rechazada", { codigo: e.codigo });
            return errorHook(401, "Invalid signature");
          }
          throw e;
        }

        let correos;
        try {
          correos = correosDelHook(JSON.parse(cuerpo) as CargaHookEnvio, supabaseUrl);
        } catch (e) {
          console.error("[email-hook] Carga no válida", { error: e instanceof Error ? e.message : String(e) });
          return errorHook(400, "Invalid webhook payload");
        }

        const supabase = createClient(supabaseUrl, serviceKey);
        const runId = request.headers.get("webhook-id") ?? crypto.randomUUID();
        try {
          for (const c of correos) await encolarCorreoAuth(supabase, c, runId);
        } catch (e) {
          console.error("[email-hook] No se pudo encolar", { error: e instanceof Error ? e.message : String(e) });
          return errorHook(500, "Failed to enqueue email");
        }
        return Response.json({});
      },
    },
  },
});
