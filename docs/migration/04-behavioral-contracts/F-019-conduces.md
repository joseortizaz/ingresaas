# Contrato F-019 — Conduces (notas de entrega)

Módulo M03 Ventas · Prioridad P1 · Rutas `/conduces`, `/conduces/nueva[?id=]`; botón "Crear conduce" en `/facturas/$id` · Fuente: `conduces.index.tsx`, `conduces.nueva.tsx`, RPC `crear_conduce`, `actualizar_conduce`, `cambiar_estado_conduce` y `crear_conduce_desde_factura` (migración `20261117120000_conduces.sql`, PR #14). Fixtures: los 4 estados más uno desde factura [V].
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Actor y permisos
- Administrador, contador y agente. **Estas RPC sí comprueban el rol** (`has_role` de los tres) y usan `current_tenant_id()`, que respeta la 2FA [C]. Es el modelo que deberían seguir las demás (B-014).
- `crear_conduce_desde_factura` no comprueba el rol directamente, pero llama a `crear_conduce`, que sí lo hace [C].
- Otra empresa → "Conduce no encontrado" / "Factura no encontrada" [V].
- super_admin: no ve conduces de otras empresas [V].

## Entradas (crear o editar)
| Campo | Validación |
|---|---|
| Cliente | de la empresa ("Cliente no encontrado") [C] |
| Fecha | por defecto hoy (`COALESCE(_fecha, CURRENT_DATE)`) [C] |
| Dirección de entrega, transportista, vehículo, notas | opcionales |
| Líneas | al menos una ("El conduce necesita al menos una línea"); cada una con descripción y cantidad > 0 ("Cada línea necesita descripción y cantidad mayor que cero"; además `CHECK cantidad > 0`). Unidad y producto opcionales. **Sin precios** [C] |
| Factura asociada | opcional; de la empresa ("Factura no encontrada") [C] |

## Comportamiento esperado
1. **Crear** → número **`CON-` + 6 dígitos** = máximo + 1 por empresa; estado `borrador` [C][V].
2. **Editar:** solo en `borrador` ("Solo se pueden editar conduces en borrador") [C].
3. **Desde factura** (`/facturas/$id` → "Crear conduce", oculto si la factura está anulada): copia las líneas de la factura, deja el conduce en borrador y lo abre en `/conduces/nueva?id=` → "Conduce creado en borrador". Rechaza facturas anuladas ("No se puede crear un conduce de una factura anulada") y sin líneas [C][V].
4. **Transiciones** (validadas en el servidor) [C][V]:
   - borrador → Despachar → despachado;
   - borrador / despachado → Entregar (diálogo "quién recibió", fecha de entrega) → entregado;
   - borrador / despachado → Anular (motivo obligatorio: "Indica el motivo de la anulación") → anulado;
   - despachado → volver a borrador;
   - cualquier otro cambio → "Cambio de estado no permitido (A → B)".
5. **PDF** del conduce (jsPDF), sin precios [C]. La lista muestra "Recibió: …" (entregados) y el motivo (anulados) [C].

## Efectos secundarios
- `conduces` y `conduce_lineas` [C]. **No mueve inventario** (el stock se descuenta al facturar, F-012/F-013) [C]. Sin asiento y sin webhook [C].

## Errores
- Los mensajes de las RPC indicados arriba, en un toast [C].

## Casos límite
- Numeración `MAX + 1` sin restricción única conocida (concurrencia) [U].
- Se pueden crear varios conduces de la misma factura (no hay control de unicidad ni de cantidades entregadas) [C].
- Entregado y anulado son finales [C].

## Señales observables en la UI
- Capturas `conduces.png`, `conduces__nueva.png` por rol [V].

## Hallazgos (al backlog)
- B-030 (menor): conduces múltiples por factura sin control de cantidades; numeración `MAX + 1`.

## Verificación
- En local: crear, editar, desde factura (normal y anulada), todas las transiciones válidas e inválidas, con los tres roles y con un usuario de otra empresa; stock sin cambios.

## Verificación R2 (2026-12-23)
- [V] "Crear conduce" desde la factura → 200, "Conduce creado en borrador", abre `/conduces/nueva`, `CON-` + 6 dígitos ligado a la factura; Despachar → 204, `despachado`.
- Suite `e2e/r2-ventas-cobros.mjs`: **19/19 con la construcción propia y con la de Lovable** (local, entorno reiniciado) y 6/6 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r2-resultado.txt`.

## Cambio aprobado M6 (2026-12-31, B-080)
- El cliente es un **buscador predictivo**: al escribir se muestran las coincidencias por nombre (sin distinguir acentos ni mayúsculas) o por RNC o cédula (con o sin guiones, desde 3 dígitos); se elige con clic o con las flechas y Enter. Escape cierra la lista sin cerrar el formulario.
