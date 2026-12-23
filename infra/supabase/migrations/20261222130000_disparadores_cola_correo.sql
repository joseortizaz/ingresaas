-- S4: disparadores que despiertan el procesador de la cola de correo (U-030).
-- En producción los crea la plataforma de Lovable sobre las tablas de pgmq; no están en el volcado de public
-- ni en las migraciones del repo. Definición exacta confirmada por el usuario el 2026-12-22 (consulta de
-- estructura en Lovable Cloud). Sin ellos, email_queue_wake() nunca se ejecuta y la cola no se procesa.

DROP TRIGGER IF EXISTS email_queue_wake_auth ON pgmq.q_auth_emails;
CREATE TRIGGER email_queue_wake_auth
  AFTER INSERT ON pgmq.q_auth_emails
  FOR EACH STATEMENT EXECUTE FUNCTION public.email_queue_wake();

DROP TRIGGER IF EXISTS email_queue_wake_transactional ON pgmq.q_transactional_emails;
CREATE TRIGGER email_queue_wake_transactional
  AFTER INSERT ON pgmq.q_transactional_emails
  FOR EACH STATEMENT EXECUTE FUNCTION public.email_queue_wake();
