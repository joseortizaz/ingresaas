-- Disparadores de la cola de correo (definición confirmada en producción, U-030).
SELECT tgname, tgrelid::regclass AS tabla, pg_get_triggerdef(oid) AS definicion
FROM pg_trigger WHERE tgfoid = 'public.email_queue_wake'::regproc ORDER BY tgname;
