# Contrato F-042 — Planes y solicitud de suscripción

Módulo M08 Plataforma · Prioridad P3 · Ruta `/planes` · Fuente: `planes.tsx`, `src/lib/planes`.
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Actor
- Solo administrador ('Solo los administradores pueden solicitar un plan') [C].

## Comportamiento esperado
1. Catálogo de planes (`PLANES` en el código: emprendedor, mipyme, corporativo; precio, límite de facturación, precio del módulo de nómina) [C].
2. Elegir plan (+ nómina opcional) → `insert suscripciones` (`pendiente`, precios, límite, `nomina_estado` pendiente o no solicitado) → 'Solicitud enviada. **El SuperAdministrador fue notificado** y activará tu plan tras confirmar el pago.' [C].
3. Aviso si ya hay una solicitud pendiente [C].

## Casos límite
- **No se notifica a nadie:** no se envía correo. El super admin solo ve un contador en su menú (consulta cada 30 s). `get_super_admin_emails` existe pero no se usa [C] (B-055).
- Sin pago integrado (transferencia; referencia manual) [C].
- Se pueden crear varias solicitudes [C].

## Verificación
- Fixtures: solicitud de Alfa activada por el super admin y Beta pendiente [V].
