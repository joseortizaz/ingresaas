-- C2c: convertir cotizaciones (B-029) y tope y vencimiento de las secuencias NCF (B-054). Todo se deshace (ROLLBACK).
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
  otro uuid;
  cli uuid; prod uuid; prod_ajeno uuid; cot uuid; fac uuid; res text; f record;
BEGIN
  SELECT id INTO otro FROM public.tenants WHERE id <> t ORDER BY created_at LIMIT 1;
  SELECT id INTO cli FROM public.clientes WHERE tenant_id = t ORDER BY created_at LIMIT 1;
  INSERT INTO public.productos (tenant_id, nombre, precio, tasa_itbis, stock, controla_inventario, activo)
    VALUES (t, '[SINT] C2c producto', 100, 18, 10, true, true) RETURNING id INTO prod;
  INSERT INTO public.productos (tenant_id, nombre, precio, tasa_itbis, stock, controla_inventario, activo)
    VALUES (otro, '[SINT] C2c ajeno', 100, 18, 10, true, true) RETURNING id INTO prod_ajeno;
  -- secuencias de la prueba: B01 holgada, B02 en el tope, B15 vencida ayer
  UPDATE public.ncf_secuencias SET secuencia_hasta = secuencia_actual + 1000, fecha_vencimiento = NULL WHERE tenant_id = t AND tipo = 'B01';
  UPDATE public.ncf_secuencias SET secuencia_hasta = secuencia_actual, fecha_vencimiento = NULL WHERE tenant_id = t AND tipo = 'B02';
  UPDATE public.ncf_secuencias SET secuencia_hasta = secuencia_actual + 1000, fecha_vencimiento = current_date - 1 WHERE tenant_id = t AND tipo = 'B15';

  PERFORM pg_temp.como(ADMIN);
  -- 1. la cotización guarda el producto de la línea
  cot := public.crear_cotizacion(cli, current_date, 30, 'monto', 0, NULL,
    jsonb_build_array(jsonb_build_object('producto_id', prod, 'descripcion', '[SINT] línea', 'cantidad', 3, 'precio', 100, 'tasa_itbis', 18)));
  INSERT INTO _r VALUES (1, 'cotización guarda el producto', 'con producto',
    CASE WHEN (SELECT producto_id FROM public.cotizacion_lineas WHERE cotizacion_id = cot) = prod THEN 'con producto' ELSE 'sin producto' END);

  -- 2. producto de otra empresa
  BEGIN
    PERFORM public.crear_cotizacion(cli, current_date, 30, 'monto', 0, NULL,
      jsonb_build_array(jsonb_build_object('producto_id', prod_ajeno, 'descripcion', 'x', 'cantidad', 1, 'precio', 1, 'tasa_itbis', 0)));
    res := 'PERMITIDO';
  EXCEPTION WHEN OTHERS THEN res := left(SQLERRM, 70); END;
  INSERT INTO _r VALUES (2, 'cotización con producto de otra empresa', 'Producto no encontrado', res);

  -- 3. una cotización en borrador no se factura
  BEGIN PERFORM public.convertir_cotizacion_a_factura(cot, 'B01', 'credito', NULL); res := 'PERMITIDO';
  EXCEPTION WHEN OTHERS THEN res := left(SQLERRM, 70); END;
  INSERT INTO _r VALUES (3, 'facturar cotización en borrador', 'enviadas o aprobadas', res);

  -- 4. enviada → factura B01 a crédito, vence a 30 días y descuenta stock
  UPDATE public.cotizaciones SET estado = 'enviada' WHERE id = cot;
  fac := public.convertir_cotizacion_a_factura(cot, 'B01', 'credito', NULL);
  SELECT tipo_ncf, condicion_pago, estado, fecha_vencimiento - fecha AS dias INTO f FROM public.facturas WHERE id = fac;
  INSERT INTO _r VALUES (4, 'convertir: tipo, condición, vencimiento y stock', 'B01 credito pendiente 30 días, stock 7',
    format('%s %s %s %s días, stock %s', f.tipo_ncf, f.condicion_pago, f.estado, f.dias, (SELECT stock::int FROM public.productos WHERE id = prod)));

  -- 5. no se factura dos veces
  BEGIN PERFORM public.convertir_cotizacion_a_factura(cot, 'B01', 'contado', NULL); res := 'PERMITIDO';
  EXCEPTION WHEN OTHERS THEN res := left(SQLERRM, 70); END;
  INSERT INTO _r VALUES (5, 'facturar dos veces la misma cotización', 'ya fue facturada', res);

  -- 6 y 7. secuencia agotada y vencida
  BEGIN PERFORM public.crear_factura(cli, 'B02', 'contado', current_date, 'monto', 0, '[{"descripcion":"x","cantidad":1,"precio":10,"tasa_itbis":0}]', NULL); res := 'PERMITIDO';
  EXCEPTION WHEN OTHERS THEN res := left(SQLERRM, 70); END;
  INSERT INTO _r VALUES (6, 'factura con la secuencia B02 agotada', 'agotada', res);
  BEGIN PERFORM public.crear_factura(cli, 'B15', 'contado', current_date, 'monto', 0, '[{"descripcion":"x","cantidad":1,"precio":10,"tasa_itbis":0}]', NULL); res := 'PERMITIDO';
  EXCEPTION WHEN OTHERS THEN res := regexp_replace(left(SQLERRM, 70), '[0-9]{2}/[0-9]{2}/[0-9]{4}', 'dd/mm/aaaa'); END;
  INSERT INTO _r VALUES (7, 'factura con la secuencia B15 vencida', 'venció', res);

  -- 8. aviso para quien factura
  SELECT string_agg(tipo || ' ' || coalesce(aviso, 'bien'), ', ' ORDER BY tipo) INTO res FROM public.estado_ncf() WHERE tipo IN ('B01', 'B02', 'B15');
  INSERT INTO _r VALUES (8, 'estado de las secuencias', 'B01 bien, B02 agotada, B15 vencida', res);

  -- 9. factura con un producto de otra empresa: no se enlaza ni se descuenta su stock
  BEGIN
    PERFORM public.crear_factura(cli, 'B01', 'contado', current_date, 'monto', 0,
      jsonb_build_array(jsonb_build_object('producto_id', prod_ajeno, 'descripcion', 'x', 'cantidad', 1, 'precio', 10, 'tasa_itbis', 0)), NULL);
    res := 'PERMITIDO';
  EXCEPTION WHEN OTHERS THEN res := left(SQLERRM, 70); END;
  INSERT INTO _r VALUES (9, 'factura con producto de otra empresa', 'Producto no encontrado', res);
  EXECUTE 'RESET ROLE';

  -- 10. la API pública usa el mismo asignador (tope)
  BEGIN
    PERFORM public.crear_factura_api(t, cli, 'B02', 'contado', current_date, 'monto', 0, '[{"descripcion":"x","cantidad":1,"precio":10,"tasa_itbis":0}]', NULL);
    res := 'PERMITIDO';
  EXCEPTION WHEN OTHERS THEN res := left(SQLERRM, 70); END;
  INSERT INTO _r VALUES (10, 'API: factura con la secuencia B02 agotada', 'agotada', res);
END $$;

SELECT n, caso, esperado, resultado,
  CASE WHEN position(lower(esperado) in lower(resultado)) > 0 THEN 'OK' ELSE 'FALLA' END AS veredicto
FROM _r ORDER BY n;
ROLLBACK;
