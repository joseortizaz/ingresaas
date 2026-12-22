# Contrato F-049 — Despacho de webhooks salientes

Módulo M09 · Prioridad P3 · `POST /api/public/v1/_deliver`, pg_cron `despachar-webhooks`, disparadores `fn_wh_*`, `emit_webhook`.
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Comportamiento esperado
1. **Eventos:** `cliente.created/updated`, `factura.created/updated/paid`, `cobro.created/updated` → una fila en `webhook_deliveries` por endpoint activo suscrito al evento o a `*` [V] (3 entregas al crear una factura, V07).
2. **Despacho:** pg_cron cada minuto llama a `_deliver` (`pg_net`) con `WEBHOOK_DISPATCH_SECRET` (comparación de tiempo constante) → procesa 20 eventos por llamada → POST a la URL con la firma `x-ba-signature: sha256=<hmac(cuerpo, secreto)>` [C].
3. Reintentos con espera exponencial (~60, 120, 240, 480, 960 s), hasta 5 intentos; éxito = 2xx; `delivery_id` para idempotencia (según `API.md`) [C].

## Incertidumbres
- U-005: el trabajo de pg_cron `despachar-webhooks` y el secreto del vault viven en producción; el SQL de activación de Academia (`supabase/manual/`) no se leyó por decisión del usuario.

## Verificación
- En local: endpoint sintético, más un servidor HTTP local de prueba para recibir y verificar la firma [U].
