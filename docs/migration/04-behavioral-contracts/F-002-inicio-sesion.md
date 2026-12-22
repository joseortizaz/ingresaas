# Contrato F-002 — Inicio de sesión (con captcha y 2FA)

Módulo M01 Acceso · Prioridad P3 · Rutas `/login`, `/mfa-challenge` (redirige a `/login`) · Fuente: `login.tsx`.
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Comportamiento esperado
1. Correo y contraseña (`#email`, `#password`) → `signInWithPassword` (con `captchaToken` si Turnstile está configurado: el botón se bloquea hasta resolverlo) [C][V].
2. Si `getAuthenticatorAssuranceLevel` indica que hace falta aal2 → pantalla de código de 6 dígitos (`InputOTP`) → `mfa.challengeAndVerify` → `/dashboard` [C].
3. Sin 2FA → `/dashboard` [V] (los 6 usuarios sintéticos). El super admin se redirige a `/superadmin` (F-039) [V].
4. "Olvidé mi contraseña" → F-003 [C].

## Errores
- Mensaje crudo de Supabase Auth en un toast (por ejemplo, "Invalid login credentials") [C].

## Casos límite
- Sin límite de intentos propio de la app (depende de Supabase Auth) [C].

## Verificación
- Capturas `anonimo/login.png` e inicio de sesión de los 6 usuarios en la captura de rutas [V].
