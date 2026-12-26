# 07 — Integraciones y variables de entorno

**Solo nombres. Nunca valores.** Inventario iniciado en Capa 1 (2026-12-20, commit `9cfa3c4`).

## Variables de entorno

| Nombre | Ámbito | Ubicación | ¿Secreto por naturaleza? |
|---|---|---|---|
| `SUPABASE_URL` | servidor | código, `.env.example`, historial `.env` | No (URL pública) |
| `VITE_SUPABASE_URL` | cliente | código, `.env.example`, historial `.env`, **valor de respaldo escrito en `vite.config.ts`** | No |
| `SUPABASE_PUBLISHABLE_KEY` | servidor | código, `.env.example`, historial `.env` | No (JWT `anon`, pública por diseño) |
| `VITE_SUPABASE_PUBLISHABLE_KEY` | cliente | código, `.env.example`, historial `.env`, **respaldo escrito en `vite.config.ts`** | No (JWT `anon`) |
| `SUPABASE_PROJECT_ID` | servidor | `.env.example`, historial `.env` (versión 32df886) | No (identificador del proyecto) |
| `VITE_SUPABASE_PROJECT_ID` | cliente | código, `.env.example`, historial `.env`, **respaldo escrito en `vite.config.ts`**; también `supabase/config.toml` | No |
| `SUPABASE_SERVICE_ROLE_KEY` | solo servidor | código (6 usos), `.env.example` (vacío) | **Sí: salta RLS** |
| `WEBHOOK_DISPATCH_SECRET` | solo servidor | código, `.env.example` (vacío) | **Sí** |
| `CERT_ENCRYPTION_KEY` | solo servidor | código, `.env.example` (vacío) | **Sí: cifra las passphrases de los certificados** |
| `LOVABLE_API_KEY` | solo servidor | código (rutas `/lovable/email/*`), `.env.example` (vacío) | **Sí** (dependencia de Lovable) |
| `LOVABLE_SEND_URL` | solo servidor | código, `.env.example` (vacío) | No (URL), dependencia de Lovable |
| `LOVABLE_DB_MIGRATION_URL` | herramienta (drizzle-kit) | `drizzle.config.ts`; **no está en `.env.example`** | **Sí, probablemente** (cadena de conexión a la BD) |
| `ERROR_WEBHOOK_URL` | solo servidor | código, `.env.example` (vacío) | Sensible (URL de webhook con token, p. ej. Slack) |
| `VITE_TURNSTILE_SITE_KEY` | cliente | código, `.env.example` (vacío) | No (site key pública) |

Secretos en el vault de Postgres (`vault.create_secret` en migraciones): nombres sin determinar (U-006).

## `.env` versionado en git (historial)

- Añadido en `6e4c354` (2026-05-19), modificado en `32df886` (2026-06-09), borrado en `9803858`/`8a90cfd` (2026-07-21). Sigue en el historial local y en GitHub.
- Hoy no hay `.env` en el árbol de trabajo. `.gitignore` excluye `.env` y `.env.*` (excepto `.env.example`).
- Nombres que contuvo: `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, `SUPABASE_PROJECT_ID` (solo en 32df886), `VITE_SUPABASE_URL`, `VITE_SUPABASE_PUBLISHABLE_KEY`, `VITE_SUPABASE_PROJECT_ID`.
- Clasificación hecha localmente sin mostrar valores: 2 URL, 2 JWT con `role=anon`, 2 identificadores de proyecto de 20 caracteres. **Ninguno parece clave privada ni secreta.**
- Ninguna variable secreta por naturaleza (`SERVICE_ROLE`, `WEBHOOK_DISPATCH_SECRET`, `CERT_ENCRYPTION_KEY`, `LOVABLE_API_KEY`) apareció con valor en archivos `.env*` del historial. **No** se ha escaneado el resto del historial (B-002).

## Integraciones externas (desde el código)

| Integración | Dirección | Dónde | Notas |
|---|---|---|---|
| Supabase / Lovable Cloud | saliente | `src/integrations/supabase/*` | BD, auth (incl. MFA TOTP), storage (`certificados-digitales`, `tenant-assets`) |
| Correo transaccional y de auth vía Lovable | saliente + webhooks entrantes | `src/routes/lovable/email/*`, `src/lib/email/*`, `@lovable.dev/email-js`, `@lovable.dev/webhooks-js` | Remitente `noreply@ingresaas.net`, subdominio `notify.ingresaas.net` delegado a nameservers de Lovable; cola `pgmq` + cron `process-email-queue` |
| Cloudflare Turnstile | cliente | login/signup | Captcha opcional |
| Cloudflare Workers cron | interno | `wrangler.jsonc` (`0 10 * * *`), `src/server.ts` `scheduled` | Recordatorios de cuotas y avisos de mora |
| pg_cron | interno (BD) | migraciones | `marcar-cuotas-vencidas`, `process-email-queue`; según API.md también `despachar-webhooks` (cada minuto) |
| pg_net | saliente (BD) | migraciones (`net.http_post`) | La BD llama a endpoints HTTP (cola de correo / webhooks) |
| Webhooks salientes a clientes | saliente | `webhook_endpoints`, `webhook_deliveries`, `/api/public/v1/_deliver`, firma `x-ba-signature` | Funcionalidad genérica existente (réplica). La activación para Academia es aparte (B-001) |
| API pública v1 | entrante | `src/routes/api/public/v1/*` (`me`, `clientes`, `facturas`, `cobros`, `deliver`) | API keys + rate limiting en BD (`api_keys`, `api_rate_limit_counters`) |
| API interna e-CF | entrante | `src/routes/api/internal/ecf-certificado.ts` | Subida de certificado; sesión de administrador |
| DGII (e-CF) | saliente (futuro) | `src/lib/ecf/*` | URLs placeholder, sin envío real |
| Reporte de errores | saliente | `ERROR_WEBHOOK_URL` | Opcional |
| Enlaces externos | — | `narniats.com`, `ceapsi.example.com` (marcador de ejemplo) | Solo enlaces/textos, pendiente verificar en Capa 2 |

## Correo entrante (2026-12-25)
- `info@ingresaas.net` es la dirección de contacto de la web (B-072). La recibe **Cloudflare Email Routing** (MX `route1/2/3.mx.cloudflare.net`, SPF de la raíz `include:_spf.mx.cloudflare.net`) y la reenvía al buzón del usuario. La recepción de Resend está desactivada (Resend no reenvía sin código). El envío por Resend no cambia (`send`, `rsend`, `resend._domainkey`).
