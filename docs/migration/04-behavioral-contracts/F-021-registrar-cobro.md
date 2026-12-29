# Contrato F-021 — Registrar cobro

Módulo M04 Cobros · Prioridad P1 · Ruta `/cobros` (sección de facturas pendientes) · Fuente: `cobros.tsx` (`registrar`), RPC `registrar_cobro` (versión de 6 parámetros), plantilla de correo `recibo-cobro`. Fixtures: 4 cobros [V].
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Actor y permisos
| Rol | Menú | Registrar |
|---|---|---|
| administrador, agente | sí | sí [V] |
| contador | **no** en el menú (entra por URL) | sí [C] |
- `registrar_cobro` filtra la factura por la empresa de `profiles` (no exige aal2) y **no comprueba el rol** (B-014) [C]. Otra empresa → "Factura no encontrada" [V]. Sin anónimo desde ADR-005.

## Precondiciones
- La factura aparece en la lista solo si está **`pendiente`**: crédito sin saldar. Las de contado nacen pagadas y nunca aparecen [C].
- La RPC **no comprueba el estado**: llamada directamente acepta facturas anuladas, cerradas o pagadas [C].

## Entradas
| Campo | Por defecto | Validación en la UI | En la RPC |
|---|---|---|---|
| Monto | saldo pendiente (total − pagado) | > 0 ("Monto inválido"). **Sin tope** [C] | ninguna (acepta negativos y sobrepagos) [C] |
| Fecha | hoy | obligatoria [C] | — |
| Método | efectivo | efectivo, transferencia, cheque, depósito [C] | texto libre |
| Banco | — | obligatorio si el método no es efectivo ("Selecciona el banco"); solo bancos activos [C] | de la empresa ("Banco no válido") [C] |
| Nota | — | opcional | — |

## Comportamiento esperado
1. `registrar_cobro(_factura_id, _monto, _metodo, _fecha, _banco_id, _nota)` [V]:
   - asiento "Cobro Factura <NCF>": débito a Caja `1.1.01.01` por el monto, crédito a Clientes CxC `1.1.02.01` (siempre Caja, también en transferencias y cheques) [C];
   - `cobros` en estado `activo` [V];
   - `facturas.monto_pagado += monto`; pasa a `pagada` si `monto_pagado ≥ total` [V];
   - `logs_auditoria` "Registro de Cobro" [C].
2. Toast "Cobro registrado" y diálogo de **recibo** con el monto, el pendiente restante, el método, el banco y la nota, más la opción de enviarlo por correo (destinatario por defecto: el email del cliente) [C].

## Efectos secundarios
- Disparadores: recálculo de cuotas de la factura (`fn_recalc_cuotas_por_factura`) [C][V]; webhooks `cobro.created`, `factura.updated` y `factura.paid` si se salda [C].
- Correo del recibo (opcional, plantilla `recibo-cobro`) por la misma ruta que F-015, **con el mismo problema de B-025** [C].

## Errores
- "Monto inválido", "Selecciona la fecha del cobro", "Selecciona el banco", "Factura no encontrada", "Banco no válido" [C].

## Casos límite
- **Sobrepago:** monto mayor que el saldo → `monto_pagado > total`, factura `pagada` [C].
- **Cobro sobre factura anulada (RPC directa):** si cubre el total, **la anulada pasa a `pagada`** [C].
- Todos los cobros se contabilizan en Caja, aunque sean por banco [C].
- **Pago inicial de F-013:** llama a `registrar_cobro` con **4 parámetros**. Hay 3 versiones de la función (4, 5 y 6 parámetros, las dos últimas con valores por defecto), así que la llamada es **ambigua** y PostgREST probablemente responde "Could not choose the best candidate function" (PGRST203). Si es así, **el pago inicial falla siempre** y el usuario ve "Factura creada, pero no se pudo registrar el pago inicial…" [U] (U-026).

## Señales observables en la UI
- Captura `cobros.png` por rol [V].

## Incertidumbres
- **U-026 (nueva, prioritaria):** verificar por HTTP (PostgREST) en local la llamada de 4 parámetros del pago inicial. En producción, conteo sin datos: `select count(*) from cobros where metodo = 'Pago inicial'` (0 indicaría que nunca ha funcionado).

## Hallazgos (al backlog)
- B-032: sin tope de saldo ni monto positivo en el servidor; cobros sobre facturas anuladas o cerradas; todo a Caja aunque sea por banco; 3 versiones de `registrar_cobro` (ambigüedad y riesgo de mantenimiento).

## Verificación
- En local: cobro parcial, total y con sobrepago; método con y sin banco; banco de otra empresa; RPC sobre una anulada; pago inicial de F-013 por HTTP.

## Verificación en lote (2026-12-21)
- [V] V08: un cobro por total + 500 sobre una factura **anulada** la dejó en **`pagada`** con pagado 1680 de un total de 1180.
- [V] U-026 confirmada por HTTP: la llamada de 4 parámetros devuelve PGRST203 (HTTP 300); la de 6, HTTP 200.
- Evidencia: `.corpus/pruebas/verificacion-contratos-p1.txt` (local, esquema vivo + B-015 + B-018/B-019, fixtures, ROLLBACK).

## Verificación R2 (2026-12-23)
- [V] Cobrar 1000 de una factura a crédito → `registrar_cobro` de 6 parámetros 200, "Cobro registrado", diálogo "Recibo de pago"; factura `pendiente` con pagado 1000; cobro `activo` con asiento.
- Suite `e2e/r2-ventas-cobros.mjs`: **19/19 con la construcción propia y con la de Lovable** (local, entorno reiniciado) y 6/6 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r2-resultado.txt`.

## Cambio aprobado C2a (2026-12-28, ADR-018)
- **B-032:** un cobro debe ser mayor que cero, no superar el saldo pendiente y no aplicarse a facturas anuladas, cerradas o ya pagadas. Efectivo (y pago inicial) → Caja General (1.1.01.01); transferencia, depósito y cheque → Banco Principal (1.1.01.02). Una sola versión de `registrar_cobro`.
