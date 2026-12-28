# Contrato F-005 — Verificación en dos pasos (TOTP)

Módulo M01 Acceso · Prioridad P3 · Ruta `/mfa` (y pestaña Seguridad de F-007/F-044) · Fuente: `TwoFactorCard.tsx`, `current_tenant_id()`, migración `20261012120000_exigir_mfa_en_datos.sql`.
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Comportamiento esperado
1. Activar: `mfa.enroll(totp, 'IngreSaaS')` (antes borra los factores sin verificar) → QR o secreto → código → `challengeAndVerify` → 'Verificación en dos pasos activada' [C].
2. Desactivar: `mfa.unenroll` [C].
3. **En la base de datos:** con un factor verificado, `current_tenant_id()` devuelve NULL si la sesión no es aal2, así que las políticas por empresa no devuelven datos [C].
4. Un administrador puede quitar la 2FA de un miembro (F-008, `resetMemberMfa`) [C].

## Casos límite
- **El super admin no está protegido por la 2FA en la base:** `is_super_admin()` no mira aal, y sus políticas `super_admin_*` funcionan con aal1 (B-049, backlog) [C].
- Las RPC que toman la empresa de `profiles` (y no de `current_tenant_id()`) **no exigen aal2** (por ejemplo `crear_factura`, `registrar_cobro`) [C] (B-052).

## Verificación
- Pendiente: los fixtures no incluyen un usuario con 2FA (la estructura de `auth.mfa_factors` depende de la versión de GoTrue) [U].

## Verificación en lote (2026-12-21)
- [V] X03: con un factor verificado y sesión **aal1**: el administrador **no ve facturas** (0), pero **`crear_factura` funciona** (B-052); el **super admin ve las facturas de todas las empresas** (12).
- Evidencia: `.corpus/pruebas/verificacion-contratos-p3.txt` (local, esquema vivo + B-015 + B-018/B-019, fixtures, ROLLBACK).

## Verificación R1 (2026-12-23)
- [V] Activar con TOTP (secreto manual + código) → "Verificación en dos pasos activada" (1 factor verificado); nuevo inicio de sesión pide el código; código incorrecto → "Código incorrecto. Inténtalo de nuevo."; correcto → panel; desactivar → "…desactivada". La verificación ocurre al completar los 6 dígitos.
- [V] Requiere TOTP activado en Supabase Auth (en `infra/supabase/config.toml` estaba desactivado; activado en R1 como en producción).
- Misma suite (`e2e/r1-acceso-empresa.mjs`) **23/23 con la construcción propia y con la de Lovable** (local) y 15/15 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r1-resultado.txt`.

## Cambio aprobado C1b (2026-12-26, ADR-017)
- **B-052:** con 2FA activa, una sesión que no ha pasado el segundo factor (aal1) **ya no escribe** por las funciones de la base ("Sin permiso") y el super admin en aal1 ya no lee los datos de las empresas. Con aal2, todo igual que antes.

## Cambio aprobado B-073 (slice M4, 2026-12-28)
- La entrada del menú «Verificación en dos pasos» pasa a ser **«Seguridad»** (misma ruta `/mfa`, todos los roles, también el super admin) y contiene el **cambio de contraseña** y la 2FA. El cambio pide la contraseña actual: la comprueba el servidor sin tocar la sesión del navegador y con un límite de 5 intentos cada 15 minutos; después la cambia el navegador con su sesión, que se mantiene (también en aal2). Perfil de Empresa → Seguridad usa el mismo componente.
