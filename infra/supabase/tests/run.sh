#!/usr/bin/env bash
# Pruebas de base de datos de IngreSaaS (slice S2). Solo datos sintéticos.
#
# Requisitos: Supabase local en marcha con esta carpeta (supabase start --workdir infra).
# Uso:
#   infra/supabase/tests/run.sh            # compara con esperado/ y falla si algo cambia
#   infra/supabase/tests/run.sh --update   # regenera esperado/ (revisar el diff antes de confirmar)
#
# Variables opcionales:
#   FIXTURES_PW   contraseña de los usuarios sintéticos (si falta, se genera una al azar)
#   DB_CONTAINER  contenedor de Postgres (por defecto, el del project_id de infra/supabase/config.toml)
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG="$DIR/../config.toml"
PROJECT_ID="$(sed -nE 's/^project_id *= *"([^"]+)".*/\1/p' "$CONFIG")"
C="${DB_CONTAINER:-supabase_db_${PROJECT_ID}}"
PW="${FIXTURES_PW:-$(head -c 18 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 20)}"
UPDATE=0; [ "${1:-}" = "--update" ] && UPDATE=1
OUT="$(mktemp -d)"

psql_c() { docker exec -i -e PGOPTIONS="-c client_min_messages=warning" "$C" psql -U postgres -d postgres -v ON_ERROR_STOP=1 -q -X "$@"; }

echo "== Reiniciando la base ($C)"
( cd "$DIR/../.." && supabase db reset --workdir . >/dev/null )

echo "== Cargando fixtures sintéticos"
psql_c -v pw="$PW" < "$DIR/fixtures/ingresaas-sintetico.sql" > "$OUT/fixtures.log"
psql_c < "$DIR/fixtures/ingresaas-sintetico-verificacion.sql" > "$OUT/verificacion.out" 2>&1

fallos=0
comparar() {
  local nombre="$1" salida="$2"
  if [ "$UPDATE" = 1 ]; then
    cp "$salida" "$DIR/esperado/$nombre.out"
    echo "   actualizado: $nombre"
  elif diff -u "$DIR/esperado/$nombre.out" "$salida" > "$OUT/$nombre.diff"; then
    echo "   ok: $nombre"
  else
    echo "   DIFERENTE: $nombre"; cat "$OUT/$nombre.diff"; fallos=$((fallos + 1))
  fi
}

echo "== Comparando resultados"
comparar verificacion "$OUT/verificacion.out"
for f in "$DIR"/sql/*.sql; do
  n="$(basename "$f" .sql)"
  psql_c < "$f" > "$OUT/$n.out" 2>&1 || { echo "   ERROR al ejecutar $n"; cat "$OUT/$n.out"; fallos=$((fallos + 1)); continue; }
  comparar "$n" "$OUT/$n.out"
done

rm -rf "$OUT"
if [ "$fallos" -gt 0 ]; then echo "== $fallos prueba(s) con diferencias"; exit 1; fi
echo "== Todas las pruebas de base de datos coinciden"
