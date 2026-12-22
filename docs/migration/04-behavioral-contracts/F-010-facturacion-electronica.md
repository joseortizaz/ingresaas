# Contrato F-010 — Facturación electrónica e-CF

Módulo M02 · **Fuera de la réplica (ADR-004)** · Sección de `/configuracion`, `POST /api/internal/ecf-certificado` · Fuente: `configuracion.tsx`, `src/lib/ecf/*`, `ecf-certificado.ts`.
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Comportamiento actual (el que conserva la réplica)
- La sección consulta `ecf_secuencias` y las columnas `tenants.ecf_estado`/`ecf_ambiente`, que **no existen en producción** → 404/400 y la sección sin datos [V] (B-007).
- La subida del certificado (`requireAdmin`, bucket privado `certificados-digitales`, passphrase cifrada con AES-256-GCM y `CERT_ENCRYPTION_KEY`) depende de tablas o columnas de la migración no aplicada [C][U].
- XML, firma y cliente DGII: no implementados (README) [C].

## Decisión
- Terminarla es una funcionalidad nueva después de la migración (ADR-004).
