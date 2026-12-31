# Contrato F-012 — Productos e inventario

Módulo M03 Ventas · Prioridad P1 · Ruta `/productos` · Fuente: `src/routes/_authenticated/productos.tsx`, RPC `registrar_movimiento_inventario`, disparador `fn_descontar_stock_factura` (esquema vivo), fixtures del 2026-12-21.
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Actor y permisos
| Rol | Menú | Ver | Crear / editar producto (RLS) | Movimientos de stock |
|---|---|---|---|---|
| administrador | sí | su empresa [V] | sí [V] | sí (RPC) [V] |
| contador | sí | su empresa [V] | sí [C] | sí [C] |
| agente_facturacion | sí | su empresa [V] | **sí** (`productos_insert/update` lo incluyen) [C] | **sí por la RPC**, aunque la RLS de `movimientos_inventario` (`mov_inv_insert`) no lo incluye: la RPC es SECURITY DEFINER y no comprueba el rol [C] |
| super_admin | no | no ve productos de otras empresas (sin política de superadmin) [V] | — | — |

Borrar: la RLS lo permite a administrador y contador (`productos_delete`), pero **la UI no tiene botón de borrar** [C].

## Precondiciones
- Sesión con empresa. La RPC toma la empresa de `profiles` (no de `current_tenant_id()`), así que **no exige aal2** con 2FA activa [C].

## Entradas — producto
| Campo | Por defecto | Validación |
|---|---|---|
| `nombre` | — | obligatorio ("El nombre es obligatorio") [C] |
| `codigo`, `descripcion` | vacío | ninguna |
| `precio` | 0 | número, sin mínimo (acepta negativos) [C] |
| `tasa_itbis` | 18 | lista: 18 %, 16 %, Exento 0 % |
| `unidad` | "unidad" | texto libre |
| `controla_inventario` | sí | "Controlar stock" / "No controlar (servicio)" |
| `stock` (stock inicial) | 0 | solo al crear; deshabilitado al editar [C] |
| `stock_minimo` | 0 | número |
| `activo` | Activo | Activo / Inactivo |

## Entradas — movimiento (diálogo Entrada, Salida o Ajuste)
| Tipo | Campo | Regla en la UI | Regla en la RPC | Efecto en el stock |
|---|---|---|---|---|
| entrada | cantidad | > 0 | > 0 | `+cantidad` |
| salida | cantidad | > 0 | > 0 | `−cantidad`, **puede quedar negativo** [C] |
| ajuste | stock final | ≥ 0 | **> 0** | `stock = valor` |
Además: `motivo` opcional; la fecha es la de hoy (la UI no la envía) [C].

## Comportamiento esperado
1. Lista ordenada por nombre con código, precio, ITBIS, stock (o "—" si no controla), estado y acciones [V].
2. El stock se marca en rojo cuando `stock ≤ stock_minimo` [C].
3. Crear: `insert` con el stock inicial **sin crear un movimiento** (el historial no muestra el stock inicial) [C] → "Producto creado".
4. Editar: `update` sin el campo stock → "Producto actualizado" [C].
5. Entrada, Salida o Ajuste (solo si controla inventario) → RPC `registrar_movimiento_inventario` → fila en `movimientos_inventario` (con `cantidad = |delta|`, stock anterior y nuevo) y `productos.stock` actualizado → "Movimiento registrado" [C][V].
6. Historial: los últimos 50 movimientos del producto (fecha, tipo, cantidad, stock anterior y nuevo, motivo) [C].

## Efectos secundarios
- `productos` (insert y update); `movimientos_inventario` más `productos.stock` (RPC) [C].
- **Venta (F-013):** cada línea de factura con `producto_id` de un producto que controla inventario descuenta stock (disparador `fn_descontar_stock_factura`, movimiento tipo `venta`). **No comprueba que haya stock suficiente**: puede quedar negativo [C]. Los fixtures muestran 12 movimientos y 2 productos bajo el mínimo [V].
- Sin asiento contable de inventario y sin webhooks [C].

## Errores
- Mensajes de la RPC: "Producto no encontrado" (otra empresa o inexistente) [V], "Cantidad debe ser mayor a 0" [C]. Errores de Supabase crudos en un toast [C].

## Casos límite
- **Ajuste a 0 imposible:** la UI deja "stock final = 0", pero la RPC lo rechaza ("Cantidad debe ser mayor a 0") [C].
- Ajuste al mismo valor que el stock actual → un movimiento con cantidad 0 [C].
- Salida mayor que el stock → stock negativo sin aviso [C].
- Productos inactivos: siguen en la lista; si aparecen al facturar se ve en F-013 [U].
- Un producto marcado "No controlar" deja de tener botones de movimiento; su stock anterior queda congelado [C].

## Señales observables en la UI
- Título "Productos y servicios", subtítulo "Catálogo para facturar" [V]. Captura: `.corpus/screenshots/2026-12-21/<usuario>/productos.png`.

## Incertidumbres
- U-022 (ampliada): confirmar en local que el agente crea y edita productos (la RLS lo permite) y registra movimientos (por la RPC).

## Hallazgos (al backlog)
- B-022 (ampliado): el ajuste a 0 es imposible; el stock puede ser negativo; el stock inicial no deja movimiento; no hay chequeo de rol en la RPC de movimientos (incoherente con su RLS).

## Verificación
- Con los fixtures: entrada, salida, ajuste (incluido 0) y salida mayor que el stock, como admin y como agente; facturar un producto con poco stock y comparar `productos.stock` y `movimientos_inventario` con los esperados; capturas por rol.

## Verificación en lote (2026-12-21)
- [V] V05: el agente **crea productos** (RLS) y **mueve stock** (RPC sin chequeo de rol).
- [V] V06: ajuste a 0 → "Cantidad debe ser mayor a 0"; una salida de 9999 deja el stock en **−9951**.
- Evidencia: `.corpus/pruebas/verificacion-contratos-p1.txt` (local, esquema vivo + B-015 + B-018/B-019, fixtures, ROLLBACK).

## Verificación R2 (2026-12-23)
- [V] El agente crea productos (201) y registra entrada y salida (RPC 200, "Movimiento registrado"); el stock queda negativo (−5) sin aviso; el stock inicial no deja movimiento (B-022).
- Suite `e2e/r2-ventas-cobros.mjs`: **19/19 con la construcción propia y con la de Lovable** (local, entorno reiniciado) y 6/6 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r2-resultado.txt`.

## Cambio aprobado M5 (2026-12-30)
- **B-054:** la tasa de ITBIS del producto se elige entre las de Configuración (principal, reducida, exento; se conserva la del producto si es otra); la principal es la de un producto nuevo.
