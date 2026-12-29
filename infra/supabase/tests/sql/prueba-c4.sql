-- C4: cliente de otra empresa en crear_factura (B-076) y solicitud de planes (B-055).
-- Todo se deshace (ROLLBACK).
\set ON_ERROR_STOP 1
BEGIN;
CREATE OR REPLACE FUNCTION pg_temp.como(uid text) RETURNS void LANGUAGE plpgsql AS $f$
BEGIN PERFORM set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated', 'aal', 'aal1')::text, true); EXECUTE 'SET LOCAL ROLE authenticated'; END $f$;
CREATE TEMP TABLE _r (n int, caso text, esperado text, resultado text);
GRANT ALL ON _r TO authenticated;

DO $$
DECLARE
  ADMIN text := 'a0000000-0000-4000-8000-000000000001';
  CONTADOR text := 'a0000000-0000-4000-8000-000000000002';
  ADMIN_BETA text := 'b0000000-0000-4000-8000-000000000001';
  SUPER text := 'c0000000-0000-4000-8000-000000000001';
  t uuid := (SELECT tenant_id FROM public.profiles WHERE id = 'a0000000-0000-4000-8000-000000000001');
  res text; sid uuid; fid uuid;
BEGIN
  -- 1-2. B-076: crear_factura con un cliente de Beta y con uno propio
  PERFORM pg_temp.como(ADMIN);
  BEGIN
    PERFORM public.crear_factura('b2000000-0000-4000-8000-000000000001', 'B02', 'contado', current_date, 'monto', 0,
      '[{"descripcion":"[SINT] c4","cantidad":1,"precio":10,"tasa_itbis":0}]', NULL);
    res := 'PERMITIDO';
  EXCEPTION WHEN OTHERS THEN res := left(SQLERRM, 60); END;
  INSERT INTO _r VALUES (1, 'factura con cliente de otra empresa', 'Cliente no encontrado', res);
  BEGIN
    fid := public.crear_factura('a2000000-0000-4000-8000-000000000001', 'B02', 'contado', current_date, 'monto', 0,
      '[{"descripcion":"[SINT] c4","cantidad":1,"precio":10,"tasa_itbis":0}]', NULL);
    res := format('creada %s', (fid IS NOT NULL)::text);
  EXCEPTION WHEN OTHERS THEN res := left(SQLERRM, 60); END;
  INSERT INTO _r VALUES (2, 'factura con cliente propio', 'creada true', res);

  -- 3-4. B-055: solicitar un plan (Alfa tiene la suya activa): precios del servidor, estado pendiente
  sid := public.solicitar_plan('corporativo', true);
  SELECT format('%s %s, nómina %s, total %s, límite %s', plan, estado, nomina_estado, precio_total, limite_facturacion_mensual)
    INTO res FROM public.suscripciones WHERE id = sid;
  INSERT INTO _r VALUES (3, 'solicitar corporativo con nómina', 'corporativo pendiente, nómina pendiente, total 6090, límite 4500000', res);
  BEGIN PERFORM public.solicitar_plan('mipyme', false); res := 'PERMITIDO';
  EXCEPTION WHEN OTHERS THEN res := left(SQLERRM, 60); END;
  INSERT INTO _r VALUES (4, 'segunda solicitud con una pendiente', 'solicitud pendiente', res);

  -- 5. el administrador ya no inserta directamente (podía crearla activa y con cualquier precio)
  BEGIN
    INSERT INTO public.suscripciones (tenant_id, plan, estado, precio_plan, precio_total)
      VALUES (t, 'corporativo', 'activa', 1, 1);
    res := 'PERMITIDO';
  EXCEPTION WHEN OTHERS THEN res := left(SQLERRM, 60); END;
  INSERT INTO _r VALUES (5, 'insertar una suscripción activa a mano', 'row-level security', res);

  -- 6. otro rol no solicita
  EXECUTE 'RESET ROLE';
  PERFORM pg_temp.como(CONTADOR);
  BEGIN PERFORM public.solicitar_plan('emprendedor', false); res := 'PERMITIDO';
  EXCEPTION WHEN OTHERS THEN res := left(SQLERRM, 60); END;
  INSERT INTO _r VALUES (6, 'contador solicita un plan', 'Solo los administradores', res);

  -- 7. Beta ya tiene una pendiente (fixture)
  EXECUTE 'RESET ROLE';
  PERFORM pg_temp.como(ADMIN_BETA);
  BEGIN PERFORM public.solicitar_plan('mipyme', false); res := 'PERMITIDO';
  EXCEPTION WHEN OTHERS THEN res := left(SQLERRM, 60); END;
  INSERT INTO _r VALUES (7, 'Beta con solicitud pendiente', 'solicitud pendiente', res);

  -- 8. el super admin sigue activando
  EXECUTE 'RESET ROLE';
  PERFORM pg_temp.como(SUPER);
  UPDATE public.suscripciones SET estado = 'activa', fecha_inicio = current_date WHERE id = sid;
  EXECUTE 'RESET ROLE';
  INSERT INTO _r VALUES (8, 'super admin activa la solicitud', 'activa', (SELECT estado::text FROM public.suscripciones WHERE id = sid));

  -- 9. índice: no puede haber dos pendientes de la misma empresa
  BEGIN
    INSERT INTO public.suscripciones (tenant_id, plan, estado)
      SELECT tenant_id, 'mipyme', 'pendiente' FROM public.suscripciones WHERE estado = 'pendiente' LIMIT 1;
    res := 'PERMITIDO';
  EXCEPTION WHEN OTHERS THEN res := left(SQLERRM, 120); END;
  INSERT INTO _r VALUES (9, 'dos pendientes de una empresa (como postgres)', 'uq_suscripciones_pendiente_tenant', res);

  -- 10. anon no puede llamar a la RPC
  INSERT INTO _r VALUES (10, 'anon ejecuta solicitar_plan', 'false',
    has_function_privilege('anon', 'public.solicitar_plan(public.plan_codigo, boolean)', 'EXECUTE')::text);
END $$;

SELECT n, caso, esperado, resultado,
  CASE WHEN position(lower(esperado) in lower(coalesce(resultado, ''))) > 0 THEN 'OK' ELSE 'FALLA' END AS veredicto
FROM _r ORDER BY n;
ROLLBACK;
