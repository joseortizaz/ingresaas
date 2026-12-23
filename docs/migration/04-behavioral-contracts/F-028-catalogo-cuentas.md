# Contrato F-028 — Catálogo de cuentas

Módulo M05 Compras y contabilidad · Prioridad P2 · Ruta `/cuentas` · Fuente: `cuentas.tsx`, `seed_tenant_defaults` (plan inicial), RLS de `cuentas_contables`.
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Actor y permisos
- Administrador y contador (menú y RLS `cuentas_select` / `cuentas_manage`) [C]. El agente, por URL, **no ve ninguna cuenta** [V]. super_admin: todas las empresas (U-021) [V].

## Plan inicial
- Al crear la empresa, `seed_tenant_defaults` siembra **27 cuentas** generales (de `1` ACTIVOS a `6.1.01` Gastos Generales) [C]. `seed_nomina_defaults` añade las de nómina; los fixtures muestran **35** en total [V].
- Las funciones contables usan **códigos fijos**: `1.1.01.01` Caja, `1.1.01.02` Banco, `1.1.02.01` Clientes, `1.1.03.01` ITBIS adelantado, `2.1.01.01` Proveedores, `2.1.02.01` ITBIS por pagar o retenido, `2.1.02.02` ISR retenido, `4.1.01` Ingresos por ventas, `2.1.03.01` Sueldos por pagar… **Si se cambian, borran o no existen, los asientos fallan** (ver F-014 con `4.1.01.01` y F-022 con `1101`/`1102`) [C].

## Entradas (nueva cuenta)
| Campo | Por defecto | Validación |
|---|---|---|
| Código | — | texto libre (ejemplo "1.1.05.01"); único por empresa (`cuentas_contables_tenant_id_codigo_key`) [C] |
| Nombre | — | obligatorio (`NOT NULL`) [C] |
| Tipo | activo | activo, pasivo, capital, ingreso, costo, gasto [C] |
| Nivel | 4 | 1 a 5 [C] |
| De movimiento | sí | — |
- `parent_id` existe en la tabla, pero **la UI no lo rellena**: la jerarquía solo se deduce del código y del nivel [C].

## Comportamiento esperado
1. Lista ordenada por código, sangrada según el nivel; muestra código, nombre, tipo, nivel y estado [C][V].
2. "Nueva cuenta" → `insert` → "Cuenta creada" [C].
3. Activar / desactivar → `update activo` **sin comprobar el error ni avisar** [C].

## Efectos secundarios
- Solo `cuentas_contables` [C].

## Casos límite
- **Desactivar no impide el uso:** ninguna función contable filtra por `activo`; una cuenta desactivada sigue recibiendo asientos [C].
- Crear la cuenta `4.1.01.01` hace que la segunda causa del fallo de F-014 desaparezca, pero no la primera (FK) [V].
- No se puede editar ni borrar una cuenta desde la UI [C].

## Señales observables en la UI
- Título "Catálogo de Cuentas", "Estructura contable jerárquica de 5 niveles" [C]. Captura `cuentas.png` [V].

## Hallazgos (al backlog)
- B-039: los códigos de cuenta están fijos en las funciones (frágil); desactivar no tiene efecto y falla en silencio; `parent_id` sin usar.

## Verificación
- Contar las cuentas sembradas de una empresa nueva (35); crear, duplicar y desactivar en local; comprobar que una cuenta desactivada sigue recibiendo asientos.

## Verificación en lote (2026-12-21)
- [V] W07: con la cuenta `4.1.01` **desactivada** se emitió una factura y su asiento usó esa cuenta sin problema.
- Evidencia: `.corpus/pruebas/verificacion-contratos-p2.txt` (local, esquema vivo + B-015 + B-018/B-019, fixtures, ROLLBACK).

## Verificación R3 (2026-12-23)
- [V] Catálogo de 35 cuentas; el contador crea una cuenta (201, "Cuenta creada"); el agente ve 0 cuentas.
- Suite `e2e/r3-gastos-nomina.mjs`: **18/18 con la construcción propia y con la de Lovable** (local, entorno reiniciado) y 6/6 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r3-resultado.txt`.
