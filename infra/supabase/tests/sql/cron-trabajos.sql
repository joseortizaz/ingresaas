-- Trabajos de pg_cron esperados (lista viva confirmada por el usuario el 2026-12-22, U-005).
SELECT jobname, schedule, active FROM cron.job ORDER BY jobname;
