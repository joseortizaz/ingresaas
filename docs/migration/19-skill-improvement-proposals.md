# 19 — Propuestas de mejora de la skill

Sin PII ni datos del proyecto.

| ID | Propuesta | Motivo |
|----|-----------|--------|
| SP-001 | Al instalar como plugin, incluir `VERSION`, `references/`, `templates/` y `scripts/`, o que `SKILL.md` avise si faltan | La copia sincronizada solo traía `SKILL.md`; había que localizar la copia completa a mano |
| SP-002 | `capability_probe.sh`/`extract_db_schema.sh`: excluir explícitamente las carpetas que el usuario marque como no legibles (p. ej. SQL manuales) | Los grep recursivos de las sondas pueden entrar en archivos excluidos |
| SP-003 | Añadir a `extract_env_vars.sh` el análisis del historial de git (`git log -- .env*`), mostrando solo nombres y una clasificación del tipo de valor | Un `.env` borrado sigue en el historial y suele pasarse por alto |
