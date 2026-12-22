# Contrato F-047 — API keys y webhooks (configuración)

Módulo M09 Integraciones · Prioridad P3 · Ruta `/api-integraciones` · Fuente: `api-integraciones.tsx`, `api-keys.functions.ts`.
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Actor
- Solo administrador (página + `has_role` en las server functions) [V][C].

## Comportamiento esperado
1. **API key:** nombre → `createApiKey` → token aleatorio que **se muestra una sola vez**; se guardan su hash SHA-256 y el prefijo (16 caracteres) [C]. Revocar → `update active=false` [C].
2. **Webhook:** URL y eventos → `createWebhookEndpoint` → secreto `whsec_…` generado en el servidor [C]. Activar/desactivar y ver entregas [C].
3. Documentación de referencia: `API.md` [C].

## Casos límite
- Sin alcance (scopes): una key da acceso completo a la API v1 de su empresa [C].
- La URL del webhook no se restringe (puede apuntar a redes internas: riesgo SSRF a través de `pg_net`) [C] (B-057).

## Verificación
- Captura `admin.alfa/api-integraciones.png` [V]; crear key y endpoint en local.
