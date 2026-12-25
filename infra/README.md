# infra/ — Supabase propio de IngreSaaS (migración fuera de Lovable)

**Único proyecto de Supabase del repositorio** desde el corte (S6, ADR-015). Nació separado de `supabase/`
(el de Lovable Cloud, hoy archivado en `archivo/supabase-lovable/`) para que Lovable no viera estas migraciones.
Entornos: pruebas y producción propios (ADR-013); la guía del corte está en `docs/migration/22-guia-corte.md`.

## Contenido
- `supabase/migrations/20261220000000_esquema_base.sql` — base desde el esquema vivo de producción
  (ADR-008), generada a partir del volcado del 2026-12-20. Ajustes documentados en su cabecera.
- `supabase/migrations/2026122112…15*.sql` — correcciones B-015, B-018/B-019, B-041 y B-061 (idénticas a las
  aplicadas en producción).
- `supabase/tests/` — fixtures **sintéticos** y pruebas SQL de contratos con sus salidas esperadas.

## Uso local
```bash
supabase start --workdir infra -x logflare,vector,studio,imgproxy,edge-runtime,realtime,postgres-meta,mailpit,supavisor
bash infra/supabase/tests/run.sh            # compara con supabase/tests/esperado/
bash infra/supabase/tests/run.sh --update   # regenera las salidas esperadas (revisar el diff)
supabase stop --workdir infra --no-backup
```
La contraseña de los usuarios sintéticos se pasa con `FIXTURES_PW` (si falta, se genera una al azar).
Nunca cargar datos reales aquí.

## Secretos del vault que espera la base (los crea el usuario en cada entorno)
- `email_queue_service_role_key` — clave de servicio que usa la cola de correo para llamar al procesador.
- `email_queue_process_url` — URL del procesador de la cola (antes, fija al proyecto de Lovable). Sin ella, la
  cola no envía nada.
- `webhook_dispatch_url` — URL de `POST /api/public/v1/deliver` del Worker de ese entorno (trabajo
  `despachar-webhooks`, cada minuto). Sin ella, no envía nada.
- `webhook_dispatch_secret` — mismo valor que `WEBHOOK_DISPATCH_SECRET` del Worker (header `x-dispatch-secret`).

## Secretos del Worker para el correo propio (S4, ADR-016)
- `RESEND_API_KEY` — activa el envío por Resend (sin ella, el procesador usa Lovable como en producción).
- `EMAIL_FROM` — remitente, p. ej. `IngreSaaS <noreply@ingresaas.net>` (dominio verificado en Resend).
- `SEND_EMAIL_HOOK_SECRET` — secreto del hook "Send Email" de Supabase Auth (`v1,whsec_...`), que apunta a `/api/auth/email-hook`.
- `RESEND_WEBHOOK_SECRET` — secreto de firma del webhook de Resend (`whsec_...`), que apunta a `/api/email/resend-webhook`.
- `EMAIL_UNSUBSCRIBE_BASE_URL` — opcional (por defecto `https://ingresaas.net`).

Nota: `supabase link --workdir infra` guarda versiones del proyecto remoto en `infra/supabase/.temp`, y `supabase start` local
intenta usar esas versiones. Para arrancar en local después de enlazar, usar una copia sin enlazar o borrar `.temp`.
