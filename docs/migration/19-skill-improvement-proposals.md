# 19 — Propuestas de mejora de la skill

Sin PII ni datos del proyecto.

| ID | Propuesta | Motivo |
|----|-----------|--------|
| SP-001 | Al instalar como plugin, incluir `VERSION`, `references/`, `templates/` y `scripts/`, o que `SKILL.md` avise si faltan | La copia sincronizada solo traía `SKILL.md`; había que localizar la copia completa a mano |
| SP-002 | `capability_probe.sh`/`extract_db_schema.sh`: excluir explícitamente las carpetas que el usuario marque como no legibles (p. ej. SQL manuales) | Los grep recursivos de las sondas pueden entrar en archivos excluidos |
| SP-003 | Añadir a `extract_env_vars.sh` el análisis del historial de git (`git log -- .env*`), mostrando solo nombres y una clasificación del tipo de valor | Un `.env` borrado sigue en el historial y suele pasarse por alto |
| SP-004 | Los scripts SQL que se entreguen para producción deben tolerar objetos ausentes (`to_regprocedure`/`to_regclass` + aviso) y probarse localmente quitando objetos de la plataforma | El volcado del esquema incluía una función de la plataforma que ya no existía en producción; el script falló entero |
| SP-005 | Al entregar SQL para que el usuario lo copie, darlo en un bloque de código aislado, sin texto en las líneas contiguas, y pedir que use el botón de copiar | El usuario copió también la frase explicativa y el editor rechazó todo el bloque |
| SP-006 | Añadir a la db-analysis-checklist: "¿Las políticas permiten escribir directamente en tablas que solo deberían modificar las RPC?" (prueba por rol con la clave pública) | Hallazgo de integridad fiscal (escritura directa) que el checklist de RLS no pedía explícitamente |
