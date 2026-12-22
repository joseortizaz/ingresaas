# Contrato F-050 — Correo transaccional y de autenticación (vía Lovable)

Módulo M09 · Prioridad P3 · Rutas `/lovable/email/*` (6), colas `pgmq` (`auth_emails`, `transactional_emails` y sus DLQ), cron `process-email-queue` · Fuente: rutas `src/routes/lovable/email/*`, `@lovable.dev/email-js`, `@lovable.dev/webhooks-js`, plantillas `src/lib/email-templates/*`.
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Comportamiento esperado
| Ruta | Quién llama | Qué hace |
|---|---|---|
| `auth/webhook` | Lovable (hook de Supabase Auth), firma HMAC con `LOVABLE_API_KEY` | renderiza la plantilla de autenticación (signup, recovery, magic-link, invite, email-change, reauthentication) y la **encola** [C] |
| `transactional/send` | la app con sesión (F-015, F-021) | valida la plantilla y la supresión, crea el token de baja y **encola** (B-025) [C] |
| `queue/process` | despachador (Bearer) | lee lotes de la cola (`read_email_batch`), envía con `sendLovableEmail` (`LOVABLE_SEND_URL`), borra o manda a la DLQ tras los reintentos [C] |
| `suppression` | Lovable (HMAC) | añade rebotes, quejas y bajas a `suppressed_emails` [C] |
| `auth/preview`, `transactional/preview` | Lovable (Bearer `LOVABLE_API_KEY`) | vista previa de plantillas [C] |
- Remitente `<SITE_NAME> <noreply@ingresaas.net>` con `SITE_NAME = "balanceactivo"` (B-003); subdominio `notify.ingresaas.net` delegado a Lovable [C].

## Dependencia de Lovable
- Todo el envío de correo depende de Lovable: paquetes, `LOVABLE_API_KEY`, `LOVABLE_SEND_URL`, DNS del subdominio. Hay que sustituirlo para salir de Lovable (`20-lovable-exit.md`) [C].

## Verificación
- Payload encolado en una cola `pgmq` local; envío real no reproducible sin Lovable [U].
