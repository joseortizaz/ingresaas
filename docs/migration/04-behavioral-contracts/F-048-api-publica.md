# Contrato F-048 — API pública v1

Módulo M09 · Prioridad P3 · Rutas `/api/public/v1/*` · Fuente: `src/routes/api/public/v1/*`, `api-auth.server.ts`, `API.md`.
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Autenticación
- `Authorization: Bearer <api key>` → `verify_api_key` (por hash) → empresa de la key. Sin key: 401 'Missing Bearer token'; key inválida o revocada: 401 [C].
- **Límite de peticiones inexistente en producción** (la función `check_api_rate_limit` no existe; el código deja pasar el error) [C] (B-006).

## Endpoints
| Método y ruta | Comportamiento |
|---|---|
| `GET /me` | datos de la empresa [C] |
| `GET /clientes` (paginado), `POST /clientes` | listar y crear clientes de la empresa [C] |
| `GET /clientes/{id}`, `PATCH /clientes/{id}` | leer y editar [C] |
| `GET /facturas` (paginado), `POST /facturas` | listar; crear con `crear_factura_api` (misma lógica que F-013) [C] |
| `GET /facturas/{id}` | leer [C] |
| `GET /cobros` (paginado), `POST /cobros` | listar; registrar con `registrar_cobro_api` [C] |
- Respuestas JSON con `jsonOk`/`jsonError` y CORS [C].

## Verificación
- En local con una key sintética: cada endpoint, una key de otra empresa y una key revocada [U] (no ejecutado aún).
