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

## Verificación R4 (2026-12-23)
- [V] Crear clave → 200 y "API key creada. Cópiala ahora, no se mostrará de nuevo."; el token se muestra una vez y en la base solo quedan su **hash SHA-256 (comprobado)** y el prefijo. Revocar → "API key revocada" y la clave pasa de `/me` 200 a 401 (la revocación es `revoked_at`, no `active=false`).
- [V] Crear webhook → secreto `whsec_…` generado en el servidor y los 7 eventos marcados por defecto; se acepta una URL `http://127.0.0.1` (sin restricción, B-057).
- Suite `e2e/r4-planes-api.mjs`: **11/11 con la construcción propia y con la de Lovable** (local, entorno reiniciado) y 5/5 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r4-resultado.txt`.

## Cambio aprobado C1c (2026-12-26)
- **B-057:** la URL de un webhook debe ser `https` y no apuntar a `localhost`, IP privadas, de enlace local (incluida `169.254.169.254`), IPv6 literales ni nombres internos (`.local`, `.internal`…). Se valida al crearlo, en la base (también si se edita la URL) y al despachar.
