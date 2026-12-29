-- C2d: el generador de facturas recurrentes emite de verdad (B-031). Todo se deshace (ROLLBACK).
\set ON_ERROR_STOP 1
BEGIN;
CREATE OR REPLACE FUNCTION pg_temp.como(uid text) RETURNS void LANGUAGE plpgsql AS $f$
BEGIN PERFORM set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated', 'aal', 'aal1')::text, true); EXECUTE 'SET LOCAL ROLE authenticated'; END $f$;
CREATE TEMP TABLE _r (n int, caso text, esperado text, resultado text);
GRANT ALL ON _r TO authenticated;

DO $$
DECLARE
  ADMIN text := 'a0000000-0000-4000-8000-000000000001';
  t uuid := (SELECT tenant_id FROM public.profiles WHERE id = 'a0000000-0000-4000-8000-000000000001');
  otro uuid; cli uuid; cli_otro uuid;
  mensual uuid; cuotas uuid; agotada uuid; ajena uuid; vacia uuid;
  n int; res text; f record; facturas0 int;
BEGIN
  SELECT tenant_id INTO otro FROM public.clientes WHERE tenant_id <> t ORDER BY created_at LIMIT 1;
  SELECT id INTO cli FROM public.clientes WHERE tenant_id = t ORDER BY created_at LIMIT 1;
  SELECT id INTO cli_otro FROM public.clientes WHERE tenant_id = otro ORDER BY created_at LIMIT 1;
  UPDATE public.facturas_recurrentes SET activo = false;  -- solo cuentan las plantillas de la prueba
  UPDATE public.ncf_secuencias SET secuencia_hasta = secuencia_actual + 1000, fecha_vencimiento = NULL WHERE tenant_id IN (t, otro);
  -- B15 agotada para la plantilla que debe fallar
  UPDATE public.ncf_secuencias SET secuencia_hasta = secuencia_actual WHERE tenant_id = t AND tipo = 'B15';

  -- mensual de contado, 3 meses atrasada
  INSERT INTO public.facturas_recurrentes (tenant_id, nombre, cliente_id, tipo_ncf, condicion_pago, frecuencia, proxima_emision, created_by)
    VALUES (t, '[SINT] C2d mensual', cli, 'B02', 'contado', 'mensual', current_date - 95, ADMIN::uuid) RETURNING id INTO mensual;
  INSERT INTO public.factura_recurrente_lineas (tenant_id, recurrente_id, descripcion, cantidad, precio, tasa_itbis)
    VALUES (t, mensual, '[SINT] servicio', 2, 500, 18);
  -- crédito en 3 cuotas, vence hoy
  INSERT INTO public.facturas_recurrentes (tenant_id, nombre, cliente_id, tipo_ncf, condicion_pago, frecuencia, proxima_emision, num_cuotas)
    VALUES (t, '[SINT] C2d cuotas', cli, 'B01', 'credito', 'mensual', current_date, 3) RETURNING id INTO cuotas;
  INSERT INTO public.factura_recurrente_lineas (tenant_id, recurrente_id, descripcion, cantidad, precio, tasa_itbis)
    VALUES (t, cuotas, '[SINT] cuota', 1, 1000, 0);
  -- secuencia agotada: falla, guarda el error y no avanza
  INSERT INTO public.facturas_recurrentes (tenant_id, nombre, cliente_id, tipo_ncf, condicion_pago, frecuencia, proxima_emision)
    VALUES (t, '[SINT] C2d agotada', cli, 'B15', 'contado', 'mensual', current_date) RETURNING id INTO agotada;
  INSERT INTO public.factura_recurrente_lineas (tenant_id, recurrente_id, descripcion, cantidad, precio, tasa_itbis)
    VALUES (t, agotada, '[SINT] x', 1, 100, 18);
  -- sin líneas
  INSERT INTO public.facturas_recurrentes (tenant_id, nombre, cliente_id, tipo_ncf, condicion_pago, frecuencia, proxima_emision)
    VALUES (t, '[SINT] C2d vacía', cli, 'B02', 'contado', 'mensual', current_date) RETURNING id INTO vacia;
  -- de otra empresa: el botón de Alfa no la toca
  INSERT INTO public.facturas_recurrentes (tenant_id, nombre, cliente_id, tipo_ncf, condicion_pago, frecuencia, proxima_emision)
    VALUES (otro, '[SINT] C2d ajena', cli_otro, 'B02', 'contado', 'mensual', current_date) RETURNING id INTO ajena;
  INSERT INTO public.factura_recurrente_lineas (tenant_id, recurrente_id, descripcion, cantidad, precio, tasa_itbis)
    VALUES (otro, ajena, '[SINT] x', 1, 100, 18);

  SELECT count(*) INTO facturas0 FROM public.facturas;
  PERFORM pg_temp.como(ADMIN);
  n := public.generar_facturas_recurrentes();
  EXECUTE 'RESET ROLE';
  INSERT INTO _r VALUES (1, 'botón de Alfa: facturas emitidas', '2', n::text);

  SELECT fa.tipo_ncf, fa.condicion_pago, fa.estado, fa.total, fa.fecha = current_date AS hoy, fa.created_by::text = ADMIN AS autor,
         r.proxima_emision > current_date AND r.proxima_emision <= current_date + 31 AS salto, r.ultimo_error
    INTO f FROM public.facturas_recurrentes r JOIN public.facturas fa ON fa.id = r.ultima_factura_id WHERE r.id = mensual;
  INSERT INTO _r VALUES (2, 'mensual atrasada: una factura de hoy y salta al próximo periodo', 'B02 contado pagada 1180.00 hoy autor salto',
    format('%s %s %s %s%s%s%s', f.tipo_ncf, f.condicion_pago, f.estado, f.total, CASE WHEN f.hoy THEN ' hoy' END, CASE WHEN f.autor THEN ' autor' END, CASE WHEN f.salto THEN ' salto' END));
  INSERT INTO _r VALUES (3, 'mensual: facturas de esa plantilla', '1',
    (SELECT count(*) FROM public.logs_auditoria WHERE accion = 'emitir_factura_recurrente' AND detalles->>'recurrente_id' = mensual::text)::text);

  SELECT string_agg(c.monto::text, ' + ' ORDER BY c.numero_cuota) || ' = ' || sum(c.monto) || ', asiento ' || (fa.asiento_id IS NOT NULL) || ', vence ' || (fa.fecha_vencimiento - current_date > 85)
    INTO res FROM public.facturas_recurrentes r JOIN public.facturas fa ON fa.id = r.ultima_factura_id
    JOIN public.factura_cuotas c ON c.factura_id = fa.id WHERE r.id = cuotas GROUP BY fa.asiento_id, fa.fecha_vencimiento;
  INSERT INTO _r VALUES (4, 'crédito en 3 cuotas', '333.33 + 333.33 + 333.34 = 1000.00, asiento true, vence true', res);

  SELECT format('%s; avanzó %s', ultimo_error, (proxima_emision > current_date)::text) INTO res FROM public.facturas_recurrentes WHERE id = agotada;
  INSERT INTO _r VALUES (5, 'secuencia agotada: guarda el error y no avanza', 'agotada', res);
  INSERT INTO _r VALUES (6, 'secuencia agotada: no avanza', 'avanzó false', res);
  SELECT ultimo_error INTO res FROM public.facturas_recurrentes WHERE id = vacia;
  INSERT INTO _r VALUES (7, 'plantilla sin líneas', 'no tiene líneas', res);
  SELECT format('última %s, próxima hoy %s', coalesce(ultima_emision::text, 'ninguna'), (proxima_emision = current_date)::text) INTO res FROM public.facturas_recurrentes WHERE id = ajena;
  INSERT INTO _r VALUES (8, 'plantilla de otra empresa no se toca desde Alfa', 'última ninguna, próxima hoy true', res);

  -- 9. segunda ejecución el mismo día: no emite de nuevo
  PERFORM pg_temp.como(ADMIN);
  n := public.generar_facturas_recurrentes();
  EXECUTE 'RESET ROLE';
  INSERT INTO _r VALUES (9, 'segunda ejecución el mismo día', '0', n::text);

  -- 10. el trabajo programado (sin usuario) emite la de la otra empresa
  PERFORM set_config('request.jwt.claims', '', true);
  n := public.generar_facturas_recurrentes();
  INSERT INTO _r VALUES (10, 'cron: emite las pendientes de todas las empresas', '1 ajena', n || CASE WHEN (SELECT ultima_emision FROM public.facturas_recurrentes WHERE id = ajena) = current_date THEN ' ajena' ELSE '' END);
  INSERT INTO _r VALUES (11, 'facturas nuevas en total', '3', ((SELECT count(*) FROM public.facturas) - facturas0)::text);
END $$;

SELECT n, caso, esperado, resultado,
  CASE WHEN position(lower(esperado) in lower(coalesce(resultado, ''))) > 0 THEN 'OK' ELSE 'FALLA' END AS veredicto
FROM _r ORDER BY n;
SELECT jobname, schedule FROM cron.job WHERE jobname = 'emitir-facturas-recurrentes';
ROLLBACK;
