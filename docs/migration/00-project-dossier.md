# 00 — Dossier del proyecto (Capa 0)

Estado: **APROBADO (L3) por el usuario el 2026-12-20, con el camino A.**
Fecha: 2026-12-20 · Skill 0.4.0 · Commit de referencia: `9cfa3c43000e55896f4aa71b0e0d5e621267a38d` (main, 2026-11-20).

## 1. Identificación

| Campo | Valor |
|---|---|
| Proyecto | IngreSaaS (antes "Balance Activo") |
| Qué es | SaaS multi-tenant de facturación, contabilidad y nómina para República Dominicana (NCF, ITBIS, DGII 606/607/608, TSS/ISR, e-CF en preparación) |
| Repositorio | GitHub `joseortizaz/ingresaas`, rama `main`, 495 commits (mezcla de `gpt-engineer-app[bot]` y PRs del usuario) |
| URLs conocidas (por código, sin verificar) | `ingresaas.net` (dominio propio), `balanceactivo.lovable.app` (alternativa), preview de Lovable |
| Stack | React 19 + TanStack Start/Router/Query, Tailwind v4, shadcn/ui; servidor en Cloudflare Workers (`wrangler.jsonc`, cron diario 10:00 UTC); Supabase (Postgres + RLS) en **Lovable Cloud**; bun; Vitest; CI en GitHub Actions |
| Objetivo final | **Independencia total de Lovable** (lovable-exit-checklist) y backend en la **cuenta Supabase propia del usuario** |

## 2. Sensibilidad de datos

**Clasificación: SENSIBLE** (confirmada por el usuario el 2026-12-20).
Datos identificables + fiscales (RNC/cédula, facturas, cobros), de nómina (empleados, salarios,
préstamos, terminaciones) y certificados digitales de firma por tenant.

Se aplica `references/pii-and-sensitive-data.md` desde este punto:
- Solo esquema y datos sintéticos. Nunca registros reales, volcados ni capturas con datos reales.
- No se usan conexiones que puedan leer filas reales (incluye los conectores MCP de Lovable/Supabase con `query_database`/`execute_sql`).
- Los scripts sobre datos reales los ejecuta el usuario fuera de Claude Code y solo comparte conteos y códigos de error.
- **Respaldo B0**: hecho por el usuario, fuera del repositorio. Claude no lo busca ni lo abre.
- Lectura del repo autorizada: todo **excepto `supabase/manual/`** (requiere aprobación aparte).

## 3. Datos compartidos

Sí: **Academia Ceapsi**. Se aplica `references/shared-data-projects.md`. Conexión y transferencia
**pendientes**, fuera de la réplica, registradas en `12-improvement-backlog.md` (B-001) y
`21-shared-data.md`. No se implementan.

## 4. Matriz de capacidades

| # | Capacidad | Estado | Evidencia / nota |
|---|---|---|---|
| 1 | Código fuente | **available** | Repo local completo, historial íntegro, no ofuscado, stack moderno |
| 2 | Esquema de BD | **partial** | 58 migraciones en `supabase/migrations/` + 3 en `drizzle/migrations/` (dos sistemas de migración). Falta el **esquema vivo** de Lovable Cloud (solo estructura) para comparar → U-001 |
| 3 | Nombres de variables de entorno | **available** | Código + `.env.example` + historial de `.env`. Ver `07-integrations.md`. Nombres de secretos del vault de BD: desconocidos (U-006) |
| 4 | App en ejecución (URL + cuentas) | **partial** | URLs deducidas del código, sin confirmar cuál es producción (U-003). Sin cuentas de prueba con datos sintéticos por rol (U-011) |
| 5 | Paneles de servicios externos | **partial / missing** | Lovable Cloud (usuario). Cloudflare (Turnstile, ¿hosting?), correo vía Lovable (`notify.ingresaas.net`), DGII (solo placeholders). Acceso del usuario a cada panel sin confirmar (U-002, U-008) |

## 5. Camino elegido: **A — adoptar y endurecer**

Justificación: código fuente completo y legible, stack moderno (TanStack Start + Supabase),
migraciones versionadas, README y API.md útiles, CI existente. Reconstruir por observación
(camino B) sería un coste innecesario.

## 6. Regla de arbitraje de la fuente de verdad

`app en ejecución + esquema vivo de BD > código fuente (main @ 9cfa3c4) > documentación (README, API.md, .lovable/plan.md) > memoria`.

Notas:
- Las migraciones en el repo **no** se consideran el esquema real hasta compararlas con el esquema vivo (U-001).
- Si la app en ejecución contradice el código, se registra en `11-uncertainty-ledger.md` y no se elige solo.

## 7. Bloqueos

| ID | Bloqueo | Bloquea | Qué se necesita del usuario |
|---|---|---|---|
| BL-1 | Esquema vivo no disponible | Cierre de Capa 1 | Exportación **solo de esquema** (sin filas) de Lovable Cloud, hecha por el usuario |
| BL-2 | URL de producción y cuentas de prueba por rol | Capturas (Capa 1) | Confirmar URL; crear cuentas y un tenant con datos **sintéticos**, o aceptar capturas en entorno local |
| BL-3 | Acceso a paneles (Lovable Cloud, Cloudflare, DNS de ingresaas.net) | Inventario de salida de Lovable | Confirmar qué paneles controla el usuario |

Actualización 2026-12-20: **BL-1 resuelto** (`schema.sql` recibido). **BL-2 parcial**: la URL de producción es `https://ingresaas.net` y los roles están definidos, pero faltan las cuentas sintéticas. BL-3 sigue abierto.

Ninguno impide aprobar la Capa 0 si el usuario **acepta el riesgo** y los provee durante la Capa 1.

## 8. Riesgos iniciales

1. **Datos sensibles + certificados digitales**: el bucket `certificados-digitales` y la clave `CERT_ENCRYPTION_KEY` hacen que la migración de almacenamiento y secretos sea crítica.
2. **Dependencia fuerte de Lovable Cloud**: base de datos, usuarios de auth, storage, vault, pg_cron, pgmq, correo (subdominio delegado a Lovable), paquetes `@lovable.dev/*` y build. Ver `20-lovable-exit.md`.
3. **Migración de usuarios de auth**: sin confirmar si Lovable Cloud permite exportar hashes de contraseña y factores MFA → posible plan de restablecimiento (U-004).
4. **Dos sistemas de migración** (Supabase CLI y drizzle con `LOVABLE_DB_MIGRATION_URL`) y migraciones que redefinen objetos varias veces → el historial no refleja con fiabilidad el esquema real.
5. **Ediciones concurrentes**: el bot de Lovable sigue haciendo commits en `main` (último 2026-11-20). Si se sigue editando en Lovable, el corpus queda desfasado (U-009).
6. **Historial de git con `.env`**: entre 2026-05-19 y 2026-07-21 hubo un `.env` versionado. Solo contenía valores públicos (ver `07-integrations.md`), pero no se ha escaneado todo el historial en busca de secretos en otros archivos (B-002).
7. **Pocas pruebas**: solo lógica pura (`dgii.ts`, `format.ts`); la lógica crítica vive en funciones SQL sin pruebas.
8. **Proyecto compartido con Academia Ceapsi**: riesgo de mezclar la conexión con la réplica. Mitigación: cuarentena (B-001).

## 9. Aprobación L3

- [x] 2026-12-20 — El usuario aprueba la Capa 0 con el camino A. Los bloqueos BL-1, BL-2 y BL-3 siguen abiertos y se resuelven durante la Capa 1; impiden **cerrarla**, no empezarla.
