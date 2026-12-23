# Contrato F-024 — Cuentas por cobrar

Módulo M04 Cobros · Prioridad P1 · Ruta `/cuentas-por-cobrar` · Fuente: `cuentas-por-cobrar.tsx`, vista `v_cuentas_por_cobrar` (`security_invoker=true`). Verificación de fixtures: al_dia 3, en_mora 1, anulado 1, saldado 1 [V].
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Actor y permisos
- Administrador y contador en el menú; el agente entra por URL. La vista usa los permisos del usuario, así que hereda la RLS de `facturas`, `clientes` y `factura_cuotas`: cada uno ve su empresa; el super admin, todas [C][V].

## Comportamiento esperado
1. Lista de **facturas a crédito** (las de contado no salen) ordenadas por días de mora, de mayor a menor [C].
2. Por factura: cliente y email, NCF, fecha, total, pagado, **saldo** = máx(0, total − pagado), próxima fecha de vencimiento (la cuota impaga más antigua; si no hay cuotas, `facturas.fecha_vencimiento`) y **días de mora** [C].
3. **Estado de cobro** (calculado en la vista) [V]:
   - `anulado`: factura anulada o **cerrada**;
   - `saldado`: pagada, o saldo ≤ 0,005;
   - `en_mora`: el próximo vencimiento ya pasó;
   - `al_dia`: el resto, incluidas las facturas **sin fecha de vencimiento**.
4. Filtro por estado y resumen: conteo por estado y saldo total en mora [C].

## Efectos secundarios
- Ninguno (solo lectura) [C].

## Casos límite
- Crédito sin cuotas ni `fecha_vencimiento` (por ejemplo, si falló su `UPDATE` en F-013): queda **al día para siempre** [C].
- Una factura cerrada aparece como "anulado" con su saldo, aunque el saldo sigue en CxC contablemente (F-016) [C].
- La mora se calcula con `CURRENT_DATE` en cada consulta, sin depender del cron de cuotas [C].

## Señales observables en la UI
- Captura `cuentas-por-cobrar.png` [V]. "N días" junto a las que están en mora [C].

## Verificación
- Con los fixtures: comparar conteos y saldo en mora con la verificación (al_dia 3, en_mora 1, anulado 1, saldado 1); mover la fecha del sistema para comprobar que cambian los días de mora.

## Verificación R2 (2026-12-23)
- [V] Vista `v_cuentas_por_cobrar` 200 con los cuatro estados (`al_dia`, `en_mora`, `saldado`, `anulado`) y las tarjetas de resumen. Igual en pruebas.
- Suite `e2e/r2-ventas-cobros.mjs`: **19/19 con la construcción propia y con la de Lovable** (local, entorno reiniciado) y 6/6 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r2-resultado.txt`.
