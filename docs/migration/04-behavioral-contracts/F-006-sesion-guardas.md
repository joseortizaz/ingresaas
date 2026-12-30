# Contrato F-006 — Sesión y guardas del área privada

Módulo M01 Acceso · Prioridad P3 · Layout `_authenticated` → `AppShell`, `use-auth.ts`.
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Comportamiento esperado
- `useAuth` lee la sesión, el perfil (`tenant_id`, nombre, `debe_cambiar_password`), **todos los roles del usuario** (sin filtrar por empresa) y el nivel aal [C].
- `AppShell` (solo en el cliente): sin sesión → `/login` (o `/` si cerró sesión); 2FA pendiente → `/login`; contraseña obligatoria → `/cambiar-password` [V].
- Menú por roles (solo oculta enlaces, B-011); el super admin solo ve su panel [V].
- Cerrar sesión → `signOut` → `/` [C].

## Casos límite
- Los roles de **otras empresas** cuentan para el menú y para `hasRole` en la UI (por ejemplo, tras F-008 si queda un rol huérfano) [C].
- `navigate()` durante el render (aviso de React, B-017) [V].

## Verificación
- Capturas anónimas de rutas protegidas (redirección a `/login`) [V].

## Verificación en lote (2026-12-21)
- [V] X01: un usuario **no puede** cambiar su `tenant_id` para entrar en otra empresa → `new row violates row-level security policy for table "profiles"` (la política funciona).
- Evidencia: `.corpus/pruebas/verificacion-contratos-p3.txt` (local, esquema vivo + B-015 + B-018/B-019, fixtures, ROLLBACK).

## Verificación R1 (2026-12-23)
- [V] Rutas privadas sin sesión → `/login`; menú por rol **exactamente** según `AppShell` (23 enlaces administrador, 15 contador, 11 agente, 3 super admin); cerrar sesión → `/`. Igual en pruebas.
- Misma suite (`e2e/r1-acceso-empresa.mjs`) **23/23 con la construcción propia y con la de Lovable** (local) y 15/15 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r1-resultado.txt`.

## Cambio aprobado C4b (2026-12-29)
- **B-017:** las redirecciones sin sesión, con la verificación en dos pasos pendiente o con contraseña obligatoria usan `<Navigate>` (después del render); desaparece el aviso de React.
