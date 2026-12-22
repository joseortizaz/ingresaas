# 21 — Datos compartidos con Academia Ceapsi

Referencia: `references/shared-data-projects.md` (skill 0.4.0).

**Estado: PENDIENTE. Fuera de la réplica. No se implementa nada en esta migración hasta que exista un slice aprobado (L3).**

## Situación actual (2026-12-20)

- El usuario confirma que la conexión con Academia **no funciona en producción** y está pendiente.
- Rastros en el repo: rama remota `feat/webhooks-academia`, el archivo `supabase/manual/20261006_activar_webhooks_academia.sql` (**no leído**, excluido por el usuario) y su mención en `API.md` §4.5.
- El sistema genérico de webhooks salientes (`webhook_endpoints`, `webhook_deliveries`, `_deliver`) existe en `main` y forma parte de la réplica. Su **activación para Academia** no.

## Entidades compartidas

Por definir con el usuario **al abrir el slice A1** (`08-migration-plan.md`), como ADR de fuente de verdad por entidad.
Capa 3 (2026-12-21): A1 queda planificado como slice aparte, **después** de migrar IngreSaaS y Academia Ceapsi por separado y solo con aprobación L3. Nada de A1 entra en la fase A.

## Contrato de la conexión

Por escribir antes de cualquier código: entidades, campos, dirección, identificadores, duplicados, borrados, errores.

## Ensayo

Sin hacer. Primero con datos sintéticos o una copia, ejecutado por el usuario.

## Respaldos (solo fechas, nunca datos)

| Respaldo | Proyecto | Fecha | Restauración probada | Nota |
|---|---|---|---|---|
| B0 (antes de la Capa 1) | IngreSaaS | 2026-12-20, tras congelar la edición | Sí, 2026-12-20, en un proyecto de prueba (ya eliminado). Conteos coherentes. **Excluidas de la prueba:** `tenant_certificados_digitales`, `api_keys`, `webhook_endpoints`, `email_unsubscribe_tokens` (U-016) | Hecho por el usuario, fuera del repo. Claude no lo busca ni lo abre |
| B0 | Academia Ceapsi | por confirmar | por confirmar | — |
| Antes de salir de Lovable Cloud | ambos | — | — | — |
| Simultáneo antes de la transferencia real | ambos | — | — | Con escrituras pausadas |
| Tras verificar la transferencia | ambos | — | — | — |

## Estado de la transferencia

No iniciada. Requiere: los dos proyectos migrados, un ADR de fuente de verdad, el contrato, el ensayo y la aprobación L3.
