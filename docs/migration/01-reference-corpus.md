# 01 — Corpus de referencia (Capa 1)

Estado: **CERRADA**: Capa 1 aprobada (L3) por el usuario el 2026-12-21. Los 11 artefactos están hechos y referenciados aquí. Quedan pendientes en producción, sin bloquear el cierre: U-013 (consulta de catálogo), U-016 (probar la restauración de 4 tablas) y B-016 (conteo de FKs).
Datos SENSIBLES: solo esquema y datos sintéticos. `docs/migration/.corpus` → enlace a `V:\ingresaas-corpus`, en un contenedor VeraCrypt (ADR-002). Operativo desde el 2026-12-21 y en `.gitignore`. Sin montar, el corpus no es accesible.

## Instantánea del repo

| Campo | Valor |
|---|---|
| Commit | `9cfa3c43000e55896f4aa71b0e0d5e621267a38d` |
| Rama | `main` (sincronizada con `origin/main`) |
| Fecha del commit | 2026-11-20 12:36 UTC — "Pin search_path on email queue functions" (bot de Lovable) |
| Etiqueta | ninguna (proponer `pre-migracion-capa1` cuando el usuario lo apruebe) |
| Ramas remotas abiertas | 22 ramas `feat/*`, `fix/*`, `mejoras/*` (sin revisar si están fusionadas) |

## Artefactos

| # | Artefacto | Estado | Ubicación / nota |
|---|---|---|---|
| 1 | Instantánea del repo | hecho | esta sección |
| 2 | Inventario de archivos | **hecho** (2026-12-21) | Ver la sección "LOC por área". Salida en bruto: `.corpus/capa1/inventory.txt` |
| 3 | Rutas y guardas | **hecho** (2026-12-21) | 67 archivos de ruta: layout `_authenticated` + 41 páginas autenticadas, 9 páginas públicas, API pública v1 (7), API interna (1), 6 rutas `/lovable/email/*`, unsubscribe, sitemap. Ver la sección "Guardas de rutas" |
| 4 | Dependencias + CVE | **hecho** (2026-12-21) | Ver la sección "Dependencias". En bruto: `.corpus/capa1/deps-direct.txt`, `.corpus/capa1/bun-audit.json` |
| 5 | Esquema de BD | **esquema vivo recibido** | `.corpus/schema/schema.sql` (7194 líneas; exportado por el usuario sin filas) y `.corpus/schema/auth-triggers.txt` (UTF-16; un disparador: `on_auth_user_created` → `handle_new_user()`). Verificado por Claude: 0 `COPY`, 0 `INSERT` de nivel superior (los 94-98 `INSERT` están dentro de funciones), 0 correos, 0 claves. La única URL es el preview de Lovable. Contenido: 45 tablas `public`, todas con RLS, 131 políticas, 1 vista. Se ignoran `rls_auto_enable` y `ensure_rls` (son de Supabase, no de la app). Trasladados al corpus cifrado el 2026-12-21, con SHA-256 verificado; los originales del repo se borraron. Nunca estuvieron en git. Diferencias con las migraciones: U-001, U-013, U-014 |
| 6 | Nombres de variables de entorno | hecho | `07-integrations.md` |
| 7 | Integraciones externas | hecho (versión inicial) | `07-integrations.md` |
| 8 | Capturas | **hecho** (2026-12-21) | `.corpus/screenshots/2026-12-21/`: 225 capturas (anónimo + 6 usuarios sintéticos × 41 rutas autenticadas + 8 públicas), con `README.md` (matriz ruta × usuario) y `resumen.json`. Hechas con la app local (commit `0669882` = `9cfa3c4` en código) contra Supabase local con el esquema vivo y los fixtures. Peticiones externas bloqueadas (0 intentos). Ninguna captura de producción |
| 9 | Fixtures sintéticos | **hecho y validado** (2026-12-21) | `.corpus/fixtures/`: script de carga, verificación, README y `verificacion-2026-12-21.txt`. 6 usuarios sintéticos en 3 empresas, todos los estados de negocio, creados con las mismas RPC que la UI. Se cargan sin errores en un Supabase local con el esquema vivo, reproducible desde una base limpia. Huecos: 2FA, API keys, webhooks, certificados, B04, regalía y terminaciones (B-012) |
| 10 | Inventario de dependencias de Lovable | hecho (versión inicial) | `20-lovable-exit.md` |
| 11 | Este índice | en curso | — |

## LOC por área (commit `408df3a` = `9cfa3c4` en código; solo archivos versionados)

| Área | Archivos | LOC | Nota |
|---|---|---|---|
| `src/routes/_authenticated` | 41 | 8 125 | Páginas de la app |
| `src/routes/api` | 8 | 491 | API pública v1 + interna |
| `src/routes/lovable` | 6 | 1 226 | Correo de Lovable (a sustituir) |
| `src/components/ui` | 46 | 4 360 | shadcn/ui |
| `src/components` (resto) | 8 | 996 | |
| `src/lib` | 39 | 3 441 | Lógica (DGII, e-CF, correo, server functions) |
| `src/integrations` | 6 | 3 433 | Incluye `types.ts` generado (3 112) |
| `src/hooks` | 2 | 80 | |
| **`src` total** | **177** | **25 768** | Incluye `routeTree.gen.ts` generado (1 502). Sin generados: ~21 150 |
| `supabase/migrations` | 58 | 6 434 | SQL |
| `drizzle` | 8 | 40 (+ snapshots JSON) | |

Archivos más grandes: `cobros.tsx` 624, `reportes.tsx` 492, `perfil-empresa.tsx` 436, `gastos.tsx` 410, `reportes-internos.tsx` 402, `configuracion.tsx` 395.

## Dependencias (2026-12-21)

- 62 directas + 20 de desarrollo; ~1 022 paquetes en `bun.lock`. Gestor: bun 1.4.5 (`npm audit` no sirve: no hay `package-lock.json`).
- `bun audit` (solo lee `bun.lock`; no instala nada): **132 avisos en 29 paquetes**: 6 críticos, 59 altos, 49 moderados, 18 bajos.
- Clasificación por exposición (rastreada con `bun why`):

| Exposición | Paquetes | Comentario |
|---|---|---|
| **Producción (Worker/SSR)** | **`seroval` 1.5.6** (crítico + 4 altos + 1 moderado) | Lo usa TanStack Start/Router para serializar datos entre servidor y cliente. `@tanstack/router-core` pide `^1.6.7`, pero el `overrides` de `package.json` (commit del bot `5078a6d`, 2026-07-29) lo deja en 1.5.6 → **B-009** |
| Producción (navegador) | `dompurify` 3.4.5 (vía `jspdf`, opcional) | `jspdf` no usa `.html()` en el código → exposición baja |
| Producción (export) | `xlsx` 0.18.5 (2 altos, directa) | Solo se usa para **escribir** los reportes DGII (`src/lib/dgii.ts`); los dos fallos afectan a la lectura → exposición baja. Sin versión arreglada en npm (SheetJS publica fuera de npm) |
| Producción (validación) | `zod` 3.x (1 alto, directa) | Valida la entrada de la API pública: agotamiento de memoria con colecciones enormes → media |
| Solo desarrollo/build | `vite` (crítico: servidor dev expuesto en red), `vitest`/`tinypool`, `cross-spawn`/`eslint`, `shell-quote`/`launch-editor` (vía `@lovable.dev/vite-tanstack-config`), `esbuild`, `undici`/`ws`/`sharp` (vía `miniflare`/`wrangler`), `postcss`, `brace-expansion`, `glob`, `minimatch`, `js-yaml`, `semver`, `nanoid`, `babel` | Riesgo para el equipo del desarrollador y el CI, no para los usuarios |
| Herramienta en dependencias de producción | `engine.io`/`socket.io-parser`/`fast-uri` (vía `react-email`, su servidor de vista previa) | Las plantillas solo usan los componentes; el servidor de vista previa no se despliega → baja (U-018) |

## Guardas de rutas (2026-12-21)

**Tres capas, de más débil a más fuerte:**

1. **Layout `_authenticated` → `AppShell`, solo en el cliente.** No hay `beforeLoad`. En el navegador: sin sesión → `/login`; MFA pendiente → `/login`; contraseña obligatoria → `/cambiar-password`. El SSR no aplica guarda (U-019).
2. **Menú por rol (`NAV` en `src/components/AppShell.tsx`).** Solo **oculta enlaces**. Escribiendo la URL se abre la página. `super_admin` ve solo su panel.
3. **Base de datos (RLS) y servidor.** Es la protección real:
   - RLS: 45/45 tablas. 41 tienen alguna política por rol de la app; 4 no la tienen (tablas de infraestructura de correo: `email_send_log`, `email_send_state`, `email_unsubscribe_tokens`, `suppressed_emails`). La matriz de qué puede hacer cada rol por tabla queda para la Capa 2 (U-017).
   - Server functions: 12 en 3 archivos (`api-keys`, `superadmin`, `team`). Todas con `requireSupabaseAuth` y chequeo de rol.
   - API interna `ecf-certificado`: `requireAdmin` (consulta `user_roles` con service role).
   - API pública v1: API key (`api-auth`). `_deliver`: `WEBHOOK_DISPATCH_SECRET`. `/lovable/email/*`: HMAC con `LOVABLE_API_KEY`.

**Matriz de páginas autenticadas** (rol del menú → ¿la página lo comprueba?):

| Página(s) | Roles en el menú | Chequeo en la página |
|---|---|---|
| `superadmin`, `superadmin_.suscripciones` | super_admin | Sí (`roles.includes("super_admin")`) |
| `dashboard` | todos | `beforeLoad`: un super_admin se redirige a `/superadmin` |
| `api-integraciones`, `auditoria`, `configuracion`, `planes`, `reportes-internos` | administrador | Sí (`hasRole("administrador")`) |
| `suscripcion` | administrador | No |
| `perfil-empresa` | admin, contador, agente | Solo la edición se limita a administrador |
| `facturas.*`, `cotizaciones.*`, `conduces.*`, `clientes`, `productos` | admin, agente, contador | No |
| `recurrentes`, `cobros`, `cobros.$id` | admin, agente | No |
| `cuentas-por-cobrar`, `proveedores`, `gastos`, `cuentas`, `asientos`, `nomina.*` (10 páginas) | admin, contador | No |
| `reportes` | todos | No |
| `mfa` | todos | No (cada usuario gestiona su propia 2FA) |
| `mfa-challenge` | — | `beforeLoad` → redirige siempre a `/login` |

Consecuencia: por ejemplo, un `agente_facturacion` puede abrir `/nomina/empleados` escribiendo la URL. Lo que vea depende solo de la RLS (U-017). Es comportamiento actual: la réplica lo conserva, y la mejora va al backlog (B-011).

## Huecos conocidos

- ~~No hay esquema vivo~~ → recibido el 2026-12-20. El proyecto de prueba de la restauración ya fue eliminado, así que no queda staging.
- No hay entorno de staging conocido.
- No hay cuentas de prueba ni datos sintéticos.
- Sin acceso confirmado a los paneles de Lovable Cloud, Cloudflare ni DNS.
- `supabase/manual/` excluido de la lectura por decisión del usuario.

> **C1d (2026-12-28):** las rutas privadas comprueban el rol con la misma matriz del menú (`src/lib/permisos-rutas.ts`); quien escribe la URL de un módulo que su rol no ve recibe "No tienes acceso a esta sección" (B-011).
