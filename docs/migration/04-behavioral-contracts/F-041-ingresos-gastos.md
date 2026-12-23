# Contrato F-041 — Ingresos y gastos (reporte interno)

Módulo M07 Reportes · Prioridad P2 · Ruta `/reportes-internos` · Fuente: `reportes-internos.tsx`.
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Actor y permisos
- **Solo administrador:** menú y chequeo en la página (`hasRole("administrador")`; si no, un aviso) [V].

## Entradas
- Período predefinido: mensual, trimestral, semestral o anual (con año e índice), o personalizado (desde y hasta; por defecto, del 1 del mes a hoy) [C].

## Comportamiento esperado
1. Ingresos: facturas del período **no anuladas** (las cerradas sí cuentan), con cliente y condición [C].
2. Gastos del período (por categoría 606, con nombres legibles) [C].
3. Rentabilidad: ingresos − gastos, productos más rentables (desde `factura_lineas`) y desglose de gastos [C].
4. Exportaciones "Resumen Excel" y "Exportar Excel" (`xlsx`, solo escritura) [C].

## Casos límite
- Las facturas cerradas cuentan como ingreso aunque su saldo sea incobrable [C].
- Las facturas de contado cuentan por su total; no depende de cobros [C].
- El criterio difiere del dashboard (F-039, que sí incluye anuladas) [C].

## Señales observables en la UI
- Captura `admin.alfa/reportes-internos.png`; contador y agente ven el aviso de solo administrador [V].

## Verificación
- Con los fixtures: comparar ingresos, gastos y rentabilidad del mes con SQL; exportar y guardar el Excel de referencia.

## Verificación R3 (2026-12-23)
- [V] El contador ve el aviso "Esta sección está disponible únicamente para administradores de la empresa."; el administrador carga las facturas (200) y las cuatro pestañas.
- Suite `e2e/r3-gastos-nomina.mjs`: **18/18 con la construcción propia y con la de Lovable** (local, entorno reiniciado) y 6/6 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r3-resultado.txt`.
