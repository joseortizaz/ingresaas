# Contrato F-018 — Convertir cotización en factura

Módulo M03 Ventas · Prioridad P1 · Botón "Facturar" en `/cotizaciones` · Fuente: `cotizaciones.index.tsx` (`convertir`), RPC `convertir_cotizacion_a_factura` → `crear_factura`.
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Actor y permisos
- Administrador, contador y agente desde la UI. La RPC filtra por la empresa de `profiles` y **no comprueba el rol** (B-014) [C]. Otra empresa → "Cotización no encontrada" [V].

## Precondiciones
- **UI:** cotización en estado `enviada` o `aprobada` (no hace falta aprobarla) [C].
- **RPC:** **no comprueba el estado**. Una cotización `convertida`, `rechazada` o `borrador` también se factura si se llama directamente [C].
- Las de F-013: secuencia NCF y plan de cuentas.

## Entradas
- Solo el id de la cotización. **La UI fija `tipo_ncf = 'B02'`, `condicion = 'contado'` y sin cuotas** [C].

## Comportamiento esperado
1. Copia las líneas de la cotización (descripción, cantidad, precio, ITBIS) → `crear_factura(cliente, B02, contado, CURRENT_DATE, descuento de la cotización, líneas, null)` [C].
2. Factura **B02 de contado con fecha de hoy**, estado `pagada`, NCF, asiento, auditoría y webhook como F-013 [C].
3. Cotización: `estado = 'convertida'` y `factura_id` = la nueva factura [V].
4. Toast "Cotización convertida a factura" [C]. La factura nueva no se abre: queda en `/facturas`.

## Efectos secundarios
- Los de F-013, **excepto el stock:** las líneas se copian **sin `producto_id`**, así que **la venta no descuenta inventario** aunque la cotización usara productos [C].
- Sin la actualización de `fecha_vencimiento` de la UI de F-013 (contado: queda `null`) [C].

## Errores
- "Cotización no encontrada" y errores de `crear_factura` en un toast crudo. Si `crear_factura` falla, la cotización no cambia de estado (misma transacción) [C].

## Casos límite
- Cliente que necesita crédito fiscal (B01) o venta a crédito: la conversión no lo permite; hay que crear la factura a mano en F-013 [C].
- Doble clic en "Facturar": el botón no se deshabilita → posible **doble factura** (la segunda llamada no comprueba el estado) [C][U].
- Fecha de la factura = la de hoy, no la de la cotización [C].
- Los fixtures convirtieron una cotización con B01 llamando a la RPC directamente (la UI no ofrece esa opción) [V].

## Señales observables en la UI
- Botón "Facturar" (icono de verificación) en las filas `enviada` y `aprobada`; después, estado `convertida` [V][C].

## Hallazgos (al backlog)
- **B-029:** la conversión no descuenta stock (pierde `producto_id`); siempre B02 contado con fecha de hoy; la RPC no comprueba el estado (doble facturación posible); el botón no evita el doble clic.

## Verificación
- En local: convertir desde la UI una cotización con productos; comprobar tipo B02, contado, fecha de hoy, stock **sin** cambios, estado y `factura_id`; repetir la llamada RPC sobre la misma cotización y esperar una segunda factura.

## Verificación en lote (2026-12-21)
- [V] V02: el stock **no cambia** al convertir (196 → 196) y la **misma cotización se facturó dos veces** por la RPC.
- Evidencia: `.corpus/pruebas/verificacion-contratos-p1.txt` (local, esquema vivo + B-015 + B-018/B-019, fixtures, ROLLBACK).

## Verificación R2 (2026-12-23)
- [V] Facturar una aprobada → 200, "Cotización convertida a factura"; factura B02 de contado `pagada`; cotización `convertida`; el stock del producto **no cambia** (la línea no guarda el producto, B-029).
- Suite `e2e/r2-ventas-cobros.mjs`: **19/19 con la construcción propia y con la de Lovable** (local, entorno reiniciado) y 6/6 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r2-resultado.txt`.

## Cambio aprobado C2c (2026-12-28)
- **B-029:** se facturan cotizaciones **enviadas o aprobadas**, **una sola vez** (bloqueo de fila; el botón se desactiva mientras se emite). Un diálogo pide **tipo NCF** (B01/B02/B15) y **condición**; a crédito vence a **30 días**, sin cuotas; fecha de hoy. Las líneas conservan el producto y la factura **descuenta stock**. Cliente y productos deben ser de la empresa.
