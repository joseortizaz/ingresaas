# Contrato F-030 — Resumen de nómina

Módulo M06 Nómina · Prioridad P2 · Ruta `/nomina` · Fuente: `nomina.index.tsx`.
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Actor y permisos
- Administrador y contador (menú) [V]. La RLS de `empleados` y `nominas` es por rol: el agente ve la página por URL, pero **vacía** [V]. super_admin: no ve la nómina de otras empresas [V].
- **No depende de la suscripción:** ni la UI ni la RLS comprueban `suscripciones.nomina_estado`; el módulo funciona aunque no esté contratado o activado (F-042, F-044) [C].

## Comportamiento esperado
1. Página de entrada al módulo: indicadores de empleados y últimas nóminas, con enlaces a Empleados, Períodos, Préstamos, Ausencias, Regalía, Terminaciones, Reportes y Configuración; botón "Nueva nómina" [V][C].
2. Cada nómina enlaza con "Ver" a `/nomina/periodos/$id` (F-033) [C].

## Efectos secundarios
- Ninguno (solo lectura) [C].

## Hallazgos (al backlog)
- B-042: el acceso al módulo de nómina no depende de su activación en la suscripción.

## Verificación
- Capturas `nomina.png` por rol [V]; comparar los indicadores con la base.

## Verificación R3 (2026-12-23)
- [V] Indicador de empleados activos (petición HEAD con `count=exact`), últimas nóminas y botón "Nueva nómina" para el contador.
- Suite `e2e/r3-gastos-nomina.mjs`: **18/18 con la construcción propia y con la de Lovable** (local, entorno reiniciado) y 6/6 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r3-resultado.txt`.
