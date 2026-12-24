#!/usr/bin/env bash
# Ensayo completo de la migración de datos (S5) con datos SINTÉTICOS y Supabase local (infra/).
#
# 1. Base local con los fixtures sintéticos + una cuenta con 2FA + un archivo en tenant-assets.
# 2. Exportación en el formato de Lovable Cloud ("Export data"): pg_dump personalizado y comprimido (.backup).
# 3. Conteos del "origen".
# 4. La base se reinicia solo con las migraciones (= proyecto propio recién creado).
# 5. inspeccionar → cargar → subir-archivos → contar --comparar → comprobaciones de acceso.
# 6. Fallo provocado a mitad de carga: la transacción se revierte y la salida no muestra datos.
# 7. Repetición: cargar sin --vaciar se niega; con --vaciar e --incluir carga también las tablas excluidas.
#
# Requisitos: Docker y la CLI de Supabase. Uso: FIXTURES_PW=… bash infra/migracion/ensayo/ensayo.sh
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RAIZ="$(cd "$DIR/../../.." && pwd)"
M="$RAIZ/infra/migracion"
: "${FIXTURES_PW:?falta FIXTURES_PW (contraseña de los usuarios sintéticos)}"
PROJECT_ID="$(sed -nE 's/^project_id *= *"([^"]+)".*/\1/p' "$RAIZ/infra/supabase/config.toml")"
C="supabase_db_${PROJECT_ID}"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
TMPW="$(cd "$TMP" && pwd -W 2>/dev/null || pwd)"   # ruta nativa (Windows) para Node y Docker
paso() { echo; echo "== $*"; }

paso "1. Base local con datos sintéticos"
cd "$RAIZ"
supabase status --workdir infra >/dev/null 2>&1 || supabase start --workdir infra -x logflare,vector,studio,imgproxy,edge-runtime,realtime,postgres-meta,supavisor >/dev/null
bash infra/supabase/tests/run.sh | tail -1
ST="$(supabase status --workdir infra -o json 2>/dev/null)"
j() { echo "$ST" | node -e "let s='';process.stdin.on('data',d=>s+=d).on('end',()=>console.log(JSON.parse(s)['$1']))"; }
export API="$(j API_URL)" ANON="$(j ANON_KEY)" SR="$(j SERVICE_ROLE_KEY)"
PORT="$(echo "$(j DB_URL)" | sed -E 's#.*:([0-9]+)/.*#\1#')"
export DESTINO_DB_URL="postgresql://postgres:postgres@host.docker.internal:${PORT}/postgres"
node "$DIR/ensayo-auth.mjs" preparar "$TMPW"

paso "2. Exportación con el formato de Lovable Cloud (.backup)"
docker exec "$C" pg_dump -U supabase_admin -d postgres -Fc -Z zstd > "$TMP/lovable.backup"
echo "   $(du -k "$TMP/lovable.backup" | cut -f1) KB"

paso "3. Conteos del origen"
node "$M/contar.mjs" --sql | diff -q - "$M/conteos.sql" >/dev/null || { echo "   FALLO: conteos.sql no está al día (node infra/migracion/contar.mjs --sql > infra/migracion/conteos.sql)"; exit 1; }
node "$M/contar.mjs" --salida="$TMPW/origen.csv" > /dev/null
echo "   $(($(wc -l < "$TMP/origen.csv") - 1)) tablas contadas"

paso "4. Proyecto propio recién creado (solo migraciones)"
supabase db reset --workdir infra >/dev/null 2>&1
echo "   reiniciado"

paso "5a. inspeccionar"; node "$M/inspeccionar.mjs" "$TMPW/lovable.backup"
paso "5b. cargar";       node "$M/cargar.mjs" "$TMPW/lovable.backup"
paso "5c. subir-archivos"
DESTINO_URL="$API" DESTINO_SERVICE_ROLE_KEY="$SR" node "$M/subir-archivos.mjs" "$TMPW/bucket/tenant-assets" tenant-assets
paso "5d. contar --comparar"; node "$M/contar.mjs" --comparar="$TMPW/origen.csv"
paso "5e. acceso tras la carga"; node "$DIR/ensayo-auth.mjs" verificar "$TMPW"

paso "6. Fallo a mitad de carga: se revierte todo y no se muestran datos"
node "$M/contar.mjs" --salida="$TMPW/antes.csv" > /dev/null
docker exec "$C" psql -U postgres -d postgres -qc "ALTER TABLE public.clientes ADD CONSTRAINT s5_fallo_provocado CHECK (false) NOT VALID"
if node "$M/cargar.mjs" "$TMPW/lovable.backup" --vaciar > "$TMP/f.txt" 2>&1; then echo "   FALLO: la carga no falló"; exit 1; fi
docker exec "$C" psql -U postgres -d postgres -qc "ALTER TABLE public.clientes DROP CONSTRAINT s5_fallo_provocado"
grep -E "FALLÓ aquí|SQLSTATE|cancelada" "$TMP/f.txt" | sed 's/^/  /'
if grep -qE "SINT|ingresaas-sintetico|@" "$TMP/f.txt"; then echo "   FALLO: la salida muestra datos"; exit 1; else echo "   ok: la salida no contiene ningún dato de las filas"; fi
node "$M/contar.mjs" --comparar="$TMPW/antes.csv" | tail -1 | sed 's/^/   destino tras el fallo frente a justo antes: /'

paso "7. Repetición (incluyendo las tablas excluidas)"
if node "$M/cargar.mjs" "$TMPW/lovable.backup" > "$TMP/r.txt" 2>&1; then echo "   FALLO: cargó sobre un destino con datos sin --vaciar"; exit 1; fi
grep -q "ya tiene datos" "$TMP/r.txt" && echo "   ok: sin --vaciar se niega a cargar sobre datos"
node "$M/cargar.mjs" "$TMPW/lovable.backup" --vaciar --incluir=api_keys,webhook_endpoints | grep -E "excluidas:|Carga confirmada"
node "$M/contar.mjs" --comparar="$TMPW/origen.csv" | tail -1
echo; echo "== ENSAYO COMPLETO"
