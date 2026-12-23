# Contrato F-039 — Dashboard

Módulo M07 Reportes · Prioridad P1 · Ruta `/dashboard` (destino tras el login) · Fuente: `dashboard.tsx`, `SubscriptionBanner.tsx`.
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Actor y permisos
- Todos los roles de empresa (sin `roles` en el menú) [V].
- **super_admin:** `beforeLoad` lee `user_roles`; si tiene `super_admin`, redirige a `/superadmin` [V] (captura `super.admin/dashboard.png` → `/superadmin`).
- Los datos salen de la RLS de `facturas` (su empresa) [C].

## Comportamiento esperado
1. **`SubscriptionBanner`** arriba (F-043): avisos de suscripción no activa y de límite mensual (≥ 80 % o alcanzado) [C].
2. Título "Dashboard", "Resumen de tu actividad fiscal del mes" [V].
3. Cuatro indicadores [C]:
   - **Ventas del mes** = Σ `total` de las facturas con `fecha ≥ inicio de mes`, **de cualquier estado, también anuladas y cerradas**;
   - **ITBIS por pagar** = Σ `itbis` de esas mismas facturas (incluidas las anuladas; **no resta** el ITBIS de compras);
   - **Cuentas por cobrar** = Σ (total − pagado) de las facturas `pendiente`, con su número;
   - **Facturas mes** = número de **días con ventas** (cuenta las entradas del gráfico por día), **no el número de facturas**.
4. Gráfico de barras de ventas por día del mes [C].
5. Últimas 10 facturas (por `created_at`) con NCF, fecha, total y estado [C]. Botón "Nueva factura" [V].

## Efectos secundarios
- Ninguno (solo lectura) [C].

## Casos límite
- El filtro es solo `fecha ≥ inicio de mes`, sin tope superior: **las facturas con fecha de meses futuros también suman** en "Ventas del mes" e "ITBIS por pagar" [C].
- Sin facturas → indicadores en 0 y gráfico vacío [C].

## Señales observables en la UI
- Capturas `admin.alfa/dashboard.png` y del resto de roles [V].

## Hallazgos (al backlog)
- **B-035:** "Facturas mes" muestra días con ventas, no facturas; ventas e ITBIS del mes incluyen anuladas y cerradas; "ITBIS por pagar" no descuenta el ITBIS de compras (no coincide con el IT-1 de F-040); el filtro de fecha no tiene tope superior.

## Verificación
- Con los fixtures: calcular a mano los cuatro indicadores (incluida la factura anulada de este mes) y compararlos con la pantalla y la captura de referencia.

## Verificación R2 (2026-12-23)
- [V] "Ventas del mes" e "ITBIS por pagar" en pantalla = sumas de las facturas del mes leídas por la propia página. Igual en pruebas. (En estos datos no había anuladas del mes en el momento de la comprobación: la inclusión de anuladas queda [C].)
- Suite `e2e/r2-ventas-cobros.mjs`: **19/19 con la construcción propia y con la de Lovable** (local, entorno reiniciado) y 6/6 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r2-resultado.txt`.
