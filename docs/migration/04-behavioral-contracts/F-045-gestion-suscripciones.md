# Contrato F-045 — Gestión de suscripciones (super admin)

Módulo M08 · Prioridad P3 · Ruta `/superadmin/suscripciones` · Fuente: `superadmin_.suscripciones.tsx`.
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Comportamiento esperado
- Lista de solicitudes con la empresa; cambiar el estado (pendiente, activa, vencida, suspendida, cancelada), fechas y notas mediante `update suscripciones` (política de super admin) [C].
- El contador del menú muestra las solicitudes pendientes [C].

## Casos límite
- Sin vencimiento automático: `vencida` es manual [C].

## Verificación
- Captura `super.admin/superadmin__suscripciones.png` [V].

## Verificación R4 (2026-12-23)
- [V] `/superadmin/suscripciones` carga las suscripciones de todas las empresas.
- Suite `e2e/r4-planes-api.mjs`: **11/11 con la construcción propia y con la de Lovable** (local, entorno reiniciado) y 5/5 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r4-resultado.txt`.
