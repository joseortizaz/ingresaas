# 20 — Salida de Lovable

Objetivo: la app se compila, se despliega y funciona sin ningún servicio, paquete, credencial ni hosting de Lovable.
Checklist base: `references/checklists/lovable-exit-checklist.md` (skill 0.4.0).
Inventario **iniciado** en Capa 1 (2026-12-20, commit `9cfa3c4`). Sustituciones = propuestas para la Capa 3, no decididas.

## Inventario

| Ítem | ¿Presente? | Evidencia | Sustitución propuesta | Estado |
|---|---|---|---|---|
| Backend | **Sí: Lovable Cloud** | Confirmado por el usuario; `supabase/config.toml` (project_id), mensajes "Connect Supabase in Lovable Cloud" en `src/integrations/supabase/*` | Proyecto Supabase en la cuenta del usuario | pendiente |
| Base de datos | Sí | 58 migraciones Supabase + 3 drizzle; extensiones `pg_cron`, `pg_net`, `pgmq`, `supabase_vault` | Recrear el esquema en el Supabase propio y migrar los datos (lo ejecuta el usuario) | pendiente: esquema vivo (U-001) |
| Usuarios de auth (+ MFA TOTP) | Sí | Supabase Auth, factores MFA | Export/import de usuarios, o plan de restablecimiento | incierto (U-004) |
| Archivos de storage | Sí | buckets `certificados-digitales` (privado, crítico), `tenant-assets` | Copia del bucket a cargo del usuario + conteos | pendiente (U-007) |
| Funciones de servidor/edge | Edge: no (`supabase/functions` no existe). Servidor: rutas TanStack en Workers | `src/server.ts`, `src/routes/api/*` | Despliegue propio en Cloudflare | pendiente (U-002) |
| Tareas programadas | Sí | `wrangler.jsonc` cron; pg_cron `marcar-cuotas-vencidas`, `process-email-queue`, (`despachar-webhooks` según API.md) | Recrear en el destino; verificar la lista viva | pendiente (U-005) |
| Nombres de secretos configurados en Lovable | Sí | `SUPABASE_SERVICE_ROLE_KEY`, `WEBHOOK_DISPATCH_SECRET`, `CERT_ENCRYPTION_KEY`, `LOVABLE_API_KEY`, `LOVABLE_SEND_URL`, `ERROR_WEBHOOK_URL`, `LOVABLE_DB_MIGRATION_URL`, + vault (U-006) | Recreados por el usuario en los nuevos servicios. **`CERT_ENCRYPTION_KEY` debe conservar su valor**, o no se podrán descifrar las passphrases existentes | pendiente |
| Proveedores de inicio de sesión de Lovable | No encontrado en código (sin `signInWithOAuth`) | grep en `src/` | — | verificar en el panel (U-004) |
| IA vía gateway de Lovable | **No** | sin `ai.gateway.lovable.dev` en `src/` | — | n/a |
| Paquetes | Sí | `@lovable.dev/email-js`, `@lovable.dev/webhooks-js` (deps); `@lovable.dev/vite-tanstack-config` (devDep, incluye `componentTagger`, inyección de env, plugin de Cloudflare); `bunfig.toml` lo excluye de `minimumReleaseAge` | Configuración de Vite explícita propia; librerías de correo/webhooks alternativas | pendiente |
| Referencias a "lovable" en código | Sí | `src/integrations/supabase/previewAuthStorage.ts` (broker de sesión para preview), `src/start.ts` (ruta `/lovable/`), 6 rutas `src/routes/lovable/email/*`, `src/routes/seguridad.tsx` (texto público "se publica a través de la plataforma de Lovable"), `vitest.config.ts`, `vite.config.ts` | Eliminar o sustituir, manteniendo el comportamiento | pendiente |
| Claves de Lovable Cloud escritas en el código | Sí | `vite.config.ts`: URL, anon key y project id como respaldo (públicos, apuntan al proyecto de Lovable Cloud) | Inyectar desde el entorno del despliegue propio | pendiente |
| HTML, metadatos, imágenes, SQL, `.lovable/` | Parcial | `.lovable/` (project.json, plan.md, north-star/) | Conservar como documentación histórica o quitar con aprobación | pendiente: revisar `index`/meta e imágenes en Capa 2 |
| Correo y webhooks de correo vía Lovable | Sí | `notify.ingresaas.net` delegado a nameservers de Lovable; verificación HMAC con `LOVABLE_API_KEY` | Proveedor propio (p. ej. Resend/SES) + DNS propio | pendiente (U-008) |
| Pagos | No encontrado | sin Stripe en dependencias | — | n/a (verificar suscripciones en Capa 2) |
| Hosting, dominio, DNS | Sí | `ingresaas.net`, `balanceactivo.lovable.app`, URL de preview en `API.md`; nombre de worker `tanstack-start-app` | Cloudflare propio + DNS bajo control del usuario | pendiente (U-002, U-003) |
| Documentación con URLs de Lovable | Sí | `API.md` (URL alternativa y de preview), `.lovable/plan.md` | Actualizar tras el corte | pendiente |

## Salida (se verifica tras el corte)

Sin iniciar. Ver la checklist de la skill.
