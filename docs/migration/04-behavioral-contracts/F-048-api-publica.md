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

## Verificación R4 (2026-12-23)
- [V] Sin token o con token inválido → 401 (`unauthorized` / `invalid_token`); `OPTIONS` → 204 (CORS).
- [V] Con una clave válida: `GET /me` 200 (`{ tenant }`); clientes `POST` 201, `PATCH` 200, `GET` 200; `GET /facturas` y `/facturas/{id}` 200; `POST /cobros` 201 (actualiza `monto_pagado`); `GET /cobros` 200; un cliente de otra empresa → 404.
- [V] **`POST /facturas` falla siempre** (B-067): con `tipo_ncf: "b02"`, el valor documentado en `API.md` y el único que acepta la validación, la RPC responde 400 "invalid input value for enum tipo_ncf" (el enum es `B02`); con `"B02"` lo rechaza la validación (400).
- Suite `e2e/r4-planes-api.mjs`: **11/11 con la construcción propia y con la de Lovable** (local, entorno reiniciado) y 5/5 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r4-resultado.txt`.

## Cambio aprobado B-067 (slice M3, 2026-12-26)
- `POST /facturas` **funciona**: `tipo_ncf` acepta `b01`, `b02` y `b15` en minúsculas (como documenta `API.md`) o en mayúsculas y se convierte al enum de la base. `b14` se retira (no existe en la base; la pantalla tampoco lo ofrece) y responde 400. Verificado en R4: factura creada (201, NCF `B02…`), leída y cobrada por la API.

## Cambio aprobado C1a (2026-12-26)
- **B-074:** la API pública aplica por fin su límite de **120 peticiones por minuto y empresa** (429 `rate_limited` al superarlo). Antes no había límite porque la función de la base no existía.

## Cambio aprobado C2a (2026-12-28, ADR-018)
- `POST /cobros` aplica las mismas validaciones y la misma cuenta según el método que la app.

## Cambio aprobado C5a (2026-12-29)
- **B-010:** la validación usa `zod` 4. Las respuestas 400 `validation` siguen llevando en `message` la lista de problemas, pero con los textos de zod 4 (p. ej. «Invalid input: expected string, received number» en lugar de «Expected string, received number»). Los campos, los códigos HTTP y el resto del contrato no cambian.

## Cambio aprobado D1 (2026-12-30, U-023)
- El **ITBIS se calcula después del descuento**: el descuento se reparte entre las líneas en proporción a su importe y cada línea guarda su ITBIS ya descontado (la suma de las líneas coincide con el del documento). Ejemplo: 1 000 al 18 % con 10 % de descuento → ITBIS 162, total 1 062 (antes 180 y 1 080). Sin descuento no cambia nada. Los documentos ya emitidos no se recalculan (decisión del usuario).
- `POST /facturas` aplica el mismo cálculo (`crear_factura_api`).
