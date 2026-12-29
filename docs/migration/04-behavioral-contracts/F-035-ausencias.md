# Contrato F-035 — Ausencias

Módulo M06 Nómina · Prioridad P2 · Ruta `/nomina/ausencias` · Fuente: `nomina.ausencias.tsx`. Fixtures: 2 ausencias [V].
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

> **Resumen:** la lista **sale vacía en producción** (join con `empleados` sin FK, 400 `PGRST200`, B-016) [V]. Las ausencias son solo informativas: **no afectan a ninguna nómina** [C].

## Actor y permisos
- Administrador y contador [C].

## Entradas
- Empleado (obligatorio, "Empleado requerido"), tipo (vacaciones, licencia médica, permiso, maternidad, sin goce, otro), inicio, fin, días, con goce (sí/no), notas → `insert` → "Ausencia registrada" [C].

## Comportamiento esperado
- Lista de ausencias (rota, ver resumen); alta [C]. Sin edición ni borrado [C].

## Efectos secundarios
- Solo `ausencias`. **Ninguna función de nómina la lee** (0 referencias en el esquema): una ausencia sin goce **no descuenta salario** [C].

## Casos límite
- Los días no se validan contra el rango de fechas [C].

## Hallazgos (al backlog)
- Incluido en B-045 (ausencias sin efecto en la nómina).

## Verificación
- En local: registrar una ausencia sin goce, procesar la nómina y comprobar que el neto no cambia.

## Verificación en lote (2026-12-21)
- [V] W04: confirmado, la ausencia sin goce no afecta a la nómina.
- Evidencia: `.corpus/pruebas/verificacion-contratos-p2.txt` (local, esquema vivo + B-015 + B-018/B-019, fixtures, ROLLBACK).

## Verificación R3 (2026-12-23)
- [V] La lista falla con HTTP 400 (B-016); registrar una ausencia funciona (201, "Ausencia registrada").
- Suite `e2e/r3-gastos-nomina.mjs`: **18/18 con la construcción propia y con la de Lovable** (local, entorno reiniciado) y 6/6 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r3-resultado.txt`.

## Cambio aprobado C2b (2026-12-28)
- **B-016:** con las claves foráneas, la lista **muestra sus registros** (antes, 400 PGRST200 y lista vacía).
