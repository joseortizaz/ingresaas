-- D2 (U-021): el super admin no lee datos de negocio de las empresas; ve totales por empresa y la plataforma.
-- Todo se deshace (ROLLBACK).
\set ON_ERROR_STOP 1
BEGIN;
CREATE OR REPLACE FUNCTION pg_temp.como(uid text) RETURNS void LANGUAGE plpgsql AS $f$
BEGIN PERFORM set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated', 'aal', 'aal1')::text, true); EXECUTE 'SET LOCAL ROLE authenticated'; END $f$;
CREATE TEMP TABLE _r (n int, caso text, esperado text, resultado text);
GRANT ALL ON _r TO authenticated;

DO $$
DECLARE
  SUPER text := 'c0000000-0000-4000-8000-000000000001';
  alfa uuid := (SELECT tenant_id FROM public.profiles WHERE id = 'a0000000-0000-4000-8000-000000000001');
  propio uuid := (SELECT tenant_id FROM public.profiles WHERE id = 'c0000000-0000-4000-8000-000000000001');
  real_facturas bigint; real_total numeric; res text;
BEGIN
  SELECT count(*), sum(total) INTO real_facturas, real_total FROM public.facturas WHERE tenant_id = alfa;
  PERFORM pg_temp.como(SUPER);

  -- 1-5. sin lectura de datos de negocio de otras empresas
  INSERT INTO _r VALUES (1, 'facturas de otras empresas', 'n=0', (SELECT 'n=' || count(*) FROM public.facturas WHERE tenant_id <> propio));
  INSERT INTO _r VALUES (2, 'cobros de otras empresas', 'n=0', (SELECT 'n=' || count(*) FROM public.cobros WHERE tenant_id <> propio));
  INSERT INTO _r VALUES (3, 'clientes de otras empresas', 'n=0', (SELECT 'n=' || count(*) FROM public.clientes WHERE tenant_id <> propio));
  INSERT INTO _r VALUES (4, 'asientos de otras empresas', 'n=0', (SELECT 'n=' || count(*) FROM public.asientos_contables WHERE tenant_id <> propio));
  INSERT INTO _r VALUES (5, 'líneas de asiento de otras empresas', 'n=0', (SELECT 'n=' || count(*) FROM public.asiento_lineas WHERE tenant_id <> propio));

  -- 6-7. auditoría: solo eventos de plataforma
  SELECT format('plataforma %s, negocio %s',
      (SELECT count(*) > 0 FROM public.logs_auditoria WHERE accion = 'registro_empresa' AND tenant_id <> propio)::text,
      (SELECT count(*) FROM public.logs_auditoria WHERE tenant_id <> propio
         AND accion NOT IN ('registro_empresa', 'empresa_eliminada', 'miembro_agregado', 'solicitar_plan')))
    INTO res;
  INSERT INTO _r VALUES (6, 'auditoría de otras empresas', 'plataforma true, negocio 0', res);

  -- 7. totales por empresa con la función
  SELECT format('facturas %s, total %s', (r.facturas = real_facturas)::text, (r.total = real_total)::text)
    INTO res FROM public.resumen_empresas_superadmin() r WHERE r.tenant_id = alfa;
  INSERT INTO _r VALUES (7, 'resumen por empresa', 'facturas true, total true', res);

  -- 8. sigue administrando la plataforma: empresas, perfiles y suscripciones de todas
  SELECT format('empresas %s, perfiles %s, suscripciones %s',
      (SELECT count(*) > 1 FROM public.tenants)::text,
      (SELECT count(DISTINCT tenant_id) > 1 FROM public.profiles)::text,
      (SELECT count(DISTINCT tenant_id) > 1 FROM public.suscripciones)::text) INTO res;
  INSERT INTO _r VALUES (8, 'datos de plataforma', 'empresas true, perfiles true, suscripciones true', res);
  EXECUTE 'RESET ROLE';

  -- 9. un administrador de empresa no puede pedir el resumen
  PERFORM pg_temp.como('a0000000-0000-4000-8000-000000000001');
  BEGIN PERFORM public.resumen_empresas_superadmin(); res := 'PERMITIDO';
  EXCEPTION WHEN OTHERS THEN res := left(SQLERRM, 60); END;
  INSERT INTO _r VALUES (9, 'administrador de empresa pide el resumen', 'Sin permiso', res);
  -- 10. y su empresa sigue viendo sus facturas
  INSERT INTO _r VALUES (10, 'el administrador ve sus facturas', 'true',
    ((SELECT count(*) FROM public.facturas) = real_facturas)::text);
  EXECUTE 'RESET ROLE';
END $$;

SELECT n, caso, esperado, resultado,
  CASE WHEN position(lower(esperado) in lower(coalesce(resultado, ''))) > 0 THEN 'OK' ELSE 'FALLA' END AS veredicto
FROM _r ORDER BY n;
ROLLBACK;
