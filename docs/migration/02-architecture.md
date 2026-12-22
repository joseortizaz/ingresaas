# 02 — Arquitectura (Capa 2)

Estado: **sección actual (as-is) en borrador para revisión** (2026-12-21). La sección objetivo (to-be) se escribe en la Capa 3.
Fuentes: código de `main` (`67afc9b`; sin cambios de código desde `9cfa3c4` salvo B-049 y las migraciones SQL de B-015, B-018/B-019, B-041 y B-061), esquema vivo, `05-dependency-map.md`, `06-database.md`, `01-reference-corpus.md` (LOC, dependencias, guardas).

## Actual (as-is)

### Vista general

```
Navegador (React 19, TanStack Router/Query; SSR + hidratación)
   │  supabase-js con la clave pública + JWT del usuario (sesión en localStorage vía previewAuthStorage)
   │      ├── PostgREST: lecturas y escrituras con RLS (45 tablas)
   │      ├── RPC: 62 funciones SQL (la mayor parte de la lógica de negocio)
   │      ├── Auth: contraseña + TOTP; Storage: logo, firma, certificados
   │      └── Turnstile (captcha) en alta e inicio de sesión
   ▼
Cloudflare Worker "tanstack-start-app" (TanStack Start + Nitro; publicado desde Lovable)
   ├── SSR de las páginas y página de error propia (server.ts, start.ts)
   ├── Server functions (createServerFn, 12): team.*, superadmin.*, api-keys.* → Supabase con service_role
   ├── API pública v1 (/api/public/v1/*: me, clientes, facturas, cobros, deliver) con claves de API
   ├── API interna (/api/internal/ecf-certificado) — e-CF, fuera de la réplica
   ├── Correo de Lovable (/lovable/email/*: webhook de auth, cola, envío transaccional, supresión, baja)
   └── Cron del Worker 0 10 * * * → recordatorios y avisos de mora (service_role + correo)
   ▼
Supabase en Lovable Cloud (Postgres 17)
   ├── RLS multiempresa: profiles.tenant_id + current_tenant_id() (exige aal2 si hay 2FA) + has_role()
   ├── Disparadores: stock, cuotas, webhooks (emit_webhook), alta de usuario (handle_new_user)
   ├── pg_cron (process-email-queue; otros sin confirmar, U-005), pgmq (cola de correo), pg_net (webhooks salientes)
   └── supabase_vault
   ▼
Servicios externos: API de correo de Lovable (notify.ingresaas.net), endpoints de webhooks de clientes, DGII e-CF (no activo)
```

### Capas y responsabilidades
| Capa | Dónde | Qué hace | Observación |
|---|---|---|---|
| Presentación | `src/routes` (41 páginas privadas + 9 públicas), `src/components` (8 propios + 46 shadcn/ui) | Formularios, tablas, vista previa y PDF en el navegador (jsPDF), Excel (xlsx), gráficos (recharts) | Páginas grandes que mezclan consulta, reglas y vista (p. ej. `facturas.nueva.tsx`) |
| Acceso a datos desde el cliente | `@/integrations/supabase/client.ts` + TanStack Query (40 archivos con `useQuery`/`useMutation`) | Consultas directas a tablas y llamadas RPC con la sesión del usuario | Sin capa de servicios: cada página arma sus consultas |
| Lógica de negocio | **Funciones SQL** (`SECURITY DEFINER`) | Facturas, NCF, cobros, asientos, nómina, ISR/TSS, inventario, API pública | Lógica duplicada entre funciones (asientos con códigos de cuenta distintos; UI y API) |
| Servidor | Worker: server functions, rutas API, cron | Operaciones con `service_role` (equipo, super admin, claves de API, recordatorios, webhooks, correo) | Middleware `attachSupabaseAuth` adjunta el JWT del usuario a las server functions |
| Autorización | RLS + `has_role` en SQL; guardas en el cliente (`_authenticated`, `AppShell`, `useAuth().hasRole`); comprobaciones propias en server functions | Tres sitios con reglas que no siempre coinciden (B-011, B-014, B-053) | Las guardas de rutas son solo del cliente (`01-reference-corpus.md`) |
| Datos | Postgres en Lovable Cloud | 45 tablas, 131 políticas, 10 disparadores | Ver `06-database.md` |

### Modelo multiempresa
Cada usuario tiene una empresa en `profiles.tenant_id`; `current_tenant_id()` la devuelve (NULL si tiene 2FA y la sesión es aal1) y todas las políticas filtran por ella. El rol vive en `user_roles (user_id, tenant_id, role)`; `has_role` lo comprueba en la empresa actual. El super admin (`super_admin` en cualquier empresa) lee todas las empresas. Cada alta (`signUp`) crea empresa, perfil y rol administrador por disparador.

### Estado y obtención de datos
- **TanStack Query** con un `QueryClient` único (`src/router.tsx`) para lecturas y mutaciones; estado local con `useState`; sin almacén global.
- Sesión y roles: `src/hooks/use-auth.ts` (`useAuth()` con `hasRole`/`hasAny`), alimentado por `supabase.auth` y `user_roles`.
- Formularios a mano (sin `react-hook-form` en las páginas; `form.tsx` de shadcn no se usa); validación con `zod` solo en la API pública.

### Construcción y despliegue
- `vite build` con `@lovable.dev/vite-tanstack-config` (incluye el plugin de Cloudflare, `componentTagger` e inyección de variables); salida Nitro en `.output/` y configuración `wrangler` generada. **La construcción local funciona** sin Lovable (2026-12-21), pero el paquete de configuración es de Lovable (`20-lovable-exit.md`).
- `vite.config.ts` incrusta como respaldo la URL, la clave pública y el id del proyecto de Lovable Cloud.
- Despliegue: publicación desde Lovable (congelada salvo excepciones, ADR-001). Dominio `ingresaas.net`.

### Transversal
- Errores: `error-capture.ts` + `observability.ts` (envío a `ERROR_WEBHOOK_URL`), página de error propia; avisos con `sonner`.
- Auditoría de negocio: `logs_auditoria`, escrita por varias RPC y server functions (no por todas: p. ej. cotizaciones, conduces, cambios de configuración).
- Correo: cola `pgmq` + API de Lovable; plantillas React Email en `src/lib/email-templates`.

### Tamaño
~21 150 LOC propias en `src` (sin generados), 58 migraciones SQL (6 434 LOC), 62 dependencias directas + 20 de desarrollo (`01-reference-corpus.md`).

## Auditoría (audit-checklist)

| Punto | Estado | Evidencia |
|---|---|---|
| **Estructura** | | |
| Puntos de entrada, enrutado y guardas | ok | `src/server.ts` (fetch + `scheduled`), `src/start.ts` (middleware de errores y de auth), `src/router.tsx`, `routes/__root.tsx`, layout `_authenticated`; guardas en `01-reference-corpus.md` (solo cliente, B-011) |
| Estado y obtención de datos | ok | TanStack Query + `useState` + `useAuth` (arriba) |
| Componentes compartidos y lógica duplicada | **hallazgo** | Compartidos: `AppShell`, `PageHeader`, `FacturaPreview`, `ReciboPreview`, `SubscriptionBanner`, `TwoFactorCard`, `Turnstile`. Duplicado: PDF en dos generadores independientes con cabecera, logo y firma repetidos (`factura-pdf.ts`, reutilizado por conduces y cotizaciones, y `recibo-pdf.ts`); asientos en 13 funciones SQL con lógicas de cuenta distintas (B-021, B-024); `crear_factura`/`crear_factura_api` y 3 versiones de `registrar_cobro` + `registrar_cobro_api` (B-032); reglas de rol en tres sitios |
| Código muerto o inalcanzable (no se elimina aún) | **hallazgo** | 28 componentes de `components/ui` sin uso (alert, avatar, calendar, carousel, chart, checkbox, command, drawer, dropdown-menu, form, popover, sidebar, table, …) y `hooks/use-mobile` (solo lo usa `sidebar`); `lib/ecf/build-xml.ts`, `dgii-client.ts`, `sign-xml.ts` sin importar (e-CF, ADR-004); carpeta `drizzle/` y `drizzle-orm` sin uso en ejecución (B-005); ruta `/mfa-challenge` que solo redirige a `/login`; funciones y tablas de migraciones nunca aplicadas (`06-database.md` §8) |
| **Comportamiento** | | |
| Cada ruta con al menos una funcionalidad | ok | `03-functional-inventory.md` (54 funcionalidades; todas las rutas de `src/routes` asignadas) |
| Roles: qué ve y hace cada uno | ok | Contratos (sección "Actor y permisos"), `06-database.md` §4 y §6; discrepancias UI/RLS/RPC en B-011, B-014, B-053, U-017 |
| Validaciones, valores por defecto y mensajes | ok + hallazgo | Secciones "Entradas" y "Errores" de los 54 contratos; validación del servidor ausente en varias RPC (B-032, B-048, B-054) |
| Estados vacío, cargando y error | ok + hallazgo | Sección "Señales observables en la UI" de los contratos; capturas por rol (`.corpus/screenshots/2026-12-21/`); listados vacíos por falta de FK (B-016); `navigate()` durante el render (B-017) |
| **Backend e integraciones** | | |
| Funciones de servidor/edge, disparadores y tareas programadas | ok | Sin edge functions; server functions y rutas del Worker (arriba); disparadores y cron en `05-dependency-map.md` §5.2 y §5.4 (cron en vivo incierto, U-005) |
| Webhooks y APIs de terceros | ok + hallazgo | Webhooks salientes por `pg_net` (SSRF, B-057); webhooks entrantes de correo de Lovable con HMAC; API pública v1; Turnstile; `07-integrations.md` |
| Servicios de Lovable a sustituir | ok | `20-lovable-exit.md` (inventario y, desde hoy, funcionalidades por dependencia) |
| Buckets de storage y reglas de acceso | **incierto** | 2 buckets; políticas no exportadas (U-028) |
| **Calidad** | | |
| Tests, build y lint | **hallazgo** | `vitest`: 3 archivos, **22 tests, todos pasan** (solo `dgii`, `format`, `cuotas-api`; ninguno de páginas ni SQL). `tsc --noEmit`: 0 errores. `vite build`: correcto. `eslint`: 24 303 problemas, de los que 23 964 son formato de Prettier (finales de línea CRLF y estilo), **328 `no-explicit-any`**, 1 `no-non-null-asserted-optional-chain` (`team.functions.ts:137`), 10 avisos en `components/ui` |
| Secretos en código o historial | hallazgo (registrado) | `.env` versionado con nombres en `07-integrations.md` (valores no copiados); claves públicas de respaldo en `vite.config.ts`; sal fija de cifrado de certificados (no es secreta, pero no se puede cambiar; B-003) |

## Objetivo (to-be)
Pendiente de la Capa 3. Entradas ya disponibles: backlog (B-001…B-062), `20-lovable-exit.md`, `05-dependency-map.md` §6, `06-database.md` §8 y §10.

### Conservar
### Cambiar
### Quitar
### Añadir

## Justificación
## Riesgos
