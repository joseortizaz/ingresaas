# 12 — Backlog de mejoras (cuarentena)

Nada sale de aquí durante la Capa 4 sin un slice aprobado aparte.

| ID | Tipo | Dónde | Observación | Evidencia | Acción propuesta | Prioridad | ¿Aprobado? |
|----|------|-------|-------------|-----------|------------------|-----------|------------|
| B-001 | NEW FEATURE (datos compartidos) | Integración con Academia Ceapsi | La conexión y la transferencia de datos con Academia están pendientes y no forman parte de la réplica | Usuario (2026-12-20); `feat/webhooks-academia`; `supabase/manual/20261006_activar_webhooks_academia.sql` (no leído); `API.md` §4.5 | Slice separado tras migrar los dos proyectos: ADR de fuente de verdad → contrato → ensayo con datos sintéticos → respaldos simultáneos → transferencia ejecutada por el usuario. Ver `21-shared-data.md` | alta (tras la réplica) | No |
| B-002 | CORRECTION (seguridad) | Historial de git | Hubo un `.env` versionado (2026-05-19 → 2026-07-21). Solo contenía valores públicos, pero no se ha escaneado el resto del historial en busca de secretos | `git log -- .env` | En la Capa 2: escaneo de secretos de todo el historial (p. ej. gitleaks) que muestre solo nombre de regla y archivo, sin valores. Si aparece algo, rotarlo | media | No |
| B-003 | IMPROVEMENT | `src/routes/lovable/email/transactional/send.ts`, `src/lib/email/send-internal.server.ts` | `SITE_NAME = "balanceactivo"` aparece en el remitente de los correos, aunque la marca ya es IngreSaaS | grep | Cambiar el nombre visible en una mejora aparte (es un cambio observable) | baja | No |
| B-004 | IMPROVEMENT (tests) | Funciones SQL | La lógica crítica (`crear_factura`, ITBIS/ISR, NCF, nómina) no tiene pruebas | README §Tests | Pruebas contra un Postgres local con datos sintéticos (corriente continua de la Capa 4) | alta | No |
| B-005 | ARCH CHANGE | Migraciones | Coexisten `supabase/migrations` y `drizzle/migrations`, con objetos redefinidos varias veces | README; `drizzle.config.ts` | Decidir en la Capa 3 una línea base limpia a partir del esquema vivo | media | No |
