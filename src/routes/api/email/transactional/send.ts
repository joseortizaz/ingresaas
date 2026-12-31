import * as React from "react";
import { render } from "@react-email/components";
import { createClient } from "@supabase/supabase-js";
import { createFileRoute } from "@tanstack/react-router";
import { TEMPLATES } from "@/lib/email-templates/registry";
import { adjuntoFactura, type AdjuntoCorreo } from "@/lib/email/adjunto-factura.server";
import {
  datosCorreoDesdeApp,
  PLANTILLAS_DESDE_APP,
  type PlantillaDesdeApp,
} from "@/lib/email/datos-correo.server";

// Configuration baked in at scaffold time
const SITE_NAME = "IngreSaaS";
// SENDER_DOMAIN: dato heredado que viaja en el mensaje de la cola; con Resend no se usa (el remitente lo fija EMAIL_FROM).
const SENDER_DOMAIN = "notify.ingresaas.net";
// FROM_DOMAIN is the domain shown in the From: header (e.g., "example.com").
// Can be the root domain when display_from_root is enabled — this is cosmetic only.
const FROM_DOMAIN = "ingresaas.net";

function redactEmail(email: string | null | undefined): string {
  if (!email) return "***";
  const [localPart, domain] = email.split("@");
  if (!localPart || !domain) return "***";
  return `${localPart[0]}***@${domain}`;
}

// Generate a cryptographically random 32-byte hex token
function generateToken(): string {
  const bytes = new Uint8Array(32);
  crypto.getRandomValues(bytes);
  return Array.from(bytes)
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

export const Route = createFileRoute("/api/email/transactional/send")({
  server: {
    handlers: {
      POST: async ({ request }) => {
        const supabaseUrl = import.meta.env.VITE_SUPABASE_URL;
        const supabaseServiceKey = process.env.SUPABASE_SERVICE_ROLE_KEY;

        if (!supabaseUrl || !supabaseServiceKey) {
          console.error("Missing required environment variables");
          return Response.json({ error: "Server configuration error" }, { status: 500 });
        }

        // Verify the caller has a valid Supabase auth token.
        // In TanStack, there is no Supabase gateway — we validate the JWT ourselves.
        const authHeader = request.headers.get("Authorization");
        if (!authHeader?.startsWith("Bearer ")) {
          return Response.json({ error: "Unauthorized" }, { status: 401 });
        }

        const token = authHeader.slice("Bearer ".length).trim();
        const supabase = createClient(supabaseUrl, supabaseServiceKey);
        const {
          data: { user },
          error: authError,
        } = await supabase.auth.getUser(token);

        if (authError || !user) {
          return Response.json({ error: "Unauthorized" }, { status: 401 });
        }

        // C1a (B-025): el navegador solo indica plantilla, documento y destinatario. El contenido lo monta el
        // servidor desde la base con la sesión del usuario (RLS); cualquier templateData recibido se ignora.
        const messageId = crypto.randomUUID();
        // Cuerpo JSON sin validar: cada campo se comprueba antes de usarlo.
        let body: {
          templateName?: unknown;
          documentoId?: unknown;
          adjuntarFacturaId?: unknown;
          recipientEmail?: unknown;
        } | null;
        try {
          body = await request.json();
        } catch {
          return Response.json({ error: "Invalid JSON in request body" }, { status: 400 });
        }
        const templateName = typeof body?.templateName === "string" ? body.templateName : "";
        const documentoId = body?.documentoId ?? body?.adjuntarFacturaId;
        const recipientEmail: string = String(body?.recipientEmail ?? "").trim();
        if (!(PLANTILLAS_DESDE_APP as readonly string[]).includes(templateName)) {
          return Response.json({ error: "Plantilla no permitida desde la app" }, { status: 403 });
        }
        if (typeof documentoId !== "string" || !/^[0-9a-f-]{36}$/i.test(documentoId)) {
          return Response.json({ error: "documentoId es obligatorio" }, { status: 400 });
        }
        if (
          recipientEmail.length > 254 ||
          !/^[^\s@,;<>]+@[^\s@,;<>]+\.[^\s@,;<>]+$/.test(recipientEmail)
        ) {
          return Response.json({ error: "Correo de destino no válido" }, { status: 400 });
        }
        const idempotencyKey = `${templateName}:${documentoId}:${recipientEmail.toLowerCase()}`;

        // Límites de frecuencia por usuario y por empresa (falla cerrado: si no se puede comprobar, no se envía).
        const sbUsuario = createClient(supabaseUrl, import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY, {
          global: { headers: { Authorization: `Bearer ${token}` } },
          auth: { persistSession: false, autoRefreshToken: false },
        });
        const { data: perfil } = await sbUsuario
          .from("profiles")
          .select("tenant_id")
          .eq("id", user.id)
          .maybeSingle();
        const limiteHora = Number(process.env.EMAIL_LIMITE_USUARIO_HORA) || 60;
        const limiteDia = Number(process.env.EMAIL_LIMITE_EMPRESA_DIA) || 500;
        const [porUsuario, porEmpresa] = await Promise.all([
          supabase.rpc("consumir_limite", {
            _clave: `correo:usuario:${user.id}`,
            _max: limiteHora,
            _ventana_segundos: 3600,
          }),
          supabase.rpc("consumir_limite", {
            _clave: `correo:empresa:${perfil?.tenant_id ?? user.id}`,
            _max: limiteDia,
            _ventana_segundos: 86400,
          }),
        ]);
        if (porUsuario.error || porEmpresa.error) {
          console.error("No se pudo comprobar el límite de envíos", {
            error: (porUsuario.error ?? porEmpresa.error)?.message,
          });
          return Response.json(
            { error: "No se pudo comprobar el límite de envíos" },
            { status: 503 },
          );
        }
        if (porUsuario.data === false || porEmpresa.data === false) {
          return Response.json(
            { error: "Demasiados envíos. Inténtalo más tarde." },
            { status: 429 },
          );
        }

        let templateData: Record<string, unknown>;
        try {
          const datos = await datosCorreoDesdeApp(
            sbUsuario,
            templateName as PlantillaDesdeApp,
            documentoId,
          );
          if (!datos) return Response.json({ error: "Documento no encontrado" }, { status: 404 });
          templateData = datos;
        } catch (e) {
          console.error("No se pudieron leer los datos del correo", {
            error: (e as Error).message,
          });
          return Response.json(
            { error: "No se pudieron leer los datos del documento" },
            { status: 500 },
          );
        }

        // 1. Look up template from registry (early — needed to resolve recipient)
        const template = TEMPLATES[templateName];
        if (!template) return Response.json({ error: "Plantilla no encontrada" }, { status: 404 });

        // Resolve effective recipient: template-level `to` takes precedence over
        // the caller-provided recipientEmail. This allows notification templates
        // to always send to a fixed address (e.g., site owner from env var).
        const effectiveRecipient = template.to || recipientEmail;

        if (!effectiveRecipient) {
          return Response.json(
            {
              error: "recipientEmail is required (unless the template defines a fixed recipient)",
            },
            { status: 400 },
          );
        }

        // 2. Check suppression list (fail-closed: if we can't verify, don't send)
        const { data: suppressed, error: suppressionError } = await supabase
          .from("suppressed_emails")
          .select("id")
          .eq("email", effectiveRecipient.toLowerCase())
          .maybeSingle();

        if (suppressionError) {
          console.error("Suppression check failed — refusing to send", {
            error: suppressionError,
            recipient_redacted: redactEmail(effectiveRecipient),
          });
          return Response.json({ error: "Failed to verify suppression status" }, { status: 500 });
        }

        if (suppressed) {
          // Log the suppressed attempt
          await supabase.from("email_send_log").insert({
            message_id: messageId,
            template_name: templateName,
            recipient_email: effectiveRecipient,
            status: "suppressed",
          });

          console.log("Email suppressed", {
            templateName,
            recipient_redacted: redactEmail(effectiveRecipient),
          });
          return Response.json({ success: false, reason: "email_suppressed" });
        }

        // 3. Get or create unsubscribe token (one token per email address)
        const normalizedEmail = effectiveRecipient.toLowerCase();
        let unsubscribeToken: string;

        // Check for existing token for this email
        const { data: existingToken, error: tokenLookupError } = await supabase
          .from("email_unsubscribe_tokens")
          .select("token, used_at")
          .eq("email", normalizedEmail)
          .maybeSingle();

        if (tokenLookupError) {
          console.error("Token lookup failed", {
            error: tokenLookupError,
            email_redacted: redactEmail(normalizedEmail),
          });
          await supabase.from("email_send_log").insert({
            message_id: messageId,
            template_name: templateName,
            recipient_email: effectiveRecipient,
            status: "failed",
            error_message: "Failed to look up unsubscribe token",
          });
          return Response.json({ error: "Failed to prepare email" }, { status: 500 });
        }

        if (existingToken && !existingToken.used_at) {
          // Reuse existing unused token
          unsubscribeToken = existingToken.token;
        } else if (!existingToken) {
          // Create new token — upsert handles concurrent inserts gracefully
          unsubscribeToken = generateToken();
          const { error: tokenError } = await supabase
            .from("email_unsubscribe_tokens")
            .upsert(
              { token: unsubscribeToken, email: normalizedEmail },
              { onConflict: "email", ignoreDuplicates: true },
            );

          if (tokenError) {
            console.error("Failed to create unsubscribe token", {
              error: tokenError,
            });
            await supabase.from("email_send_log").insert({
              message_id: messageId,
              template_name: templateName,
              recipient_email: effectiveRecipient,
              status: "failed",
              error_message: "Failed to create unsubscribe token",
            });
            return Response.json({ error: "Failed to prepare email" }, { status: 500 });
          }

          // If another request raced us, our upsert was silently ignored.
          // Re-read to get the actual stored token.
          const { data: storedToken, error: reReadError } = await supabase
            .from("email_unsubscribe_tokens")
            .select("token")
            .eq("email", normalizedEmail)
            .maybeSingle();

          if (reReadError || !storedToken) {
            console.error("Failed to read back unsubscribe token after upsert", {
              error: reReadError,
              email_redacted: redactEmail(normalizedEmail),
            });
            await supabase.from("email_send_log").insert({
              message_id: messageId,
              template_name: templateName,
              recipient_email: effectiveRecipient,
              status: "failed",
              error_message: "Failed to confirm unsubscribe token storage",
            });
            return Response.json({ error: "Failed to prepare email" }, { status: 500 });
          }
          unsubscribeToken = storedToken.token;
        } else {
          // Token exists but is already used — email should have been caught by suppression check above.
          // This is a safety fallback; log and skip sending.
          console.warn("Unsubscribe token already used but email not suppressed", {
            email_redacted: redactEmail(normalizedEmail),
          });
          await supabase.from("email_send_log").insert({
            message_id: messageId,
            template_name: templateName,
            recipient_email: effectiveRecipient,
            status: "suppressed",
            error_message: "Unsubscribe token used but email missing from suppressed list",
          });
          return Response.json({ success: false, reason: "email_suppressed" });
        }

        // 3b. PDF de la factura adjunto (B-071): siempre con la plantilla factura, generado aquí (RLS).
        let attachments: AdjuntoCorreo[] | undefined;
        if (templateName === "factura") {
          try {
            const adjunto = await adjuntoFactura(sbUsuario, documentoId);
            if (!adjunto)
              return Response.json({ error: "Documento no encontrado" }, { status: 404 });
            attachments = [adjunto];
            templateData = { ...templateData, adjuntoPdf: true };
          } catch (e) {
            console.error("No se pudo generar el PDF adjunto", { error: (e as Error).message });
            return Response.json(
              { error: "No se pudo generar el PDF de la factura" },
              { status: 500 },
            );
          }
        }

        // 4. Render React Email template to HTML and plain text
        const element = React.createElement(template.component, templateData);
        const html = await render(element);
        const plainText = await render(element, { plainText: true });

        // Resolve subject — supports static string or dynamic function
        const resolvedSubject =
          typeof template.subject === "function"
            ? template.subject(templateData)
            : template.subject;

        // 5. Enqueue the pre-rendered email for async processing by the dispatcher.
        // The dispatcher (process-email-queue) handles sending, retries, and rate-limit backoff.

        // Log pending BEFORE enqueue so we have a record even if enqueue crashes
        await supabase.from("email_send_log").insert({
          message_id: messageId,
          template_name: templateName,
          recipient_email: effectiveRecipient,
          status: "pending",
        });

        const { error: enqueueError } = await supabase.rpc("enqueue_email", {
          queue_name: "transactional_emails",
          payload: {
            message_id: messageId,
            to: effectiveRecipient,
            from: `${SITE_NAME} <noreply@${FROM_DOMAIN}>`,
            sender_domain: SENDER_DOMAIN,
            subject: resolvedSubject,
            html,
            text: plainText,
            purpose: "transactional",
            label: templateName,
            idempotency_key: idempotencyKey,
            unsubscribe_token: unsubscribeToken,
            ...(attachments ? { attachments } : {}),
            queued_at: new Date().toISOString(),
          },
        });

        if (enqueueError) {
          console.error("Failed to enqueue email", {
            error: enqueueError,
            templateName,
            recipient_redacted: redactEmail(effectiveRecipient),
          });

          await supabase.from("email_send_log").insert({
            message_id: messageId,
            template_name: templateName,
            recipient_email: effectiveRecipient,
            status: "failed",
            error_message: "Failed to enqueue email",
          });

          return Response.json({ error: "Failed to enqueue email" }, { status: 500 });
        }

        console.log("Transactional email enqueued", {
          templateName,
          recipient_redacted: redactEmail(effectiveRecipient),
        });

        return Response.json({ success: true, queued: true });
      },
    },
  },
});
