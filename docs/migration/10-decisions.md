# 10 — Decisiones (ADR)

## ADR-001 — Congelar la edición en Lovable durante la migración

- **Fecha:** 2026-12-20 (sesión 1, Capa 1).
- **Contexto:** el bot de Lovable (`gpt-engineer-app[bot]`) hacía commits directos en `main`; el último fue `9cfa3c4`, el 2026-11-20. Cualquier edición nueva en Lovable desfasaría el corpus de referencia, tomado en ese commit, y rompería la comparación de "sin regresión" (U-009).
- **Opciones:**
  1. Seguir editando en Lovable y volver a capturar el corpus en cada cambio.
  2. Congelar la edición en Lovable mientras dure la migración.
- **Decisión:** opción 2, tomada por el usuario. Nadie edita el proyecto en Lovable (ni con prompts, ni con el editor visual, ni con el conector) hasta que se complete la salida de Lovable.
- **Alcance:**
  - La app publicada **sigue funcionando** en Lovable Cloud. Lo que se congela es la edición, no el servicio.
  - Los cambios urgentes en producción se hacen en el repo, en una rama con PR y con aprobación del usuario, y se registran en `09-migration-log.md` como desviación del corpus.
  - Lovable no ofrece un bloqueo técnico. La congelación es una regla de proceso. Una salvaguarda técnica posible sería proteger `main` en GitHub para exigir PR. Está pendiente de que el usuario la decida, porque podría afectar a la sincronización de Lovable.
- **Consecuencias:**
  - El corpus sigue siendo válido en `9cfa3c4`.
  - Al inicio de cada sesión, comprobar que en `main` no hay commits nuevos del bot: `git fetch && git log 9cfa3c4..origin/main --format='%h %an %s'`. Si aparece alguno, registrarlo como incidencia y evaluar si hay que volver a capturar.
- **Contratos relacionados:** ninguno todavía.
