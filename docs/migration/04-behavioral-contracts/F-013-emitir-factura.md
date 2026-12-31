# Contrato F-013 — Emitir factura

Módulo M03 Ventas · Prioridad P1 · Ruta `/facturas/nueva` (sin `?id=`; con `?id=` es F-014) · Fuente: `src/routes/_authenticated/facturas.nueva.tsx`, RPC `crear_factura` y `registrar_cobro` (4 parámetros), disparadores de `facturas`, `factura_lineas` y `factura_cuotas` (esquema vivo). Fixtures y verificación del 2026-12-21.
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Actor y permisos
| Rol | Menú | Puede emitir |
|---|---|---|
| administrador | sí | sí [V] |
| contador | sí | sí [C] |
| agente_facturacion | sí | sí [V] (factura F10 de los fixtures) |
| super_admin | no | solo en su propia empresa [C] |
- `crear_factura` es SECURITY DEFINER y **no comprueba el rol**: basta con sesión y perfil con empresa (B-014). La empresa sale de `profiles`, así que **no exige aal2** con 2FA [C].
- El `UPDATE` posterior de `fecha_vencimiento` sí pasa por la RLS `fact_update` (administrador, contador, agente) [C].

## Precondiciones
- Sesión y perfil con empresa [C].
- Secuencia NCF activa del tipo elegido en `ncf_secuencias` (la crea `seed_tenant_defaults` para B01, B02, B04 y B15). Sin ella: "Secuencia NCF no configurada para …" [C].
- Cuentas `1.1.01.01`, `1.1.02.01`, `4.1.01` y `2.1.02.01` del plan sembrado (si faltan, las líneas del asiento quedan con cuenta nula y fallan por `NOT NULL`) [U].
- **No** se comprueba el estado de la suscripción ni el límite mensual del plan: el límite solo se avisa en el dashboard (`SubscriptionBanner`) [C].

## Entradas
| Campo | Por defecto | Opciones / validación en la UI | En la RPC |
|---|---|---|---|
| Cliente | — | obligatorio ("Selecciona un cliente"). La lista trae **todos** los clientes de la empresa, incluidos los inactivos [C] | `cliente_id` sin validar contra la empresa (FK a `clientes`) [C] |
| Tipo NCF | B01 | B01 Crédito Fiscal, B02 Consumo, B15 Gubernamental. **B04 no se ofrece** [C] | `siguiente_ncf_libre` |
| Condición | Contado | Contado, Crédito | — |
| Fecha | hoy | cualquier fecha, pasada o futura, sin límite [C] | — |
| Descuento | monto, 0 | Monto fijo (RD$) o Porcentaje (%); **sin validar** (puede superar 100 % o el subtotal) [C] | `calcular_descuento_abs` |
| Líneas | 1 línea vacía (cantidad 1, precio 0, ITBIS 18) | cada línea: descripción no vacía, cantidad > 0, precio ≥ 0 ("Revisa las líneas"). Elegir un producto (solo **activos**) rellena descripción ("código — nombre"), precio e ITBIS. ITBIS: 18, 16 o 0 [C] | sin validación propia |
| Plan de cuotas (solo crédito) | ninguno | "Distribuir" en 2–12 cuotas mensuales a partir de la fecha, o cuotas a mano. **Suma = total − pago inicial (±0,05)**; si no, un toast con el detalle [C] | inserta las cuotas tal cual |
| Pago inicial (crédito) | 0 | se recorta a [0, total] [C] | cobro aparte |
| Días de crédito (crédito sin cuotas) | — | vencimiento = fecha + días [C] | — |

## Comportamiento esperado (camino feliz)
1. Guardar → `crear_factura(...)` [V]:
   - NCF siguiente libre del tipo (`prefijo` + 8 dígitos, saltando los NCF ya usados) [V];
   - subtotal = Σ cantidad × precio; ITBIS = Σ línea × tasa; descuento absoluto; **total = subtotal − descuento + ITBIS**. El ITBIS se calcula **sobre el subtotal sin descontar** [C][V] (ver U-023);
   - `facturas` con estado **`pagada` si es contado** y `pendiente` si es crédito. `monto_pagado` queda en 0 también en contado [C];
   - `factura_lineas`, y `factura_cuotas` si es crédito con plan;
   - asiento: débito a Caja (contado) o Clientes CxC (crédito) por el total; crédito a Ingresos por subtotal − descuento; crédito a ITBIS por pagar si ITBIS > 0 [V];
   - `logs_auditoria` "Creacion de Factura".
2. Después, desde la UI: `UPDATE facturas.fecha_vencimiento` = la última cuota, o fecha + días de crédito, o `null` (contado) [C].
3. Si es crédito con pago inicial > 0: `registrar_cobro(factura, inicial, 'Pago inicial', fecha)` [C].
4. Toast "Factura creada con NCF asignado" (+ " y pago inicial registrado") y vuelta a `/facturas` [C].

## Efectos secundarios
- **Stock:** por cada línea con producto que controla inventario, movimiento `venta` y descuento de stock, que puede quedar negativo (F-012) [V].
- **Cuotas:** disparador `fn_recalc_cuotas_por_insert` [C].
- **Webhooks** (si hay endpoints): `factura.created` al insertar; **`factura.updated` también al crear**, por el `UPDATE` de `fecha_vencimiento` (incluso en contado, que pone `null`) [C]; `factura.paid` si un cobro la salda.
- **Correo:** ninguno al emitir. El envío por correo es una acción aparte (F-015) [C].

## Errores
- Validaciones de la UI: "Selecciona un cliente", "Revisa las líneas" y la de la suma de cuotas [C].
- Errores de la RPC (por ejemplo, secuencia NCF no configurada) en un toast crudo; la factura no se crea [C].
- **Fallo del vencimiento:** solo `console.error`; el usuario ve éxito y la factura queda sin `fecha_vencimiento` [C].
- **Fallo del pago inicial:** la factura **queda creada**; toast "Factura creada, pero no se pudo registrar el pago inicial (…) Regístralo manualmente desde Cobros." [C].
- **No es atómico:** la RPC, el vencimiento y el pago inicial son tres llamadas independientes [C].

## Casos límite
- Borrar todas las líneas → la validación pasa (no hay líneas que revisar) → factura con total 0 y asiento en 0 [C].
- Descuento mayor que el subtotal → total menor que el ITBIS o negativo [C].
- Cliente inactivo facturable [C].
- Fecha retroactiva con un NCF nuevo: el NCF no sigue el orden de las fechas [C].
- Contado: `pagada` sin ninguna fila en `cobros`, así que los reportes de cobros no lo incluyen [C][U].
- Un NCF ya usado se salta (bucle de hasta 10 000 intentos) [C].
- Doble clic: el botón se deshabilita mientras guarda ("Guardando…") [C].

## Señales observables en la UI
- Formulario con Cliente, Tipo NCF, Condición, Fecha, Tipo y valor de descuento, Líneas (producto, descripción, cantidad, precio, ITBIS) y "Plan de cuotas" en crédito; totales (Subtotal, Descuento, ITBIS, Total); botón "Guardar factura" [V]. Captura: `.corpus/screenshots/2026-12-21/<usuario>/facturas__nueva.png`.

## Incertidumbres
- U-023 (nueva): ¿es correcto fiscalmente calcular el ITBIS sobre el subtotal **sin** descontar? En la réplica se conserva; si es un error, irá al backlog.
- ¿Las facturas de contado deben generar un cobro (reportes de caja)? Se conserva el comportamiento actual.

## Hallazgos (al backlog)
- B-023: la emisión no es atómica (vencimiento y pago inicial fuera de la RPC; el fallo del vencimiento es silencioso); factura sin líneas posible; descuento sin validar; webhook `factura.updated` espurio al crear; el límite del plan no se aplica; clientes inactivos facturables.

## Verificación
- **Réplica:** con los fixtures, emitir B01, B02 y B15 en contado y crédito (con y sin cuotas, con pago inicial, con descuento en % y en monto) y comparar campo a campo con la función original en el Supabase local: NCF, totales, `fecha_vencimiento`, cuotas, asiento, stock, `logs_auditoria` y `webhook_deliveries`.
- **Casos de error:** sin cliente, línea inválida, cuotas que no suman, secuencia NCF desactivada.

## Verificación en lote (2026-12-21)
- [V] V07: factura **sin líneas** → total 0, estado `pagada`; contado con `monto_pagado = 0`; al crear salen **3 webhooks** (`factura.created`, `factura.updated`, `factura.updated`): uno de `crear_factura` (`UPDATE asiento_id`) y otro del `UPDATE` de vencimiento de la UI.
- [V] U-026 (por HTTP): el **pago inicial falla siempre** → PGRST203, HTTP 300; la factura queda creada sin el cobro y la UI muestra "Factura creada, pero no se pudo registrar el pago inicial…". El contrato pasa de [U] a **[V]**.
- Evidencia: `.corpus/pruebas/verificacion-contratos-p1.txt` (local, esquema vivo + B-015 + B-018/B-019, fixtures, ROLLBACK).

## Verificación R2 (2026-12-23)
- [V] El agente emite B02 de contado (200): NCF `B02` + 8 dígitos, `pagada` con `monto_pagado` 0, 1000 + 180 = 1180, asiento, vencimiento nulo; webhooks `factura.created` y `factura.updated` espurio (B-023).
- [V] Crédito B01 con pago inicial y 2 cuotas: la factura se crea, las cuotas suman total − inicial, y el **pago inicial falla** (`registrar_cobro` de 4 parámetros → HTTP 300, PGRST203) con el aviso "…no se pudo registrar el pago inicial" (B-032). Nota: el pago inicial se indica **antes** de distribuir las cuotas (la distribución usa total − inicial).
- Suite `e2e/r2-ventas-cobros.mjs`: **19/19 con la construcción propia y con la de Lovable** (local, entorno reiniciado) y 6/6 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r2-resultado.txt`.

## Cambio aprobado C2a (2026-12-28, ADR-018)
- **B-032:** el pago inicial al crear una factura a crédito **se registra** (antes fallaba siempre: PGRST203), con su asiento en Caja.

## Cambio aprobado C4 (2026-12-29)
- **B-076:** `crear_factura` rechaza un cliente de otra empresa con «Cliente no encontrado», como ya hacían la API y `actualizar_factura`.

## Cambio aprobado D1 (2026-12-30, U-023)
- El **ITBIS se calcula después del descuento**: el descuento se reparte entre las líneas en proporción a su importe y cada línea guarda su ITBIS ya descontado (la suma de las líneas coincide con el del documento). Ejemplo: 1 000 al 18 % con 10 % de descuento → ITBIS 162, total 1 062 (antes 180 y 1 080). Sin descuento no cambia nada. Los documentos ya emitidos no se recalculan (decisión del usuario).

## Cambio aprobado M5 (2026-12-30)
- **B-054:** las opciones de ITBIS de cada línea son las de Configuración y la principal es la de una línea nueva (antes 18/16/0 fijos).

## Cambio aprobado M6 (2026-12-31, B-080)
- El cliente es un **buscador predictivo**: al escribir se muestran las coincidencias por nombre (sin distinguir acentos ni mayúsculas) o por RNC o cédula (con o sin guiones, desde 3 dígitos); se elige con clic o con las flechas y Enter. Escape cierra la lista sin cerrar el formulario.
