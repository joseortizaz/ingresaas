# Contrato F-014 — Editar factura

Módulo M03 Ventas · Prioridad P1 · Ruta `/facturas/nueva?id=<factura>` (botón "Editar" de `/facturas` y enlaces desde Clientes) · Fuente: `facturas.nueva.tsx` (modo edición), RPC `actualizar_factura` (esquema vivo).
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Actor y permisos
- Mismos roles que F-013 (administrador, contador, agente). `actualizar_factura` es SECURITY DEFINER, filtra por la empresa de `profiles` (no exige aal2) y **no comprueba el rol** [C].
- Otra empresa → "Factura no encontrada" [C].

## Precondiciones
- La factura existe, es de la empresa y **no está `anulada` ni `cerrada`**. La UI comprueba lo mismo al cargar: toast "Factura <estado> no puede editarse" y vuelta a `/facturas` [C].
- En la práctica **ninguna precondición basta**: la edición falla siempre (ver "Comportamiento real") [V].

## Entradas
- Las mismas que F-013, salvo el **tipo de NCF, que no se puede cambiar** (selector deshabilitado) y el **pago inicial, que no aplica al editar** [C].
- Al cargar, la UI rellena cliente, tipo NCF, condición, fecha, descuento, líneas y cuotas, y deduce los días de crédito de `fecha_vencimiento − fecha` [C].

## Comportamiento esperado según el código
1. `actualizar_factura`: recalcula subtotal, ITBIS, descuento y total igual que F-013 [C].
2. **Revierte el stock** de las líneas anteriores (movimientos `anulacion_venta` "Edición de factura") y **borra** las líneas, las cuotas y el asiento anterior [C].
3. Actualiza la factura (cliente, condición, fecha y totales; el NCF y el tipo no cambian). Estado [C]:
   - `pagada` si `monto_pagado ≥ total` y total > 0;
   - `pagada` si es contado y `monto_pagado = 0`;
   - si no, `pendiente`.
4. Reinserta las líneas (el disparador vuelve a descontar el stock) y las cuotas si es crédito [C].
5. Crea un asiento nuevo "Factura <NCF> (editada)" y `logs_auditoria` "editar_factura" (con `tenia_pagos`, total anterior y total nuevo) [C].
6. En la UI: `UPDATE fecha_vencimiento` como en F-013; toast "Factura actualizada"; vuelta a `/facturas` [C].

## Comportamiento real: la edición falla SIEMPRE [V]
Dos fallos independientes; cualquiera de ellos basta:
1. **Clave foránea:** la función borra el asiento anterior (`DELETE FROM asientos_contables`) **antes** de poner `facturas.asiento_id = NULL`. `facturas_asiento_id_fkey` lo impide: *update or delete on table "asientos_contables" violates foreign key constraint "facturas_asiento_id_fkey"*. Toda factura tiene asiento, así que **ninguna se puede editar** [V].
2. **Cuenta inexistente:** aunque se salvara el punto 1, el asiento nuevo busca la cuenta de ingresos **`4.1.01.01`** (el plan tiene `4.1.01`) → `cuenta_id` NULL → *null value in column "cuenta_id" of relation "asiento_lineas" violates not-null constraint* [V] (probado quitando el FK en una transacción deshecha).
- Para el usuario: un toast con el error crudo y **la factura sin cambios** (la transacción se deshace entera) [V].
- Además, si llegara a completarse, las líneas reinsertadas no rellenan `factura_lineas.total` (queda en 0) [C].
- La réplica debe conservar "editar no funciona" o arreglarlo como slice aprobado (B-024).

## Efectos secundarios (si llega a completarse)
- Stock: reversión más nuevo descuento (dos movimientos por línea) [C].
- Webhooks: `factura.updated` (varios, uno por cada `UPDATE`) y `factura.paid` si pasa a pagada [C].
- **Cobros existentes:** no se tocan. Si el total nuevo es menor que lo cobrado, la factura queda `pagada` con `monto_pagado > total` [C].
- Las cuotas se recrean desde cero; el disparador las recalcula con el `monto_pagado` de la factura [C].

## Errores
- "Factura no encontrada", "Factura <estado> no puede editarse", validaciones de la UI de F-013, error crudo de la base [C].

## Casos límite
- Cambiar de crédito a contado con cobros parciales → `pendiente` (no se cumple `monto_pagado = 0`) [C].
- Cambiar el cliente de una factura ya cobrada: se permite [C].
- Cambiar la fecha a otro período fiscal ya declarado (606/607): se permite [C].
- Facturas pagadas: se pueden editar (solo se bloquean las anuladas y cerradas) [C].

## Señales observables en la UI
- Mismo formulario que F-013, con el tipo NCF deshabilitado; botón "Guardar factura" [C].

## Incertidumbres
- U-024 **resuelta** (2026-12-21): confirmado en local, con dos causas. En producción, el usuario puede confirmarlo sin leer datos: `select count(*) from logs_auditoria where accion = 'editar_factura'` (se espera 0).

## Hallazgos (al backlog)
- B-024: cuenta de ingresos `4.1.01.01` inexistente (edición rota o asiento con otra cuenta); `factura_lineas.total` en 0 tras editar; se pueden editar facturas pagadas, cambiarles cliente o período y dejar `monto_pagado > total`.

## Verificación
- En local con los fixtures: editar una factura de contado y otra de crédito con cuotas y cobros; esperar el error de `cuenta_id`; repetir tras crear la cuenta `4.1.01.01` y comparar stock, asiento, cuotas, `factura_lineas.total` y estado.

## Verificación en lote (2026-12-21)
- [V] V01: edición de una factura B02 pagada → error `facturas_asiento_id_fkey`; sin ese FK, error `cuenta_id` NULL por `4.1.01.01`.
- Evidencia: `.corpus/pruebas/verificacion-contratos-p1.txt`.

## Verificación R2 (2026-12-23)
- [V] Editar → `actualizar_factura` HTTP 409 con el error crudo `facturas_asiento_id_fkey`; la factura no cambia (B-024).
- Suite `e2e/r2-ventas-cobros.mjs`: **19/19 con la construcción propia y con la de Lovable** (local, entorno reiniciado) y 6/6 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r2-resultado.txt`.

## Cambio aprobado C2a (2026-12-28, ADR-018)
- **B-024:** editar una factura **funciona**: asiento nuevo cuadrado con la cuenta de ingresos 4.1.01 y líneas con su total. No se pueden editar facturas con cobros activos ("La factura tiene cobros registrados: anúlalos antes de editarla") ni mover su fecha a otro mes; el cliente debe ser de la empresa.

## Cambio aprobado D1 (2026-12-30, U-023)
- El **ITBIS se calcula después del descuento**: el descuento se reparte entre las líneas en proporción a su importe y cada línea guarda su ITBIS ya descontado (la suma de las líneas coincide con el del documento). Ejemplo: 1 000 al 18 % con 10 % de descuento → ITBIS 162, total 1 062 (antes 180 y 1 080). Sin descuento no cambia nada. Los documentos ya emitidos no se recalculan (decisión del usuario).
