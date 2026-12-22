-- S2 (complemento): trabajo pg_cron despachar-webhooks (F-049), que faltaba en la migración base.
-- Lista viva de pg_cron confirmada por el usuario el 2026-12-22 (U-005): marcar-cuotas-vencidas (5 4 * * *)
-- y despachar-webhooks (* * * * *). process-email-queue no figura porque lo crean y quitan
-- email_queue_wake/email_queue_dispatch según haya correo pendiente.
--
-- En producción, despachar-webhooks llama cada minuto a POST https://ingresaas.net/api/public/v1/deliver con el
-- header x-dispatch-secret (= WEBHOOK_DISPATCH_SECRET del Worker) leído del vault. El comando original no está en
-- el repo (sus nombres de secreto se desconocen); se recrea con secretos por entorno:
--   webhook_dispatch_url    URL del endpoint de despacho del Worker de ese entorno
--   webhook_dispatch_secret mismo valor que WEBHOOK_DISPATCH_SECRET del Worker de ese entorno
-- Sin URL configurada no envía nada.

DO $$
BEGIN
  PERFORM cron.unschedule(jobid) FROM cron.job WHERE jobname = 'despachar-webhooks';
END $$;

SELECT cron.schedule('despachar-webhooks', '* * * * *', $cron$
  SELECT net.http_post(
    url := (SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name = 'webhook_dispatch_url'),
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-dispatch-secret', (SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name = 'webhook_dispatch_secret')
    ),
    body := '{}'::jsonb
  )
  WHERE EXISTS (SELECT 1 FROM vault.decrypted_secrets WHERE name = 'webhook_dispatch_url');
$cron$);
