# Contrato F-031 — Empleados

Módulo M06 Nómina · Prioridad P2 · Ruta `/nomina/empleados` · Fuente: `nomina.empleados.tsx`, RLS de `empleados`. Fixtures: 4 empleados (3 activos y 1 suspendido) [V].
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Actor y permisos
- Administrador y contador crean y editan (RLS por rol) [C]. El agente por URL ve la lista **vacía**, con el botón "Nuevo empleado" (captura `agente.alfa/nomina__empleados.png`) [V].

## Entradas
| Campo | Validación |
|---|---|
| Nombres, apellidos, cédula | obligatorios ("Nombres, apellidos y cédula son obligatorios"); **la cédula no se valida** [C] |
| Fecha de nacimiento, departamento, cargo | opcionales (vacíos → `null`) [C] |
| Tipo de contrato | indefinido, fijo, obra [C] |
| Forma de pago | mensual, quincenal, semanal. Decide en qué nóminas entra (F-033) [C] |
| Salario base | número, por defecto 0; sin mínimo (no se compara con `salario_minimo_cotizable`) [C] |
| Fecha de ingreso, dependientes, estado, banco, cuenta, contacto, notas | libres [C] |

## Comportamiento esperado
- Lista de empleados (cédula, nombre, cargo, departamento, salario, forma de pago, estado) con búsqueda; "Nuevo empleado" o editar → `insert` / `update` → "Empleado creado" / "Empleado actualizado" [C][V].
- Cambiar el estado a `terminado` **a mano** es posible al editar, sin pasar por las prestaciones (F-037, que está rota) [C].

## Efectos secundarios
- Solo `empleados` [C].

## Casos límite
- Los dependientes se guardan, pero el ISR no los usa (F-033) [C].
- Un empleado suspendido no entra en la nómina regular (solo los `activo`) [C].

## Hallazgos (al backlog)
- B-043: cédula sin validar; salario sin mínimo; "terminado" a mano sin prestaciones.

## Verificación
- Crear y editar en local; comprobar qué empleados entran en cada forma de pago (F-033).

## Verificación en lote (2026-12-21)
- [V] W06: el agente no puede crear empleados → `new row violates row-level security policy for table "empleados"`.
- Evidencia: `.corpus/pruebas/verificacion-contratos-p2.txt` (local, esquema vivo + B-015 + B-018/B-019, fixtures, ROLLBACK).

## Verificación R3 (2026-12-23)
- [V] Alta (201, "Empleado creado") con validación de nombres, apellidos y cédula; el agente ve el botón pero la RLS rechaza el alta con el error crudo; su lista sale vacía.
- Suite `e2e/r3-gastos-nomina.mjs`: **18/18 con la construcción propia y con la de Lovable** (local, entorno reiniciado) y 6/6 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r3-resultado.txt`.
