#!/usr/bin/env bash
# Comprueba que src/integrations/supabase/types.ts coincide con el esquema de las migraciones (C5c).
# Requisitos: Supabase local en marcha con esta carpeta (supabase start --workdir infra) y las migraciones aplicadas.
# Uso:
#   infra/supabase/tests/tipos.sh            # falla si types.ts está desfasado
#   infra/supabase/tests/tipos.sh --update   # regenera types.ts
set -euo pipefail
RAIZ="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
DEST="$RAIZ/src/integrations/supabase/types.ts"
TMP="$(mktemp)"
generar() { supabase gen types typescript --local --workdir "$RAIZ/infra" --schema public > "$TMP"; }
# La CLI descarga la imagen postgres-meta de public.ecr.aws, que a veces rechaza la descarga por límite de uso
# ("Data limit exceeded"). En ese caso se reintenta con la copia de ghcr.io: es un fallo de red, no de tipos.
if ! generar; then
  echo "supabase gen types falló; reintento con el registro ghcr.io"
  SUPABASE_INTERNAL_IMAGE_REGISTRY=ghcr.io generar
fi
# La CLI no escribe la versión de PostgREST: se conserva la cabecera que usa createClient.
node -e '
const fs = require("fs");
const f = process.argv[1];
const a = "export type Database = {\n  public: {";
let s = fs.readFileSync(f, "utf8");
if (!s.includes(a)) { console.error("formato inesperado de supabase gen types"); process.exit(1); }
s = s.replace(a, "export type Database = {\n  // Allows to automatically instantiate createClient with right options\n  // instead of createClient<Database, { PostgrestVersion: \x27XX\x27 }>(URL, KEY)\n  __InternalSupabase: {\n    PostgrestVersion: \"14.5\"\n  }\n  public: {");
fs.writeFileSync(f, s);
' "$TMP"
if [ "${1:-}" = "--update" ]; then
  cp "$TMP" "$DEST"; echo "types.ts regenerado"; exit 0
fi
if diff -q "$TMP" "$DEST" >/dev/null; then
  echo "types.ts coincide con el esquema"
else
  echo "types.ts está desfasado respecto a las migraciones. Regenéralo con: bash infra/supabase/tests/tipos.sh --update"
  diff "$TMP" "$DEST" | head -40
  exit 1
fi
