# Contrato F-016 — Anular o cerrar factura

Módulo M03 Ventas · Prioridad P1 · Acciones en `/facturas` y `/facturas/$id` · Fuente: `facturas.index.tsx`, `facturas.$id.tsx`, RPC `anular_factura` y `cerrar_factura` (esquema vivo). Fixtures: F6 anulada y F7 cerrada [V].
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Actor y permisos
- Administrador, contador y agente desde la UI [C]. Las dos RPC filtran por la empresa de `profiles` (no exigen aal2) y **no comprueban el rol**: el agente anula facturas, comprobado en local en una transacción deshecha [V] (B-014).
- Otra empresa → "Factura no encontrada" [V].

## Cuándo se ofrece cada acción
| Estado | Anular | Cerrar |
|---|---|---|
| pendiente | sí | sí |
| pagada | **sí** | no |
| anulada / cerrada | no | no |
En la RPC, `anular_factura` solo rechaza las ya anuladas (**una cerrada se puede anular** llamando a la RPC), y `cerrar_factura` rechaza las cerradas, anuladas y pagadas [C].

## Entradas
- Motivo obligatorio, de al menos 3 caracteres (UI: "Motivo requerido (mínimo 3 caracteres)"; RPC: "Motivo requerido") [C].

## Comportamiento esperado
**Anular** (`anular_factura`):
1. Restaura el stock de cada línea con producto que controla inventario (movimiento `anulacion_venta`, "Anulación factura: <motivo>") [C].
2. Si tiene asiento, crea un **asiento de reversión** con fecha de **hoy**, débitos y créditos invertidos, concepto "Anulación factura <NCF> — <motivo>". El original se conserva [C].
3. `estado = 'anulada'`, `motivo_estado = motivo` [V]. `logs_auditoria` "anular_factura" con NCF, motivo, `monto_pagado`, total y el id del asiento de reversión [C].
4. Toast "Factura anulada" [C].

**Cerrar** (`cerrar_factura`), para saldos incobrables:
1. `estado = 'cerrada'`, `motivo_estado = motivo` [V]. `logs_auditoria` "cerrar_factura" con el saldo pendiente [C].
2. **Sin asiento:** el saldo pendiente sigue en Clientes CxC (`1.1.02.01`) en la contabilidad [C].
3. Toast "Factura cerrada" [C].

## Efectos secundarios
- Webhook `factura.updated` (estado nuevo) en ambos casos [C].
- El NCF de una factura anulada queda consumido: no se reutiliza y debe aparecer en el reporte 608 (F-040) [C][U].
- La vista `v_cuentas_por_cobrar` muestra la cerrada como `estado_cobro = 'anulado'` y saldo 0 en mora [V].

## Errores
- "Motivo requerido", "Factura no encontrada", "Factura ya está anulada", "Factura <estado> no puede cerrarse" (toast crudo) [C].

## Casos límite
- **Anular una factura con cobros:** los cobros **no se anulan**. Siguen activos con sus asientos y `monto_pagado` no cambia, así que el dinero cobrado queda registrado contra una factura anulada [C].
- Anular una factura de contado ya "pagada": se revierte el asiento (Caja), pero no hay cobro que revertir [C].
- El asiento de reversión lleva la fecha de hoy, no la de la factura (efecto en el período contable) [C].
- Facturas editadas (F-014): se revierte el asiento vigente (`asiento_id`) [C].

## Señales observables en la UI
- Diálogo "Anular factura": "Esta acción revierte el asiento contable y restaura el inventario. Quedará registrada en auditoría." [C]
- Diálogo "Cerrar factura sin completar el pago": "La factura quedará marcada como cerrada con saldo pendiente y se registrará en auditoría." [C]
- En la lista y el detalle: estado en rojo (anulada) o gris (cerrada) con "Motivo de anulación: …" o "Motivo de cierre: …" [V] (captura `super.admin/facturas.png`).

## Incertidumbres
- ¿El cierre debería generar un asiento de incobrable? Se conserva sin asiento.

## Hallazgos (al backlog)
- B-027: anular no anula ni revierte los cobros asociados; el cierre no genera asiento (el saldo queda en CxC); una factura cerrada se puede anular por la RPC; sin chequeo de rol (B-014).

## Verificación
- En local: anular una pendiente, una pagada de contado y una pendiente con cobro parcial; cerrar una pendiente. Comparar stock, asientos (el original y la reversión), cobros, `logs_auditoria`, `v_cuentas_por_cobrar` y los webhooks.

## Verificación en lote (2026-12-21)
- [V] V10: anular una factura con cobros deja **2 cobros activos** y `monto_pagado` intacto.
- [V] V11: la factura cerrada no tiene asiento de cierre (solo el original) y **se puede anular** por la RPC.
- Evidencia: `.corpus/pruebas/verificacion-contratos-p1.txt` (local, esquema vivo + B-015 + B-018/B-019, fixtures, ROLLBACK).

## Verificación R2 (2026-12-23)
- [V] El agente anula (RPC sin chequeo de rol, B-014): motivo vacío rechazado, 204, "Factura anulada", asiento de reversión; cerrar → 204, "Factura cerrada", sin asiento de cierre.
- Suite `e2e/r2-ventas-cobros.mjs`: **19/19 con la construcción propia y con la de Lovable** (local, entorno reiniciado) y 6/6 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r2-resultado.txt`.

## Cambio aprobado C1b (2026-12-26, ADR-017)
- **B-014:** anular y cerrar facturas, solo **administrador y contador** (decisión del usuario); el agente recibe "Sin permiso".
