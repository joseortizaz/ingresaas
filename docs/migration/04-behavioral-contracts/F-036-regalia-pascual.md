# Contrato F-036 — Regalía pascual

Módulo M06 Nómina · Prioridad P2 · Ruta `/nomina/regalia` · Fuente: `nomina.regalia.tsx`, RPC `generar_regalia_pascual`.
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Actor y permisos
- Administrador y contador; la RPC no comprueba el rol [C].

## Entradas
- Año [C].

## Comportamiento esperado
1. "Generar regalía" → `generar_regalia_pascual(año)` [C]:
   - crea una nómina `tipo = regalia_pascual`, "Regalía Pascual <año>", del 1-ene al 31-dic, pago el 20-dic, en `borrador`;
   - para cada empleado **activo** (de cualquier forma de pago): meses = mes de mín(31-dic, hoy) − (mes de ingreso − 1 si entró ese año); monto = salario × meses / 12; sin deducciones.
   - "Regalía Pascual generada".
2. Lista de regalías generadas con "Ver" (detalle en F-033). Se cierra y paga como una nómina [C].

## Casos límite
- **Por meses enteros:** un ingreso el 30 de un mes cuenta el mes completo; se calcula con la fecha de **hoy** si se genera antes de diciembre [C].
- Se puede generar varias veces para el mismo año (varias nóminas de regalía) [C].
- Usa el salario actual, no el promedio [C].
- Empleados terminados o suspendidos en el año no la reciben (solo activos) [C].

## Hallazgos (al backlog)
- B-047: generación repetible para el mismo año; cálculo por meses enteros y con el salario actual (conformidad legal a revisar con el usuario).

## Verificación
- En local, con los fixtures: generar 2026 y comparar los montos (Elena 120 000, Víctor 35 000, …); generar dos veces.

## Verificación en lote (2026-12-21)
- [V] W05: se generaron **2 nóminas de regalía** para el mismo año; monto de Elena (120 000 de salario) = 120 000 (12 meses).
- Evidencia: `.corpus/pruebas/verificacion-contratos-p2.txt` (local, esquema vivo + B-015 + B-018/B-019, fixtures, ROLLBACK).

## Verificación R3 (2026-12-23)
- [V] "Generar regalía" → 200, "Regalía Pascual generada" y **abre la nómina de regalía nueva** (borrador); se puede generar **dos veces el mismo año**.
- Suite `e2e/r3-gastos-nomina.mjs`: **18/18 con la construcción propia y con la de Lovable** (local, entorno reiniciado) y 6/6 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r3-resultado.txt`.
