# Contrato F-033 — Períodos de nómina (crear, procesar, cerrar, pagar)

Módulo M06 Nómina · Prioridad P2 · Rutas `/nomina/periodos`, `/nomina/periodos/nueva`, `/nomina/periodos/$id` · Fuente: páginas de períodos, RPC `procesar_nomina`, `cerrar_nomina`, `aplicar_pago_prestamos_nomina` y `registrar_pago_nomina`. Fixtures: una nómina pagada y otra en borrador [V].
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Actor y permisos
- Administrador y contador (menú; la RLS de `nominas` es por rol). Las RPC filtran por la empresa de `profiles` y **no comprueban el rol**: el agente pudo **cerrar** una nómina en local (B-014) [V].

## Flujo y estados: borrador → cerrada → pagada
1. **Crear** (`/nueva`): nombre, forma de pago (mensual, quincenal o semanal), inicio y fin del período, fecha de pago → `insert` en `borrador` → "Nómina creada en borrador" [C].
2. **Procesar / Recalcular** (solo `borrador` y `tipo = regular`) → `procesar_nomina` [V]:
   - borra el detalle anterior; toma los empleados **activos** con la **misma forma de pago** (sin mirar la fecha de ingreso ni el período);
   - factor: mensual 1, quincenal 0,5, semanal 12/52;
   - bruto = salario × factor; SFS y AFP con topes, más los aportes patronales (SRL e INFOTEP);
   - ISR = `calcular_isr_mensual`((bruto − SFS − AFP)/factor) × factor (**0 si no hay escalas del año**, F-032);
   - préstamos: Σ mín(cuota, saldo) × factor de los préstamos activos con descuento → `otras_deducciones`;
   - neto = bruto − SFS − AFP − ISR − préstamos; totales en `nominas` → "Nómina procesada".
3. **Cerrar y generar asiento** → `cerrar_nomina`:
   - asiento: débito a gasto de sueldos, aportes TSS e INFOTEP; crédito a sueldos por pagar (neto), TSS, ISR e INFOTEP. **No tiene línea para los préstamos**, así que **queda descuadrado por su importe** [V] (B-013);
   - aplica los pagos de préstamos (`aplicar_pago_prestamos_nomina`: baja el saldo y marca `pagado`);
   - estado `cerrada` → "Nómina cerrada y asiento generado".
4. **Registrar pago** (solo `cerrada`), con la cuenta de pago elegida (`_cuenta_codigo`) → asiento "Pago Nomina" (débito sueldos por pagar, crédito banco o caja) **con la fecha de hoy** → `pagada` [V].

## Efectos secundarios
- `nomina_detalle`, `nominas`, `asientos_contables`/`asiento_lineas`, `prestamos_empleado` (saldo y estado) [V]. Alimenta IR-17 (F-040) e IR-3 (F-038) [C].

## Errores
- "Nómina no encontrada", "Solo se puede procesar una nómina en borrador", "Use generar_regalia_pascual para Regalía", "No hay tasas TSS configuradas", "Solo se puede cerrar una nómina en borrador", "La nómina no tiene empleados procesados", "Solo se puede pagar una nómina cerrada", "Cuenta de pago no encontrada" [C].

## Casos límite
- **Ausencias sin goce no se descuentan** (`ausencias` no se usa en ningún cálculo, F-035) [C].
- **Ingresos parciales:** un empleado que entró a mitad del período cobra el período completo [C].
- **Sin conceptos variables:** la tabla `nomina_conceptos` existe, pero ni la UI ni las RPC la usan (no hay horas extra, bonos ni comisiones) [C].
- Los dependientes no afectan al ISR [C].
- Varias nóminas del mismo período se pueden crear y cerrar (sin control de solapamiento) [C].

## Hallazgos (al backlog)
- B-013 (existente): asiento descuadrado con préstamos.
- B-045: ausencias sin efecto; sin prorrateo por ingreso; `nomina_conceptos` sin uso; nóminas solapadas; el pago se fecha con hoy.

## Verificación
- En local: crear, procesar, cerrar y pagar una nómina con un préstamo; comprobar las cifras, el cuadre (descuadre esperado) y el saldo del préstamo; repetir quincenal y semanal.

## Verificación en lote (2026-12-21)
- [V] W03: ISR 0 sin escalas del año (B-041).
- [V] W04: 10 días de ausencia **sin goce** no cambian el neto (30 931,50 → 30 931,50).
- Evidencia: `.corpus/pruebas/verificacion-contratos-p2.txt` (local, esquema vivo + B-015 + B-018/B-019, fixtures, ROLLBACK).

## Verificación R3 (2026-12-23)
- [V] Ciclo completo por la UI como contador: crear (201, "Nómina creada en borrador", abre el detalle) → procesar (200, "Nómina procesada": los 4 empleados activos mensuales, ISR > 0 con la escala 2026) → cerrar (200, "Nómina cerrada y asiento generado"; el asiento queda **descuadrado exactamente por los préstamos**, 2 000, B-013) → pagar (200, "Pago registrado", `pagada`).
- Suite `e2e/r3-gastos-nomina.mjs`: **18/18 con la construcción propia y con la de Lovable** (local, entorno reiniciado) y 6/6 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r3-resultado.txt`.

## Cambio aprobado C1b (2026-12-26, ADR-017)
- **B-014:** procesar, cerrar y pagar nóminas, regalía y terminaciones solo para **administrador y contador** (el agente ya no puede por ninguna vía).

## Cambio aprobado C3 (2026-12-29)
- **B-060:** el ISR usa la escala del **año del período**; si no existe, la más reciente y la nómina muestra un aviso para cargarla y volver a procesar.

## Cambio aprobado C4b (2026-12-29)
- **B-017:** `/nomina/periodos/<id>` de una nómina inexistente o no visible muestra «Nómina no encontrada» con enlace a los períodos, en lugar de quedarse en «Cargando…».
