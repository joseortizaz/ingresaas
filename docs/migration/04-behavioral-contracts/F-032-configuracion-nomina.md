# Contrato F-032 — Configuración de nómina (TSS, ISR, departamentos, cargos)

Módulo M06 Nómina · Prioridad P2 · Ruta `/nomina/configuracion` · Fuente: `nomina.configuracion.tsx`, `seed_nomina_defaults`, `calcular_isr_mensual`, RLS de `tss_tasas` e `isr_escalas`.
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Actor y permisos
- Administrador y contador en el menú. `isr_escalas`: **solo el administrador** puede gestionarlas por RLS (`isr_manage`) [C].

## Valores iniciales (al crear la empresa, `seed_nomina_defaults`)
- **TSS** (`tss_tasas`, valores por defecto de la tabla): SFS 3,04 % empleado y 7,09 % empleador; AFP 2,87 % y 7,10 %; SRL 1,10 %; INFOTEP 1,00 %; salario mínimo cotizable 15 000; tope SFS 234 680; tope AFP 422 424 [C].
- **ISR** (`isr_escalas`), **solo para el año en que se crea la empresa**: tramos 0–416 220 (0 %), –624 329 (15 %), –867 123 (20 % + 31 216), más (25 % + 79 776) [C].
- 8 cuentas de nómina (`6.1.02.xx` gastos, `2.1.03.xx` por pagar) [C].

## Comportamiento esperado
1. **Tasas TSS:** formulario con los porcentajes y topes → `update tss_tasas` → "Tasas actualizadas" [C].
2. **Escalas ISR:** tabla **de solo lectura** (año, tramo, desde, hasta, tasa, cuota fija), ordenada por año [C].
3. **Departamentos y cargos:** alta (sin validación de duplicados) y borrado [C].

## Comportamiento crítico de las escalas ISR [C]
- `calcular_isr_mensual` busca el tramo del **año en curso** (`CURRENT_DATE`). **Si no hay escalas de ese año, devuelve 0.**
- Las escalas solo se siembran para el año de creación de la empresa, y **la UI no permite añadir otras**.
- **Consecuencia:** desde el **1 de enero de 2027**, toda nómina procesada **retendrá ISR 0** sin aviso, salvo que alguien inserte las escalas de 2027 en producción (SQL, rol administrador). Ver B-041.

## Efectos secundarios
- `tss_tasas`, `departamentos`, `cargos` [C].

## Casos límite
- Borrar un departamento o cargo en uso: las FK no existen en vivo (`departamentos` y `cargos` sin FK, B-016), así que los empleados quedan con referencias colgadas [C].

## Hallazgos (al backlog)
- **B-041 (urgente, con fecha):** ISR 0 desde el 1-ene-2027 por falta de escalas del año nuevo y de UI para cargarlas.
- B-044: duplicados en departamentos y cargos; borrado con referencias colgadas.

## Verificación
- En local: simular un año sin escalas y procesar una nómina (ISR esperado 0); actualizar tasas y reprocesar.

## Verificación en lote (2026-12-21)
- [V] W03 (**B-041 confirmado**): el ISR mensual de un salario de 120 000 pasa de **16 809,94 a 0,00** cuando no hay escalas del año en curso (simulado moviendo las escalas al año anterior).
- Evidencia: `.corpus/pruebas/verificacion-contratos-p2.txt` (local, esquema vivo + B-015 + B-018/B-019, fixtures, ROLLBACK).

## Verificación R3 (2026-12-23)
- [V] Escalas ISR **2026 (4 tramos) y 2027 (5 tramos)** en la tabla de solo lectura (la de 2027 desde la corrección de B-041, aplicada en producción). "Guardar tasas" → 204, "Tasas actualizadas".
- Suite `e2e/r3-gastos-nomina.mjs`: **18/18 con la construcción propia y con la de Lovable** (local, entorno reiniciado) y 6/6 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r3-resultado.txt`.
