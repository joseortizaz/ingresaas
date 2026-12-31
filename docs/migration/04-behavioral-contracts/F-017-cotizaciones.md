# Contrato F-017 — Cotizaciones (crear, editar, estados y PDF)

Módulo M03 Ventas · Prioridad P1 · Rutas `/cotizaciones`, `/cotizaciones/nueva[?id=]` · Fuente: `cotizaciones.index.tsx`, `cotizaciones.nueva.tsx`, RPC `crear_cotizacion` y `actualizar_cotizacion`, RLS de `cotizaciones`. Fixtures: los 6 estados [V].
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Actor y permisos
| Rol | Menú | Ver | Crear / editar (RPC) | Cambiar estado (`UPDATE` directo, RLS `cot_update`) |
|---|---|---|---|---|
| administrador, contador, agente | sí | su empresa [V] | sí. Las RPC no comprueban el rol [C] | sí [C] |
| super_admin | no | **no** ve cotizaciones de otras empresas (sin política) [V] | — | — |
- La RLS permite borrar a administrador y contador (`cot_delete`), pero **la UI no tiene botón de borrar** [C].

## Entradas (crear o editar)
| Campo | Por defecto | Validación |
|---|---|---|
| Cliente | — | obligatorio ("Selecciona un cliente"); incluye los inactivos [C] |
| Fecha | hoy | libre |
| Validez (días) | 30 | número libre, sin mínimo [C] |
| Descuento | monto / 0 | sin validar [C] |
| Líneas | 1 vacía | descripción y cantidad > 0 ("Revisa las líneas"). **El precio no se valida** (a diferencia de F-013) [C]. Producto opcional (solo activos) |
| Notas | vacío | texto libre |

## Comportamiento esperado
1. **Crear** → `crear_cotizacion` → número **`COT-` + 6 dígitos** = máximo existente + 1 en la empresa; estado `borrador`; totales como F-013 (ITBIS sobre el subtotal sin descontar) → "Cotización creada" [C][V].
2. **Editar:** solo en `borrador` (si no, "Solo se editan cotizaciones en borrador" y vuelta a la lista) → `actualizar_cotizacion` → "Cotización actualizada" [C].
3. **Lista** ordenada por `created_at` descendente; si falla la consulta, se muestra el error (no una lista vacía) [C].
4. **Transiciones de estado** (botones; `UPDATE estado` directo → "Estado actualizado") [C]:
   - borrador → **Enviar** → enviada;
   - enviada → **Aprobar** → aprobada;
   - enviada / aprobada → **Rechazar** → rechazada, o **Vencida** → vencida;
   - rechazada / vencida → **Reabrir** → enviada;
   - enviada / aprobada → **Facturar** (F-018) → convertida.
5. **PDF** (jsPDF): mismo formato que la factura, con el número `COT-…` en lugar del NCF y "Válida por N días (vence <fecha + validez>)" → `<numero>.pdf` [C].

## Efectos secundarios
- `cotizaciones` y `cotizacion_lineas` [C]. Sin asiento, sin stock, sin webhook y sin `logs_auditoria` [C].

## Errores
- Validaciones de la UI; errores de la RPC o del `UPDATE` en un toast crudo [C].

## Casos límite
- **"Enviar" no envía nada:** solo cambia el estado; no hay correo de cotización [C].
- **Sin vencimiento automático:** la validez solo se muestra en el PDF; pasar a `vencida` es manual [C].
- La numeración con `MAX + 1` puede repetirse si dos usuarios crean a la vez (no hay restricción única conocida) [U].
- Los cambios de estado no validan la transición en el servidor: con la RLS se puede poner cualquier estado [C].
- Precio negativo aceptado en las líneas [C].

## Señales observables en la UI
- Estados con color: rechazada (rojo), convertida (primario), vencida (ámbar) [C]. Capturas: `cotizaciones.png`, `cotizaciones__nueva.png` [V].

## Hallazgos (al backlog)
- B-028: "Enviar" no envía; sin vencimiento automático; transiciones sin validar en el servidor; numeración `MAX + 1` sin unicidad; precio sin validar.

## Verificación
- Crear y editar en local; recorrer todas las transiciones; comparar el número, los totales y el PDF; intentar editar una no-borrador.

## Verificación en lote (2026-12-21)
- [V] V12: el agente cambió una cotización `convertida` a `borrador` con un `UPDATE` directo (la RLS lo permite).
- Evidencia: `.corpus/pruebas/verificacion-contratos-p1.txt` (local, esquema vivo + B-015 + B-018/B-019, fixtures, ROLLBACK).

## Verificación R2 (2026-12-23)
- [V] Crear (200, "Cotización creada", `COT-` + 6 dígitos, borrador); Enviar y Aprobar ("Estado actualizado").
- [V] **Causa de B-029:** `crear_cotizacion` no guarda `producto_id` en `cotizacion_lineas` (la columna existe), aunque la línea se elija desde un producto.
- Suite `e2e/r2-ventas-cobros.mjs`: **19/19 con la construcción propia y con la de Lovable** (local, entorno reiniciado) y 6/6 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r2-resultado.txt`.

## Cambio aprobado D1 (2026-12-30, U-023)
- El **ITBIS se calcula después del descuento**: el descuento se reparte entre las líneas en proporción a su importe y cada línea guarda su ITBIS ya descontado (la suma de las líneas coincide con el del documento). Ejemplo: 1 000 al 18 % con 10 % de descuento → ITBIS 162, total 1 062 (antes 180 y 1 080). Sin descuento no cambia nada. Los documentos ya emitidos no se recalculan (decisión del usuario).

## Cambio aprobado M5 (2026-12-30)
- **B-054:** mismas opciones de ITBIS que en las facturas (Configuración).

## Cambio aprobado M6 (2026-12-31, B-080)
- El cliente es un **buscador predictivo**: al escribir se muestran las coincidencias por nombre (sin distinguir acentos ni mayúsculas) o por RNC o cédula (con o sin guiones, desde 3 dígitos); se elige con clic o con las flechas y Enter. Escape cierra la lista sin cerrar el formulario.
