# Contrato F-038 — Reportes de nómina (IR-3, TSS SUIR+, DGT-3, CSV)

Módulo M06 Nómina · Prioridad P2 · Ruta `/nomina/reportes` · Fuente: `nomina.reportes.tsx`, RPC `generar_ir3`.
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Actor y permisos
- Administrador y contador; `generar_ir3` usa `current_tenant_id()` (respeta la 2FA) y no comprueba el rol [C].

## Entradas
- Año y mes [C].

## Comportamiento esperado
1. **"Generar IR-3"** → `generar_ir3(año, mes)`: JSON del período con las retenciones de ISR de las nóminas **regulares** cerradas o pagadas de la empresa [C].
2. Exportaciones: "TSS SUIR+ (.txt)", "DGT-3 Personal Fijo" y "Descargar CSV", generadas en el navegador [C].

## Casos límite
- Regalía y bonificación quedan fuera del IR-3 (solo `tipo = regular`) [C].
- Si el ISR se calculó en 0 por falta de escalas (B-041), el IR-3 sale en 0 sin aviso [C].
- Conformidad de los formatos TSS SUIR+ y DGT-3 con la especificación vigente: no verificada (U-027 ampliada) [U].

## Hallazgos (al backlog)
- Incluido en U-027 (formatos oficiales).

## Verificación
- En local: generar el IR-3 del mes de la nómina pagada de los fixtures y comparar con `nomina_detalle`; guardar los TXT y CSV de referencia en el corpus.

## Verificación R3 (2026-12-23)
- [V] "Generar IR-3" → `generar_ir3` 200; "TSS SUIR+ (.txt)" descarga `TSS_AUTODETERMINACION_<AAAAMM>.txt`.
- Suite `e2e/r3-gastos-nomina.mjs`: **18/18 con la construcción propia y con la de Lovable** (local, entorno reiniciado) y 6/6 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r3-resultado.txt`.
