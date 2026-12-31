-- D1 (U-023): ITBIS después del descuento en factura, edición, API, cotización y recurrentes.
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
  t uuid := (SELECT tenant_id FROM public.profiles WHERE id = 'a0000000-0000-4000-8000-000000000001');
  cli uuid := 'a2000000-0000-4000-8000-000000000001';
  -- 600 al 18 % y 400 exento
  lineas jsonb := '[{"descripcion":"[SINT] gravada","cantidad":1,"precio":600,"tasa_itbis":18},
                    {"descripcion":"[SINT] exenta","cantidad":4,"precio":100,"tasa_itbis":0}]';
  f uuid; c uuid; res text; ase uuid;
BEGIN
  PERFORM pg_temp.como(ADMIN);

  -- 1. sin descuento: igual que antes (108 de ITBIS, total 1108)
  f := public.crear_factura(cli, 'B02', 'contado', current_date, 'monto', 0, lineas, NULL);
  SELECT format('itbis %s total %s', itbis, total) INTO res FROM public.facturas WHERE id = f;
  INSERT INTO _r VALUES (1, 'factura sin descuento', 'itbis 108.00 total 1108.00', res);

  -- 2-3. 10 % de descuento: ITBIS 97,20 (sobre 540 gravado tras descuento), total 997,20; líneas cuadran
  f := public.crear_factura(cli, 'B02', 'contado', current_date, 'porcentaje', 10, lineas, NULL);
  SELECT format('desc %s itbis %s total %s', descuento, itbis, total) INTO res FROM public.facturas WHERE id = f;
  INSERT INTO _r VALUES (2, 'factura con 10 % de descuento', 'desc 100.00 itbis 97.20 total 997.20', res);
  SELECT format('suma líneas %s, gravada %s, exenta %s',
      (SELECT sum(itbis) FROM public.factura_lineas WHERE factura_id = f),
      (SELECT itbis FROM public.factura_lineas WHERE factura_id = f AND tasa_itbis = 18),
      (SELECT itbis FROM public.factura_lineas WHERE factura_id = f AND tasa_itbis = 0)) INTO res;
  INSERT INTO _r VALUES (3, 'ITBIS repartido por línea', 'suma líneas 97.20, gravada 97.20, exenta 0.00', res);

  -- 4. el asiento cuadra: debe total, haber ingresos (subtotal − descuento) e ITBIS
  SELECT asiento_id INTO ase FROM public.facturas WHERE id = f;
  SELECT format('debe %s haber %s', sum(debito), sum(credito)) INTO res FROM public.asiento_lineas WHERE asiento_id = ase;
  INSERT INTO _r VALUES (4, 'asiento de la factura con descuento', 'debe 997.20 haber 997.20', res);

  -- 5. editar con descuento por monto (100): mismo resultado
  f := public.crear_factura(cli, 'B02', 'credito', current_date, 'monto', 0, lineas, NULL);
  PERFORM public.actualizar_factura(f, cli, 'credito', current_date, 'monto', 100, lineas, NULL);
  SELECT format('itbis %s total %s', itbis, total) INTO res FROM public.facturas WHERE id = f;
  INSERT INTO _r VALUES (5, 'editar factura con descuento por monto', 'itbis 97.20 total 997.20', res);

  -- 6. API
  EXECUTE 'RESET ROLE';
  f := public.crear_factura_api(t, cli, 'B02', 'contado', current_date, 'porcentaje', 10, lineas, NULL);
  SELECT format('itbis %s total %s', itbis, total) INTO res FROM public.facturas WHERE id = f;
  INSERT INTO _r VALUES (6, 'factura por la API con 10 %', 'itbis 97.20 total 997.20', res);

  -- 7. cotización
  PERFORM pg_temp.como(ADMIN);
  c := public.crear_cotizacion(cli, current_date, 15, 'porcentaje', 10, NULL, lineas);
  SELECT format('itbis %s total %s', itbis, total) INTO res FROM public.cotizaciones WHERE id = c;
  INSERT INTO _r VALUES (7, 'cotización con 10 %', 'itbis 97.20 total 997.20', res);
  EXECUTE 'RESET ROLE';

  -- 8. recurrente a crédito en 3 cuotas con 10 %: la factura sale con el ITBIS nuevo y las cuotas suman el total
  INSERT INTO public.facturas_recurrentes (tenant_id, nombre, cliente_id, tipo_ncf, condicion_pago, frecuencia,
      proxima_emision, num_cuotas, tipo_descuento, descuento_valor, created_by)
    VALUES (t, '[SINT] D1 recurrente', cli, 'B02', 'credito', 'mensual', current_date, 3, 'porcentaje', 10, ADMIN::uuid)
    RETURNING id INTO c;
  INSERT INTO public.factura_recurrente_lineas (tenant_id, recurrente_id, descripcion, cantidad, precio, tasa_itbis)
    SELECT t, c, x->>'descripcion', (x->>'cantidad')::numeric, (x->>'precio')::numeric, (x->>'tasa_itbis')::numeric
      FROM jsonb_array_elements(lineas) x;
  PERFORM pg_temp.como(ADMIN);
  PERFORM public.generar_facturas_recurrentes();
  EXECUTE 'RESET ROLE';
  SELECT format('itbis %s total %s cuotas %s, error %s', fa.itbis, fa.total,
      (SELECT sum(monto) FROM public.factura_cuotas WHERE factura_id = fa.id), coalesce(r.ultimo_error, 'ninguno'))
    INTO res FROM public.facturas_recurrentes r LEFT JOIN public.facturas fa ON fa.id = r.ultima_factura_id WHERE r.id = c;
  INSERT INTO _r VALUES (8, 'recurrente con 10 % en 3 cuotas', 'itbis 97.20 total 997.20 cuotas 997.20, error ninguno', res);
END $$;

SELECT n, caso, esperado, resultado,
  CASE WHEN position(lower(esperado) in lower(coalesce(resultado, ''))) > 0 THEN 'OK' ELSE 'FALLA' END AS veredicto
FROM _r ORDER BY n;
ROLLBACK;
