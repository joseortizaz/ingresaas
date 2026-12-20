# 11 — Registro de incertidumbres

| ID | Capa | Área | Pregunta | Evidencia probada | Mejor hipótesis actual | Confianza | Impacto si es errónea | Estado |
|----|------|------|----------|-------------------|------------------------|-----------|-----------------------|--------|
| U-001 | 1 | BD | ¿El esquema vivo de Lovable Cloud coincide con `supabase/migrations` + `drizzle/migrations`? | README advierte de migraciones redefinidas; coexisten dos sistemas de migración | Puede haber diferencias (cambios desde el panel, drizzle) | baja | Réplica de BD incorrecta | open (bloquea el cierre de la Capa 1) |
| U-002 | 0 | Hosting | ¿El Worker de Cloudflare lo despliega Lovable o una cuenta Cloudflare del usuario? | `wrangler.jsonc` (nombre genérico `tanstack-start-app`), build vía `@lovable.dev/vite-tanstack-config` | Lo despliega Lovable | media | Plan de corte y DNS | open |
| U-003 | 0 | URL | ¿Cuál es la URL de producción: `ingresaas.net` o `balanceactivo.lovable.app`? ¿Ambas sirven la app? | Código y `API.md` | `ingresaas.net` es la principal y la de lovable.app es la alternativa | media | Capturas y corte sobre el entorno equivocado | open |
| U-004 | 1 | Auth | ¿Lovable Cloud permite exportar usuarios con hash de contraseña y factores MFA? ¿Hay proveedores sociales activos en el panel? | Sin OAuth en el código | Solo email/contraseña + TOTP | baja | Usuarios sin acceso tras el corte | open |
| U-005 | 1 | Cron | Lista viva de trabajos `pg_cron` (nombres y horarios) | Migraciones: `marcar-cuotas-vencidas`, `process-email-queue`; API.md: `despachar-webhooks` | Hay al menos 3 | media | Tareas perdidas tras el corte | open |
| U-006 | 1 | Secretos | Nombres de los secretos del vault de Postgres | `vault.create_secret` en 3 migraciones, nombre no extraíble con grep | Relacionados con la cola de correo | baja | Cola de correo/webhooks rota | open |
| U-007 | 1 | Storage | Cómo exportar los buckets desde Lovable Cloud (sobre todo `certificados-digitales`) | — | Por API con service_role, ejecutado por el usuario | baja | Pérdida de certificados de los tenants | open |
| U-008 | 1 | Correo | Configuración DNS de `notify.ingresaas.net` y quién controla la zona de `ingresaas.net` | Comentario en `send.ts`: subdominio delegado a nameservers de Lovable | El usuario controla la zona raíz | media | Correo caído en el corte | open |
| U-009 | 0 | Proceso | ¿Se congela la edición en Lovable durante la migración? | El bot hizo commits hasta 2026-11-20 | — | — | Corpus desfasado | open (preguntar) |
| U-010 | 1 | Academia | ¿Hay endpoints de webhook hacia Academia ya registrados en los datos de producción? | El usuario dice que la conexión está pendiente | No | media | Envío no intencionado de datos a Academia | open (comprobar solo con un conteo del usuario) |
| U-011 | 1 | Roles | Roles existentes (superadmin, admin de empresa, miembro…) y cuentas de prueba sintéticas para las capturas | Rutas `superadmin*`, `user_roles` | ≥3 roles | media | Capturas incompletas | open |
| U-012 | 0 | Respaldo | Fecha del B0 y si se ha probado la restauración | El usuario dice que existe, fuera del repo | — | — | Sin rollback real | open (preguntar fecha, no contenido) |
