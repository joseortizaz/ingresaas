# 09 — Bitácora de migración

## 2026-12-20 — Sesión 1 — Capa 0 + inicio de Capa 1

### Hecho
- Skill 0.4.0 fijada (`SKILL_VERSION.md`).
- Sensibilidad clasificada como **SENSIBLE** (usuario). Se aplica la referencia de PII. Respaldo B0 fuera del repo, no consultado.
- Datos compartidos con Academia Ceapsi registrados como pendientes (`21-shared-data.md`, B-001).
- Sonda de capacidades ejecutada, matriz de capacidades, **camino A** propuesto y regla de arbitraje → `00-project-dossier.md`.
- `.env` del historial de git analizado sin mostrar valores: solo valores públicos (URL, anon key, project id).
- Inicio de la Capa 1: instantánea del repo, rutas, nombres de variables de entorno, integraciones e inventario de salida de Lovable (`01`, `07`, `20`).
- No se ha modificado ningún archivo de código, configuración ni base de datos. Solo se escribió en `docs/migration/` y `CLAUDE.md`.

### Incidencias
- Una búsqueda con grep de nombres de trabajos cron incluyó por error `supabase/manual/` (excluido por el usuario). Solo devolvió un nombre que ya estaba en las migraciones. No se mostró contenido del archivo. Corregido en las búsquedas siguientes.
- Al leer `vite.config.ts` se mostró en la sesión la anon key pública de Lovable Cloud escrita en el código. Es pública por diseño y no se ha copiado a ningún documento.

### Gate
- **Capa 0 aprobada (L3) por el usuario el 2026-12-20, con el camino A.** La migración está en la Capa 1 (Captura).

### Control de versiones
- Documentación en la rama `migracion/capa-0-1` (commit `0827700`), subida a GitHub. **PR #16** hacia `main`, abierto manualmente por el usuario y **fusionado con squash** como `39c2719` (2026-12-20). Solo cambia documentación; no hay cambios de código desde `9cfa3c4`, así que el corpus sigue siendo válido.
- La anotación del PR y el ADR-001 llegaron después de la fusión y van en la rama `migracion/adr-001`.

### Decisiones
- **ADR-001:** edición en Lovable congelada durante la migración, por decisión del usuario. Resuelve U-009. El corpus sigue fijado en `9cfa3c4`.

### Pendiente
- BL-1 esquema vivo, BL-2 URL y cuentas sintéticas, BL-3 acceso a paneles.
- Capa 1: LOC, dependencias y CVE, guardas de rutas, capturas, fixtures, `.corpus/` cifrado y en `.gitignore`.

### Siguiente
- Resolver U-003, U-009, U-011 y U-012 con el usuario; recibir la exportación solo de esquema; continuar la Capa 1.

### Incertidumbres abiertas tocadas
U-001 … U-012 (todas nuevas).

### Nuevos elementos en cuarentena
B-001 … B-005.
