# Contrato F-003 — Recuperar contraseña

Módulo M01 Acceso · Prioridad P3 · Rutas `/login` (formulario "olvidé"), `/reset-password` · Fuente: `login.tsx`, `reset-password.tsx`, plantilla `recovery`.
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Comportamiento esperado
1. Correo → `resetPasswordForEmail` (enlace a `/reset-password`); el correo sale por la ruta de autenticación de Lovable (F-050) [C].
2. `/reset-password` espera el evento `PASSWORD_RECOVERY` (o `type=recovery` en el hash); nueva contraseña de al menos 8 caracteres y repetida ('La contraseña debe tener al menos 8 caracteres', 'Las contraseñas no coinciden') → `updateUser` → 'Contraseña actualizada' → `/login` [C].

## Casos límite
- Sin el evento de recuperación, la página no habilita el formulario [C].
- Depende del correo de Lovable: sin ese servicio, no hay recuperación (F-050, salida de Lovable) [C].

## Verificación
- En local con Mailpit del stack de Supabase (no se usó en las capturas) [U].

## Verificación R1 (2026-12-23)
- [V] Formulario "¿Olvidaste tu contraseña?" → correo (Mailpit en local) → `/reset-password` → validaciones (<8, no coinciden) → "Contraseña actualizada" → `/login` → entra con la nueva.
- [V] En pruebas (S4) con correo real; requiere la Site URL y las URL permitidas de Supabase Auth (si no, el enlace lleva a `localhost:3000`).
- Misma suite (`e2e/r1-acceso-empresa.mjs`) **23/23 con la construcción propia y con la de Lovable** (local) y 15/15 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r1-resultado.txt`.

## Cambio aprobado B-070 (slice M1, 2026-12-25)
- Los correos de autenticación (alta, invitación, enlace de acceso, recuperación, cambio de correo y reautenticación) pasan a **español**, con el nombre **IngreSaaS** en el texto, el asunto y el remitente. El original estaba en inglés y usaba el nombre antiguo «balanceactivo». Enlaces, caducidades y flujo, sin cambios.
