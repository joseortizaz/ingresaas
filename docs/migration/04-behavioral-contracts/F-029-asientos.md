# Contrato F-029 — Asientos contables (consulta)

Módulo M05 Compras y contabilidad · Prioridad P2 · Ruta `/asientos` · Fuente: `asientos.tsx`, RLS de `asientos_contables` y `asiento_lineas`. Verificación de fixtures: 21 asientos, 1 descuadrado (nómina, B-013) [V].
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Actor y permisos
- Administrador y contador [V]. El agente por URL **no ve nada** [V]. super_admin: **todas las empresas** (21 asientos en los fixtures) [V] (U-021).
- Solo lectura: no hay asientos manuales ni edición [C].

## Comportamiento esperado
1. Consulta los **últimos 50 asientos** (por `created_at`, de más reciente a más antiguo) con sus líneas y cuentas (código y nombre) [C].
2. Por asiento: concepto, fecha y origen (`factura`, `cobro`, `gasto`, `pago_gasto`, `nomina`, `pago_nomina`, `anulacion_factura`…); las reversiones de anulación se destacan [C].
3. Tabla de líneas con cuenta, débito, crédito y descripción [C].

## Orígenes de los asientos (quién los crea)
| Origen | Creado por | Notas |
|---|---|---|
| factura | `crear_factura` (F-013) | `actualizar_factura` falla siempre (F-014) |
| anulacion_factura | `anular_factura` (F-016) | reversión con la fecha de hoy |
| cobro | `registrar_cobro` (F-021) | `editar_cobro` lo borra y no lo recrea; `anular_cobro` lo borra (F-022) |
| gasto / pago_gasto | `registrar_gasto` / `registrar_pago_gasto` (F-027) | |
| nomina / pago_nomina | `cerrar_nomina` / `registrar_pago_nomina` (F-033) | descuadre por préstamos (B-013) |

## Casos límite
- **Solo 50 asientos, sin paginación, filtros ni búsqueda:** los anteriores no se pueden consultar en la app [C].
- No hay validación de cuadre: un asiento descuadrado (B-013) se muestra sin aviso [V].
- Los asientos de cobros editados o anulados desaparecen (borrados), así que la contabilidad no deja rastro (B-021, B-033) [V].

## Señales observables en la UI
- Captura `asientos.png` por rol [V].

## Hallazgos (al backlog)
- B-040: límite fijo de 50 asientos sin paginación ni filtros; sin control de cuadre visible; no hay libro mayor ni balance (si se esperan, son NEW FEATURE).

## Verificación
- Con los fixtures: comparar los últimos 50 asientos y sus líneas con la base; comprobar el destaque de las anulaciones y la visibilidad por rol.

## Verificación R3 (2026-12-23)
- [V] Últimos asientos (≤ 50, solo lectura) con orígenes factura, cobro y gasto; el agente ve 0.
- Suite `e2e/r3-gastos-nomina.mjs`: **18/18 con la construcción propia y con la de Lovable** (local, entorno reiniciado) y 6/6 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r3-resultado.txt`.
