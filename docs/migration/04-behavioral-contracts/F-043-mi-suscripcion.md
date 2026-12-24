# Contrato F-043 — Mi suscripción y aviso de límite

Módulo M08 · Prioridad P3 · Ruta `/suscripcion`, componente `SubscriptionBanner` (en el dashboard) · Fuente: `suscripcion.tsx`, `SubscriptionBanner.tsx`.
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Comportamiento esperado
- Muestra la suscripción actual (plan, estado, fechas, nómina) y enlaza a F-042 ('Ver planes disponibles', 'Cambiar de plan') [C].
- Banner: suscripción no activa → 'Tu suscripción está <estado>. Renueva…'; activa con límite → aviso al 80 % y al alcanzarlo [C].

## Casos límite
- **Nada se bloquea:** ni la suscripción vencida, suspendida o inexistente ni el límite alcanzado impiden facturar u operar (B-023, B-042) [C].

## Verificación
- Captura `admin.beta/dashboard.png` (suscripción pendiente) [V].

## Verificación R4 (2026-12-23)
- [V] `/suscripcion` carga la suscripción de la empresa (activa en Alfa) y muestra "Cambiar de plan".
- Suite `e2e/r4-planes-api.mjs`: **11/11 con la construcción propia y con la de Lovable** (local, entorno reiniciado) y 5/5 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r4-resultado.txt`.
