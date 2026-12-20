# 01 — Corpus de referencia (Capa 1)

Estado: **EN CURSO** (iniciado el 2026-12-20). No cerrar sin aprobación L3.
Datos SENSIBLES: solo esquema y datos sintéticos. `docs/migration/.corpus/` aún no se ha creado. Antes de crearlo hay que añadirlo a `.gitignore` y ubicarlo en un volumen cifrado (decisión del usuario).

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
| 2 | Inventario de archivos | parcial | 177 archivos en `src/` (117 tsx, 59 ts), 62 sql, 7 png. Falta LOC por área (`inventory_files.sh`) → `.corpus/` |
| 3 | Rutas | parcial | 67 archivos de ruta: 42 autenticadas (`_authenticated/*`), 9 páginas públicas, API pública v1 (7), API interna (1), 6 rutas `/lovable/email/*`, unsubscribe, sitemap. Faltan los guardas por rol |
| 4 | Dependencias + CVE | pendiente | `extract_deps.sh` + `bun audit`/`npm audit` |
| 5 | Esquema de BD | parcial | Migraciones en el repo (49 tablas `public.*`, 2 buckets, extensiones). **Falta el esquema vivo** (BL-1, U-001) |
| 6 | Nombres de variables de entorno | hecho | `07-integrations.md` |
| 7 | Integraciones externas | hecho (versión inicial) | `07-integrations.md` |
| 8 | Capturas | pendiente | Requiere URL + cuentas con datos sintéticos por rol (BL-2). Nunca con datos reales |
| 9 | Fixtures sintéticos | pendiente | — |
| 10 | Inventario de dependencias de Lovable | hecho (versión inicial) | `20-lovable-exit.md` |
| 11 | Este índice | en curso | — |

## Huecos conocidos

- No hay esquema vivo ni acceso de solo esquema a Lovable Cloud.
- No hay entorno de staging conocido.
- No hay cuentas de prueba ni datos sintéticos.
- Sin acceso confirmado a los paneles de Lovable Cloud, Cloudflare ni DNS.
- `supabase/manual/` excluido de la lectura por decisión del usuario.
