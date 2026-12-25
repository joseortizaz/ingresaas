# 20 — Salida de Lovable

> **Corte hecho el 2026-12-25:** `ingresaas.net` lo sirve el Worker propio (`ingresaas-produccion`) con el Supabase propio y Resend. Lovable Cloud sigue intacto y congelado como vuelta atrás hasta S7.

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
| **URL de Lovable dentro de la base de datos** (hallado en S2) | Sí | `email_queue_dispatch` y `email_queue_wake` llaman a `https://project--<id>.lovable.app/lovable/email/queue/process` con la clave de servicio del vault | En la base propia se lee del secreto `email_queue_process_url` (ADR-015); S4 lo apunta al procesador propio | **sustituido en la base propia (S2)** |
| Correo y webhooks de correo vía Lovable | Sí | `notify.ingresaas.net` delegado a nameservers de Lovable; verificación HMAC con `LOVABLE_API_KEY` | Proveedor propio (p. ej. Resend/SES) + DNS propio | pendiente (U-008) |
| Pagos | No encontrado | sin Stripe en dependencias | — | n/a (verificar suscripciones en Capa 2) |
| Hosting, dominio, DNS | Sí | `ingresaas.net`, `balanceactivo.lovable.app`, URL de preview en `API.md`; nombre de worker `tanstack-start-app` | Cloudflare propio + DNS bajo control del usuario | pendiente (U-002, U-003) |
| Documentación con URLs de Lovable | Sí | `API.md` (URL alternativa y de preview), `.lovable/plan.md` | Actualizar tras el corte | pendiente |

## Funcionalidades por dependencia (Capa 2, 2026-12-21)

Qué funcionalidades del inventario dejan de funcionar si se quita cada dependencia sin sustituirla. Fuente: `05-dependency-map.md` (extracción del código) y los contratos.

| Dependencia de Lovable | Funcionalidades afectadas | Cómo | Orden sugerido para la Capa 3 |
|---|---|---|---|
| Backend Lovable Cloud (Postgres, PostgREST, RPC) | Todas salvo F-052, F-053, F-054 | Toda la lógica de negocio está en SQL y RLS | Primero: Supabase propio con el esquema vivo + migraciones nuevas |
| Usuarios de auth y factores TOTP | F-001…F-008, F-044 y todas las privadas (sesión) | `supabase.auth`; `auth.admin.*` en server functions | Junto con el backend (U-004) |
| Storage de Lovable Cloud | F-007 (logo y firma), F-015…F-019 y F-023 (logo y firma en PDF), F-010 (certificados, fuera de la réplica) | buckets `tenant-assets`, `certificados-digitales` | Junto con el backend (U-007, U-028) |
| `previewAuthStorage.ts` (broker de sesión de la vista previa) | Todas las que usan el cliente de Supabase (privadas, F-001…F-005, F-051) | el cliente guarda la sesión con él | Al cambiar el hosting: almacenamiento por defecto de supabase-js |
| Correo de Lovable (`@lovable.dev/email-js`, `@lovable.dev/webhooks-js`, `LOVABLE_API_KEY`, `LOVABLE_SEND_URL`, `notify.ingresaas.net`) | **F-050**, y a través de él F-001 (confirmación), F-003 (recuperación), F-008 (invitación), F-015 (factura por correo), F-025 (recordatorios y mora), F-051 (baja) | 6 rutas `/lovable/email/*`, cola `pgmq`, cron `process-email-queue` | Antes del corte: proveedor propio + DNS (U-008, B-003, B-025) |
| `@lovable.dev/vite-tanstack-config` | Construcción de toda la app (hoy construye en local sin Lovable) | plugin de Cloudflare, inyección de variables, `componentTagger` | Antes del primer despliegue propio |
| Claves de Lovable Cloud de respaldo en `vite.config.ts` | Todas (si faltan variables en el despliegue) | URL, clave pública e id incrustados | Al cambiar el backend |
| Hosting y publicación en Lovable (Worker `tanstack-start-app`) | Todas; F-025 (cron del Worker), F-048/F-049 (API y despacho de webhooks), F-008/F-044/F-047 (server functions) | despliegue y secretos en Lovable | Cloudflare propio (U-002) |
| `ERROR_WEBHOOK_URL` (configurada en Lovable) | Transversal (observabilidad) | `observability.ts`; sin ella no hace nada | Opcional |
| Texto público que menciona Lovable (`/seguridad`) | F-053 | contenido | Tras el corte |
| `.lovable/`, `API.md` con URLs de Lovable | Ninguna (documentación) | — | Tras el corte |

## Salida (se verifica tras el corte)

Checklist de la skill (`lovable-exit-checklist.md`), estado a 2026-12-25:

| Punto | Estado | Evidencia |
|---|---|---|
| Instalación y construcción limpias sin Lovable | ✅ | S6b: lockfile con el registro público de npm (instalación con caché vacía), configuración propia; CI y despliegues desde GitHub |
| Búsqueda de "lovable" solo en documentación histórica | ⏳ S7a / S7b | S7a deja solo: scripts de migración y migraciones ya aplicadas (historia), `archivo/`, y la ruta temporal `/lovable/email/queue/process` (se retira en S7b) |
| Datos, usuarios y archivos movidos; conteos comparados por el usuario | ✅ | S5 y S6 B3: 0 diferencias |
| Inicio de sesión de los usuarios existentes | ✅ | Contraseña y 2FA conservadas (aal2) |
| Secretos recreados por el usuario en los servicios nuevos | ✅ | Worker, vault, Resend, GitHub; claves expuestas en el chat rotadas |
| Dominio, correo, redirecciones y webhooks al sistema nuevo | ✅ / ⏳ | `ingresaas.net`, `www`, Resend y webhook ✅; vault de la cola a `/api/email/queue/process` y retirada de `notify` / `_lovable-email` en S7b |
| App despublicada en Lovable y flujos principales funcionando | ⏳ S7b | Tras un periodo estable |

Antes de borrar la cuenta de Lovable (usuario): todos los proyectos listados y migrados o descartados; exportaciones guardadas (`V:\migracion\`); repositorio en la cuenta propia de GitHub; ningún dominio, correo o backend dependiente; periodo estable de uso real.

## Plan de salida (Capa 3, 2026-12-21)

Ninguna dependencia de Lovable se conserva. Decisiones: ADR-008 a ADR-013.

| Dependencia | Sustitución | Slice | Datos a exportar (lo hace el usuario) | Verificación | Vuelta atrás |
|---|---|---|---|---|---|
| Backend Lovable Cloud | Supabase propio (pruebas y producción) | S2, S6 | Esquema (estructura) y datos de las 45 tablas | Diff de esquema; conteos por tabla; contratos R1–R4 | DNS a Lovable; Lovable Cloud intacto |
| Usuarios de auth y TOTP | Auth del Supabase propio | S5, S6 | `auth.users`, `auth.identities`, `auth.mfa_factors` con hashes (o plan B) | Conteos; inicio de sesión de una cuenta real y con 2FA | Seguir en Lovable Cloud · **S5: scripts y ensayo listos** (`infra/migracion/`) |
| Storage | Storage del Supabase propio | S2 (políticas), S5/S6 (archivos) | Archivos de `tenant-assets` (y `certificados-digitales` si los hay) | Conteos de objetos; logo y firma en PDF | Seguir en Lovable Cloud · **S5: `subir-archivos.mjs` ensayado** |
| `previewAuthStorage.ts` | `src/lib/almacenamiento-sesion.ts` (localStorage) por alias en la construcción propia (S3); el archivo se borra en S6 | S3 | — | Sesión y guardas por rol (E2E) | Revertir PR |
| Correo de Lovable | Resend: API para todo el envío (proveedor por entorno), hook nativo "Send Email" de Supabase para autenticación y webhooks de Resend para supresiones (ADR-016) | S4 | Lista de supresiones y tokens de baja (`suppressed_emails`, `email_unsubscribe_tokens`) | Envío real de cada plantilla en pruebas; baja | Producción sigue con Lovable hasta S6 |
| `@lovable.dev/vite-tanstack-config` | Configuración de Vite explícita (`vite.config.propio.ts`, S3; sustituye a `vite.config.ts` en S6) | S3 | — | Build en CI y despliegue en pruebas | Revertir PR |
| Claves de respaldo en `vite.config.ts` | Variables obligatorias por entorno | S1 | — | Build falla sin variables; app local funciona con ellas | Revertir PR |
| Hosting en Lovable | Worker `ingresaas` en Cloudflare propio | S3, S6 | Nombres de secretos (valores los crea el usuario) | Respuesta real de rutas y cron | DNS a Lovable |
| `ERROR_WEBHOOK_URL` | Configurada por el usuario (o sin ella) | S3 | — | Error provocado en pruebas | — |
| Texto de `/seguridad`, `.lovable/`, `API.md` | Textos propios; documentación histórica | S7 | — | Búsqueda de "lovable" | — |

