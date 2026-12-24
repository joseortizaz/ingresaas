# Migración de datos de Lovable Cloud al Supabase propio (S5, ADR-012)

Estos scripts pasan los datos de la app (cuentas con su contraseña y su 2FA, las 45 tablas y los
archivos) de la exportación de Lovable Cloud al proyecto Supabase **propio**.

**Los ejecutas tú.** Claude Code no los ejecuta con datos reales (datos SENSIBLES,
`pii-and-sensitive-data.md`). Los scripts **nunca imprimen filas ni valores**: solo nombres de tablas,
números, códigos HTTP y códigos SQLSTATE. Puedes compartir su salida tal cual.

Se ensayaron de principio a fin con datos sintéticos: `ensayo/ensayo.sh`, que también se ejecuta en el CI.

## Qué necesitas

- **Docker Desktop** abierto (los scripts usan `pg_restore` y `psql` dentro de un contenedor) y Node 20 o superior.
- La **exportación de Lovable Cloud**: *More → Database → Manage → Settings → Export project data → Export data →
  Database → Export*. Lovable te avisa por correo; descárgala desde *More → Storage*. Es un archivo `.backup`.
  Se puede pedir una cada 24 horas.
- Los **archivos de los buckets**, descargados desde *More → Storage* (sobre todo `tenant-assets`: logos y firmas).
- El **proyecto Supabase propio de producción**, todavía sin tráfico, con su:
  - cadena de conexión: *Connect → Session pooler* (IPv4), con la contraseña de la base de datos;
  - URL del proyecto, clave publicable (anon) y clave secreta (service_role): *Project Settings → API keys*.

> **Dónde guardar los datos reales.** El `.backup` y los archivos descargados contienen datos reales:
> guárdalos en una carpeta cifrada (por ejemplo, en el contenedor VeraCrypt) y **nunca dentro del repositorio**.
> No pegues en el chat ninguna contraseña, clave ni cadena de conexión.

## Pasos

Todo se ejecuta desde la raíz del repositorio, en PowerShell. Las variables de entorno duran lo que la ventana.

```powershell
# 0. Variables del proyecto PROPIO (no las compartas)
$env:DESTINO_DB_URL = "postgresql://postgres.<ref>:<contraseña>@aws-0-<región>.pooler.supabase.com:5432/postgres"
$env:DESTINO_URL = "https://<ref>.supabase.co"
$env:DESTINO_ANON_KEY = "<clave publicable o anon>"
$env:DESTINO_SERVICE_ROLE_KEY = "<clave secreta o service_role>"

# 1. Esquema en el proyecto propio (las migraciones de infra/; solo la primera vez)
supabase db push --workdir infra --db-url $env:DESTINO_DB_URL

# 2. Conteos del ORIGEN: ejecuta infra/migracion/conteos.sql en el editor SQL de Lovable Cloud
#    y guarda el resultado como CSV (columnas tabla,filas) junto al .backup, p. ej. conteos-origen.csv.

# 3. ¿Qué trae la exportación? (solo lee el índice, no los datos)
node infra/migracion/inspeccionar.mjs V:\migracion\lovable.backup

# 4. Carga (una sola transacción; si falla, el destino queda como estaba)
node infra/migracion/cargar.mjs V:\migracion\lovable.backup

# 5. Archivos de cada bucket (la carpeta cuyo contenido es la raíz del bucket)
node infra/migracion/subir-archivos.mjs V:\migracion\storage\tenant-assets tenant-assets

# 6. Comparación de conteos
node infra/migracion/contar.mjs --comparar=V:\migracion\conteos-origen.csv

# 7. Tu cuenta real: contraseña de siempre y, si la tienes, la 2FA
node infra/migracion/probar-acceso.mjs
```

Comparte conmigo la salida de los pasos 3 a 7: solo contiene nombres de tablas, números y códigos.

## Qué se carga y qué no

| Se carga | No se carga |
|---|---|
| `auth.users` (con el hash de la contraseña), `auth.identities`, `auth.mfa_factors` (la 2FA sigue valiendo) | Sesiones abiertas: todos vuelven a iniciar sesión una vez |
| Las tablas de `public` y el valor de sus secuencias | **Por defecto (ADR-012):** `api_keys`, `webhook_endpoints`, `webhook_deliveries` (se regeneran) y `tenant_certificados_digitales` (e-CF, fuera de la réplica). Para cargarlas: `--incluir=api_keys,webhook_endpoints` |
| Los archivos que subas con `subir-archivos.mjs` | Trabajos de `cron`, `vault`, colas de correo: los crean las migraciones y la configuración de S6 |

- La carga desactiva los disparadores durante la transacción (`session_replication_role = replica`): no se crean
  empresas duplicadas ni se envían correos. Al terminar, todo vuelve a funcionar con normalidad.
- Antes de cargar se vacían las tablas de `public` del destino (las migraciones siembran algunas filas, como la escala ISR).
- Si el destino ya tiene empresas o cuentas, `cargar.mjs` se niega. Para repetir un ensayo: `--vaciar`
  (**borra todo lo del destino**; nunca con la app propia ya en uso).

## Si algo falla

`cargar.mjs` indica en qué tabla se detuvo y el código SQLSTATE. El destino no cambia.

| Código | Qué suele significar |
|---|---|
| `42501` | Sin permiso: la cadena de conexión no es la del usuario `postgres` del proyecto |
| `42703` / `42P01` | Columna o tabla que no existe en el destino: el esquema no está al día (repite el paso 1) o la versión de `auth` difiere |
| `23505` | Fila duplicada: el destino no estaba vacío |
| `23503` / `23514` | Restricción de clave foránea o de comprobación |
| `08001` / `08006` | No se pudo conectar: revisa la cadena de conexión (usa el *Session pooler*) |
| `HTTP 502/503` en `subir-archivos` | Storage no disponible en ese momento: el script reintenta; si persiste, vuelve a ejecutarlo (es idempotente) |

**Reversión:** Lovable Cloud no se toca en ningún momento. Para empezar de nuevo, `cargar.mjs … --vaciar`
o crea otra vez el proyecto propio.

## Comprobación del corte (S6)

`node infra/migracion/humo-corte.mjs [https://ingresaas.net]` (con `DESTINO_URL` opcional): dice si el dominio lo
sirve el sistema propio o Lovable y comprueba sus rutas, sin iniciar sesión. Guía completa: `docs/migration/22-guia-corte.md`.

## Ensayo con datos sintéticos (desarrollo)

```bash
FIXTURES_PW=<contraseña sintética> bash infra/migracion/ensayo/ensayo.sh
```

Levanta Supabase local (`infra/`) con los fixtures sintéticos y añade una cuenta con 2FA, un archivo, una clave
de API y un webhook. Después:
1. exporta con el formato de Lovable (`pg_dump -Fc -Z zstd`) y cuenta el origen;
2. reinicia la base solo con las migraciones;
3. ejecuta inspeccionar → cargar → subir-archivos → contar → acceso;
4. provoca un fallo a mitad de carga (se revierte y no muestra datos) y repite con `--vaciar --incluir`.
