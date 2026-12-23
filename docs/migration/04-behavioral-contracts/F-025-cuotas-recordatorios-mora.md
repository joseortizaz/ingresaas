# Contrato F-025 — Cuotas vencidas, recordatorios y avisos de mora (automático)

Módulo M04 Cobros · Prioridad P1 · Sin pantalla propia (se configura en F-009) · Fuente: `src/server.ts` (`scheduled`), `src/lib/recordatorios-cuotas.server.ts`, `wrangler.jsonc` (cron `0 10 * * *`), pg_cron `marcar-cuotas-vencidas` (`5 4 * * *`, migración `20261006120000_cuotas_al_dia.sql`), plantillas `recordatorio-cuota` y `aviso-mora`.
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Actor
- Sistema. Dos procesos independientes [C]:
  1. **pg_cron** en la base, todos los días a las **04:05 UTC** (00:05 en RD): `marcar_cuotas_vencidas()`.
  2. **Cron del Worker de Cloudflare**, todos los días a las **10:00 UTC** (06:00 en RD): `ejecutarRecordatoriosDeCuotas()` con privilegios de servidor.
- Depende de que el hosting ejecute el cron del Worker (U-002: ¿lo despliega Lovable?) [U].
- **[C] S3 (2026-12-22): aunque el hosting dispare el cron, el Worker construido no llama a `scheduled` de `src/server.ts`** (Nitro solo dispara el hook `cloudflare:scheduled`, que nadie registra). Los recordatorios y avisos de mora del Worker no se envían (B-063). La réplica conserva este comportamiento (ADR-011).

## Configuración (por empresa, F-009)
- `tenants.recordatorios_cuotas_activos` (por defecto `true`) y `tenants.dias_aviso_cuota` (por defecto 5) [C].

## Comportamiento esperado
**1. Marcar cuotas vencidas** (`marcar_cuotas_vencidas`): pasa a `vencida` las cuotas `pendiente` o `parcial` con saldo (`monto_pagado < monto − 0,01`) cuya fecha de vencimiento ya pasó **en hora de Santo Domingo**, salvo las de facturas anuladas o cerradas. Devuelve cuántas marcó [C][V] (los fixtures tienen 1 vencida).

**2. Recordatorios y mora** (Worker), para cada empresa con recordatorios activos [C]:
- **Recordatorio:** cuotas con `fecha_vencimiento` = **hoy + `dias_aviso_cuota`** (fecha exacta), sin `recordatorio_enviado_at` y con saldo → correo `recordatorio-cuota` al email del cliente → marca `recordatorio_enviado_at`.
- **Aviso de mora:** cuotas vencidas con saldo y sin `mora_notificado_at` → correo `aviso-mora` → marca `mora_notificado_at`. **Un solo aviso por cuota.**
- Se omiten las facturas anuladas o cerradas y los clientes sin email.
- Los correos salen por la cola (`send-internal.server.ts` → `enqueue_email`) y Lovable (F-050).

## Efectos secundarios
- `factura_cuotas.estado`, `recordatorio_enviado_at` y `mora_notificado_at`; `email_send_log`; mensajes en `pgmq` [C].
- Errores del Worker → `console.error` y `reportError` (`ERROR_WEBHOOK_URL` si está configurada) [C].

## Casos límite
- **Fecha exacta:** si el cron no corre el día justo (caída, despliegue), **ese recordatorio no se envía nunca** [C].
- Un cambio de `dias_aviso_cuota` puede saltar o repetir días [C].
- Las facturas de crédito **sin cuotas** no reciben recordatorios ni avisos (solo trabaja sobre `factura_cuotas`) [C].
- Si falla el envío, no se marca la cuota, así que se reintenta al día siguiente (solo la mora; el recordatorio de fecha exacta se pierde) [C].
- `estado = 'parcial'` se usa en el filtro, pero en los fixtures una cuota parcialmente pagada y vencida aparece como `vencida` [V].

## Incertidumbres
- U-002 (existente): ¿corre hoy el cron del Worker en producción? Sin acceso al panel no se puede confirmar. Pista sin leer datos: `select count(*) from factura_cuotas where recordatorio_enviado_at is not null`.
- U-005 (existente): lista viva de trabajos de pg_cron.

## Hallazgos (al backlog)
- B-034: recordatorio por fecha exacta sin recuperación; crédito sin cuotas sin recordatorios; depende del cron de un hosting no confirmado.

## Verificación
- En local: con los fixtures, ejecutar `marcar_cuotas_vencidas()` y comparar; ejecutar `ejecutarRecordatoriosDeCuotas()` con la fecha simulada y comprobar las marcas y los mensajes encolados (cola `pgmq` sintética, sin envío real).

## Verificación R2 (2026-12-23)
- [C] Sin prueba de extremo a extremo (procesos programados): el trabajo `marcar-cuotas-vencidas` está en la base (prueba `cron-trabajos`), los fixtures dejan una cuota `vencida`, y el cron del Worker no ejecuta los recordatorios (S3, B-063).
- Suite `e2e/r2-ventas-cobros.mjs`: **19/19 con la construcción propia y con la de Lovable** (local, entorno reiniciado) y 6/6 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r2-resultado.txt`.
