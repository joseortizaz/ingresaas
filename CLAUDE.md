# IngreSaaS — instrucciones para Claude Code

Este proyecto está en **migración** con la skill `app-migration-and-reconstruction`
(versión en `docs/migration/SKILL_VERSION.md`). La metodología vive en la skill: no se duplica aquí.

## Al iniciar cada sesión
1. Leer `docs/migration/SKILL_VERSION.md` y comprobar que la versión coincide con la skill.
2. Leer las 3 últimas entradas de `docs/migration/09-migration-log.md`.
3. Leer las incertidumbres abiertas de `docs/migration/11-uncertainty-ledger.md`.
4. Deducir la capa y el slice actuales, y leer la referencia de esa capa en la skill.

## Reglas del proyecto
- **Datos SENSIBLES** (fiscales, nómina, certificados digitales). Aplicar la referencia
  `pii-and-sensitive-data.md` de la skill: solo esquema y datos sintéticos. Nunca leer registros
  reales, volcados ni capturas con datos reales. No usar `query_database`/`execute_sql` contra producción.
- Preguntar al usuario por la sensibilidad antes de abrir cualquier dato.
- No leer `archivo/supabase-lovable/manual/` (antes `supabase/manual/`) sin aprobación expresa.
- `docs/migration/.corpus` es un enlace a un contenedor VeraCrypt (`V:`; ADR-002). Si no está montado, pedírselo
  al usuario; nunca crear el corpus en una carpeta normal. Nunca quitarlo de `.gitignore`.
- El respaldo B0 está fuera del repo: no buscarlo ni abrirlo.
- `.env`: no mostrar ni copiar valores; solo nombres (ver `docs/migration/07-integrations.md`).
- Conexión y transferencia con **Academia Ceapsi**: pendientes y fuera de la réplica
  (`docs/migration/21-shared-data.md`, backlog B-001). No implementar sin un slice aprobado.
- **Edición en Lovable congelada** (ADR-001 en `docs/migration/10-decisions.md`). Al iniciar cada sesión,
  comprobar que no hay commits nuevos del bot en `main` desde `9cfa3c4`.
- Objetivo: independencia total de Lovable (`docs/migration/20-lovable-exit.md`).
- Hasta cerrar la Capa 1 con aprobación: no modificar código, configuración ni base de datos.
- Responder al usuario en español.

## Proyecto
- Stack: TanStack Start + React 19 en Cloudflare Workers; Supabase en Lovable Cloud (destino: cuenta Supabase propia); bun.
- Comandos: ver `README.md`.
