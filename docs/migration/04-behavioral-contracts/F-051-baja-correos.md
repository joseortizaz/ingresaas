# Contrato F-051 — Baja de correos

Módulo M09 · Prioridad P3 · Rutas `/unsubscribe` (página), `/email/unsubscribe` (API GET/POST) · Fuente: `unsubscribe.tsx`, `email/unsubscribe.ts`.
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Comportamiento esperado
- Enlace con `token` (uno por dirección, `email_unsubscribe_tokens`) → la página consulta el token (GET) y confirma la baja (POST) → la dirección pasa a `suppressed_emails` (motivo `unsubscribe`); los envíos siguientes se omiten (F-015, F-050) [C].
- Token inválido o ya usado → mensaje de error [C].

## Verificación
- Captura `anonimo/unsubscribe.png` (sin token) [V]; flujo completo en local [U].
