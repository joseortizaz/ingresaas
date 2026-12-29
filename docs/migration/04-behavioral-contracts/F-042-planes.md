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

## Verificación R4 (2026-12-23)
- [V] El administrador ve los 3 planes; una empresa nueva solicita Mipyme → `insert suscripciones` 201, `pendiente`, nómina `no_solicitado`, aviso "…El SuperAdministrador fue notificado…" y **ningún correo enviado** (B-055).
- [V] **Matiz:** para un no administrador los tres botones "Solicitar este plan" están **deshabilitados** y se ve la nota "Solo el administrador de la empresa puede solicitar una suscripción."; el aviso "Solo los administradores pueden solicitar un plan" no llega a mostrarse desde la UI.
- Suite `e2e/r4-planes-api.mjs`: **11/11 con la construcción propia y con la de Lovable** (local, entorno reiniciado) y 5/5 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r4-resultado.txt`.

## Cambio aprobado C4 (2026-12-29)
- **B-055:** la solicitud se hace con la RPC `solicitar_plan`: estado `pendiente` y precios fijados por el servidor (`precio_plan`, iguales a `src/lib/planes.ts`). El aviso dice «Solicitud registrada. Activaremos tu plan cuando confirmemos el pago.» (ya no promete una notificación). Con una solicitud pendiente no se puede crear otra: los botones dicen «Solicitud pendiente» y la base lo impide (índice único parcial).
- **B-078:** el administrador de la empresa ya no inserta directamente en `suscripciones` (antes podía crearla `activa` y con cualquier precio). El super admin activa igual que antes.
