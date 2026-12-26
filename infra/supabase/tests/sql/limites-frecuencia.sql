-- Límites de frecuencia (C1a). Todo se deshace (ROLLBACK).
\set ON_ERROR_STOP 1
BEGIN;
SET LOCAL role service_role;
-- límite 3 por ventana: tres permitidas y la cuarta rechazada; otra clave tiene su propio contador
SELECT n, public.consumir_limite('prueba:a', 3, 3600) AS permitido FROM generate_series(1, 4) n;
SELECT public.consumir_limite('prueba:b', 3, 3600) AS otra_clave_permitida;
SELECT public.check_api_rate_limit('a0000000-0000-4000-8000-000000000999', 1, 60) AS api_1, public.check_api_rate_limit('a0000000-0000-4000-8000-000000000999', 1, 60) AS api_2;
RESET role;
-- quién puede llamarlas
SELECT r.rol, has_function_privilege(r.rol, 'public.consumir_limite(text, integer, integer)', 'EXECUTE') AS consumir_limite,
       has_function_privilege(r.rol, 'public.check_api_rate_limit(uuid, integer, integer)', 'EXECUTE') AS check_api_rate_limit,
       has_table_privilege(r.rol, 'public.limites_frecuencia', 'SELECT') AS lee_tabla
FROM (VALUES ('anon'), ('authenticated'), ('service_role')) r(rol) ORDER BY 1;
ROLLBACK;
