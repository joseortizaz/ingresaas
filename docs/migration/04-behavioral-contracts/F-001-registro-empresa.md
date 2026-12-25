# Contrato F-001 — Registro de empresa (autorregistro)

Módulo M01 Acceso · Prioridad P3 · Ruta `/signup` · Fuente: `signup.tsx`, disparador `on_auth_user_created` → `handle_new_user` → `seed_tenant_defaults`.
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Actor
- Anónimo. Cualquiera puede crear una empresa y quedar como su **administrador** [V]. Esto es la base de varios ataques (B-015, B-018, B-025, B-049).

## Entradas
- Razón social, nombre, correo y contraseña (la política de Supabase Auth decide la longitud mínima). Captcha Turnstile solo si existe `VITE_TURNSTILE_SITE_KEY` [C].

## Comportamiento esperado
1. `supabase.auth.signUp` con `emailRedirectTo = origin` y metadatos `{razon_social, nombre}` [C].
2. El disparador crea la **empresa** (`origen = 'autoregistro'`; "Mi Empresa" si no se indica razón social), el perfil, el rol **administrador**, el registro en `logs_auditoria` 'registro_empresa' y los valores por defecto: 35 cuentas, secuencias NCF B01/B02/B04/B15, tasas TSS y escalas ISR del año [V].
3. Con confirmación automática y sesión: "Empresa creada. Bienvenido." → panel. Si no, aviso de confirmar el correo [C].
4. **No crea suscripción:** la empresa funciona sin plan (F-042, F-043) [C].

## Casos límite
- La empresa se crea **antes** de confirmar el correo (B-008) [C].
- El correo de confirmación sale por la ruta de correo de Lovable (F-050) [C].

## Verificación
- Alta como `supabase_auth_admin` en local: empresa, rol, 35 cuentas y 4 secuencias NCF creadas [V] (ADR-005).

## Verificación R1 (2026-12-23)
- [V] Alta desde la UI: aviso "Empresa creada. Bienvenido.", panel; empresa con `origen = autoregistro`, rol administrador, `registro_empresa` en auditoría, 35 cuentas, NCF B01/B02/B04/B15, TSS y escalas ISR **2026 (4 tramos) y 2027 (5 tramos)** (desde B-041), sin suscripción.
- [V] Aclaración: en la UI la **razón social es obligatoria** (`required`); "Mi Empresa" sale cuando la cuenta se crea sin esos metadatos (API o "Agregar miembro" de F-008, B-050).
- [V] En pruebas (S4): correo de confirmación por el hook nativo + Resend y cuenta confirmada.
- Misma suite (`e2e/r1-acceso-empresa.mjs`) **23/23 con la construcción propia y con la de Lovable** (local) y 15/15 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r1-resultado.txt`.

## Cambio aprobado B-070 (slice M1, 2026-12-25)
- Los correos de autenticación (alta, invitación, enlace de acceso, recuperación, cambio de correo y reautenticación) pasan a **español**, con el nombre **IngreSaaS** en el texto, el asunto y el remitente. El original estaba en inglés y usaba el nombre antiguo «balanceactivo». Enlaces, caducidades y flujo, sin cambios.
