# Contrato F-037 — Terminaciones y prestaciones

Módulo M06 Nómina · Prioridad P2 · Ruta `/nomina/terminaciones` · Fuente: `nomina.terminaciones.tsx`, RPC `calcular_prestaciones` y `registrar_terminacion`.
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

> **Resumen: la funcionalidad está rota en producción.** `calcular_prestaciones` falla siempre (`EXTRACT(EPOCH FROM date − date)`: la resta de fechas da `integer`), así que no se puede calcular ni registrar ninguna terminación. La lista además sale vacía (join sin FK, B-016) [V] (B-012).

## Actor y permisos
- Administrador y contador; las RPC no comprueban el rol [C].

## Flujo según la UI
1. "Nueva terminación": empleado (obligatorio, "Seleccione empleado"), motivo (desahucio, despido justificado, dimisión, mutuo acuerdo, otro), fecha de salida, otros montos, notas [C].
2. "Calcular prestaciones" → `calcular_prestaciones` → **error** ("function pg_catalog.extract(unknown, integer) does not exist") [V].
3. "Registrar terminación" **queda deshabilitado** hasta tener un cálculo, así que nunca se habilita [C].
4. (Diseño previsto, no alcanzable): `registrar_terminacion` insertaría en `terminaciones` (preaviso, cesantía, vacaciones, regalía, total) y pondría al empleado en `terminado` [C].

## Efectos secundarios
- Ninguno, porque falla antes de escribir [V].

## Alternativa que usan hoy los usuarios [U]
- Poner el estado `terminado` a mano en F-031 (sin prestaciones ni registro).

## Hallazgos (al backlog)
- B-012 (existente): el cálculo falla siempre; la lista sale vacía (B-016).

## Verificación
- En local: reproducir el error de `calcular_prestaciones` (hecho el 2026-12-21 al cargar los fixtures) [V].

## Verificación R3 (2026-12-23)
- [V] La lista falla con HTTP 400 (B-016); "Calcular prestaciones" → `calcular_prestaciones` HTTP 404 con el error de `extract` (B-012) y "Registrar terminación" sigue deshabilitado.
- Suite `e2e/r3-gastos-nomina.mjs`: **18/18 con la construcción propia y con la de Lovable** (local, entorno reiniciado) y 6/6 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r3-resultado.txt`.

## Cambio aprobado C2b (2026-12-28)
- **B-016:** con las claves foráneas, la lista **muestra sus registros** (antes, 400 PGRST200 y lista vacía).

## Cambio aprobado C3 (2026-12-29)
- **B-012:** el cálculo funciona. Preaviso (art. 76): 3–6 meses 7 días, 6–12 meses 14, desde 1 año 28; cesantía (art. 80): 3–6 meses 6 días, 6–12 meses 13, 1–5 años 21 por año, desde 5 años 23 por año; con menos de 3 meses, ninguno. Un empleado ya terminado no se registra de nuevo. Decisión del usuario; pendiente de confirmación de su contador.
