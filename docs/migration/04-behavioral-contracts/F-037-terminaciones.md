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
