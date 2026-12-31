# Contrato F-027 — Gastos (registrar, editar, pagar)

Módulo M05 Compras y contabilidad · Prioridad P2 · Ruta `/gastos` · Fuente: `gastos.tsx`, RPC `registrar_gasto`, `actualizar_gasto` y `registrar_pago_gasto`. **Estado tras ADR-003 (B-015) y ADR-005 (B-018/B-019)**, pendientes de aplicar en producción. Fixtures: 3 gastos [V].
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Actor y permisos
| Rol | Menú | Ver (RLS `gastos_select`) | Registrar / editar / pagar |
|---|---|---|---|
| administrador, contador | sí | su empresa [V] | sí [V] |
| agente_facturacion | no (entra por URL) | **no ve nada** [V] | **no** tras los arreglos: `registrar_gasto` y `registrar_pago_gasto` exigen rol administrador o contador [V]. *Antes:* podía pagar gastos por la RPC (B-015) |
| otra empresa | — | — | "Gasto no encontrado" tras los arreglos [V]. *Antes:* podía pagar y crear asientos de gastos ajenos (B-015, B-019) |

## Entradas (registrar o editar)
| Campo | Por defecto | Validación en la UI |
|---|---|---|
| Fecha | hoy | — |
| Proveedor | — | obligatorio ("Seleccione un proveedor"); solo activos [C] |
| NCF y tipo de comprobante de compra | "" / B01 | tipos B01, B11, B14, B15, E31… (`tipo_ncf_compra`); el NCF no se valida [C] |
| Categoría 606 | 05_operacionales | 9 categorías (`categoria_gasto_606`) [C] |
| Concepto | — | obligatorio ("Concepto requerido") [C] |
| Cuenta de gasto | — | obligatoria; cuentas de movimiento de tipo gasto o costo [C] |
| Condición | contado | contado o crédito; contado exige cuenta de pago (`1.1.01…`): "Seleccione cuenta de pago" [C] |
| Vencimiento | — | opcional (crédito) |
| Total, ITBIS, ITBIS retenido, ISR retenido | — | total > 0 ("El total debe ser > 0"); ITBIS ≤ total ("El ITBIS no puede ser mayor que el total"). **El subtotal se calcula como total − ITBIS** y **el total = subtotal + ITBIS** (las retenciones no se restan) [C][V] |
| Notas | — | opcional |

## Comportamiento esperado
1. **Registrar:** `insert` en `gastos` (RLS) → `registrar_gasto(id)` → asiento [V]:
   - débito a la cuenta de gasto por el subtotal y a ITBIS adelantado (`1.1.03.01`) por el ITBIS;
   - crédito por las retenciones (`2.1.02.01` ITBIS retenido, `2.1.02.02` ISR retenido);
   - crédito por el neto: a la cuenta de pago si es **contado** (el gasto queda `pagado` y `monto_pagado = total`, **sin fila en `pagos_gasto`**), o a Proveedores (`2.1.01.01`) si es **crédito** (queda `pendiente`).
   - Toast "Gasto registrado". Si el asiento falla, el gasto **queda guardado sin asiento**: "Gasto guardado pero falló asiento: …" [C].
2. **Editar** (si no está anulado) → `actualizar_gasto`: borra el asiento del gasto, actualiza los datos, recalcula `monto_pagado` = Σ `pagos_gasto`, regenera el asiento con `registrar_gasto` y reajusta el estado; `logs_auditoria` "Edicion de Gasto" con el antes y el después [C]. Tras ADR-005 el asiento se regenera **con los permisos del usuario** y sigue funcionando para administrador y contador [V] (W01).
3. **Pagar** (solo `pendiente`): diálogo con el saldo (total − pagado), monto, cuenta de pago, fecha y método → `registrar_pago_gasto` → asiento "Pago gasto" (débito Proveedores, crédito cuenta de pago), fila en `pagos_gasto`, `monto_pagado` y estado `pagado` si llega al total [V].

## Efectos secundarios
- `gastos`, `asientos_contables`/`asiento_lineas`, `pagos_gasto` y `logs_auditoria` (solo al editar) [C]. Sin webhooks [C].
- Alimenta el 606 y el IT-1 (F-040) y el reporte de ingresos y gastos (F-041) [C].

## Errores
- Validaciones de la UI; de la RPC: "Gasto no encontrado", "Gasto anulado", "Gasto anulado no puede editarse", "Pago excede saldo", "Monto inválido", "Cuenta de pago no encontrada", "Sin permiso…" (tras los arreglos) [C][V].

## Casos límite
- **Sin anulación:** el estado `anulado` existe y se respeta en los reportes, pero **la UI no tiene acción para anular gastos** [C].
- Contado: `pagado` sin registro en `pagos_gasto` (como las facturas de contado en F-013) [C].
- **Criterio de "pagado" incoherente:** `registrar_pago_gasto` deja pagar hasta el **total**, pero `actualizar_gasto` considera pagado al llegar a **total − retenciones** [C].
- Editar un gasto con pagos borra el asiento del gasto y lo regenera; los asientos de los pagos se conservan [C].
- La cuenta de pago de un pago **no se validaba** contra la empresa antes de ADR-003 [V].

## Señales observables en la UI
- Diálogo "Registrar gasto" / "Editar gasto"; estado con insignia (pagado, anulado, pendiente); botones Editar (no anulados) y Pagar (pendientes) [C]. Captura `gastos.png` (administrador; el agente la ve vacía) [V].

## Hallazgos (al backlog)
- B-038: no se pueden anular gastos desde la UI; el registro no es atómico (gasto sin asiento si falla la RPC); el criterio de "pagado" no es el mismo al pagar y al editar; contado sin registro de pago.

## Verificación
- En local, con los arreglos: registrar contado y crédito con retenciones; editar uno pagado parcialmente; pagar parcial y totalmente; intentar como agente y desde otra empresa; comparar asientos y estados.

## Verificación en lote (2026-12-21)
- [V] W01: tras ADR-005, **editar un gasto sigue funcionando** para el contador (el asiento se regenera y cuadra). La [U] del punto 2 queda resuelta: sin regresión.
- [V] W02: un gasto de contado queda `pagado` con `monto_pagado = total` y **0 filas** en `pagos_gasto`.
- [V] W08: se puede pagar al proveedor **hasta el total (11 800)** aunque haya 1 000 de ISR retenido (neto 10 800): se **le pagan de más** al proveedor las retenciones que corresponden a la DGII (B-048).
- Evidencia: `.corpus/pruebas/verificacion-contratos-p2.txt` (local, esquema vivo + B-015 + B-018/B-019, fixtures, ROLLBACK).

## Verificación R3 (2026-12-23)
- [V] Contado → `registrar_gasto` 200, "Gasto registrado", `pagado` con `monto_pagado = total`, asiento y **0 filas en `pagos_gasto`**.
- [V] Crédito con 1 000 de ISR retenido → `pendiente`; se pagan **11 800 (el total)** → `registrar_pago_gasto` 200, "Pago registrado", `pagado` (B-048).
- [V] El agente llamando a `registrar_pago_gasto` → HTTP 400 "Sin permiso para registrar pagos de gastos" (corrección B-015 en vigor). La lista de gastos le sale vacía.
- Suite `e2e/r3-gastos-nomina.mjs`: **18/18 con la construcción propia y con la de Lovable** (local, entorno reiniciado) y 6/6 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r3-resultado.txt`.

## Cambio aprobado C3 (2026-12-29)
- **B-048:** al proveedor se le paga como máximo el **neto** (total − ISR e ITBIS retenidos); el gasto queda pagado al cubrir el neto. La pantalla muestra «Saldo neto a pagar al proveedor».

## Cambio aprobado M5 (2026-12-30)
- **B-054:** si el proveedor es persona física (cédula o RNC de persona) y la categoría es 02 (servicios) o 03 (arrendamientos), el ISR retenido se propone con el porcentaje de Configuración sobre el subtotal, con un aviso. Si el usuario lo escribe, se respeta; al editar un gasto se mantiene lo guardado.

## Cambio aprobado M6 (2026-12-31, B-080)
- El proveedor es un **buscador predictivo**: al escribir se muestran las coincidencias por nombre (sin distinguir acentos ni mayúsculas) o por RNC o cédula (con o sin guiones, desde 3 dígitos); se elige con clic o con las flechas y Enter. Escape cierra la lista sin cerrar el formulario.
