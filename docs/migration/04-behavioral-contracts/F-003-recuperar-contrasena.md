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
