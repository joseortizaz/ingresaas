-- Verificación en lote de afirmaciones [C] de los contratos P1. Todo con ROLLBACK por caso.
\set ON_ERROR_STOP 1
BEGIN;
SELECT set_config('fx.t_alfa', (SELECT id::text FROM tenants WHERE email_registro='admin.alfa@ingresaas-sintetico.test'), true) AS _1 \gset
-- endpoint de webhook sintético activo para Alfa (para contar entregas)
INSERT INTO webhook_endpoints (tenant_id, url, events, active, secret)
SELECT id, 'https://example.test/hook', ARRAY['*'], true, 'sint' FROM tenants WHERE email_registro LIKE 'admin.alfa%';

CREATE TEMP TABLE _r (id text, afirmacion text, resultado text);
GRANT ALL ON _r TO authenticated, anon;

CREATE OR REPLACE FUNCTION pg_temp.como(uid text) RETURNS void LANGUAGE plpgsql AS $f$
BEGIN
  PERFORM set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal','aal1')::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
END $f$;

DO $$
DECLARE r text; x text; n1 int; n2 int; s1 numeric; s2 numeric; fid uuid; cid uuid; t uuid := current_setting('fx.t_alfa')::uuid;
  ADMIN text := 'a0000000-0000-4000-8000-000000000001'; AGENTE text := 'a0000000-0000-4000-8000-000000000003'; BETA text := 'b0000000-0000-4000-8000-000000000001';
BEGIN
  -- V01 U-024: editar factura falla por la cuenta 4.1.01.01
  BEGIN
    SELECT id INTO fid FROM facturas WHERE tenant_id=t AND tipo_ncf='B02' AND estado='pagada' LIMIT 1;
    PERFORM pg_temp.como(ADMIN);
    PERFORM public.actualizar_factura(fid, (SELECT cliente_id FROM facturas WHERE id=fid), 'contado', (SELECT fecha FROM facturas WHERE id=fid), 'monto', 0,
      '[{"descripcion":"[SINT] editada","cantidad":1,"precio":100,"tasa_itbis":18}]'::jsonb, NULL);
    EXECUTE 'RESET ROLE';
    SELECT 'EDICIÓN OK (C2a): total ' || f.total || ', líneas con total ' || (SELECT bool_and(l.total > 0) FROM factura_lineas l WHERE l.factura_id = fid)
      || ', asiento cuadrado ' || (SELECT bool_and(a.total_debito = a.total_credito) AND sum(li.debito) = sum(li.credito) FROM asientos_contables a JOIN asiento_lineas li ON li.asiento_id = a.id WHERE a.id = f.asiento_id)
      INTO r FROM facturas f WHERE f.id = fid;
    RAISE EXCEPTION 'x' USING ERRCODE='P0099';
  EXCEPTION WHEN SQLSTATE 'P0099' THEN NULL; WHEN OTHERS THEN r := 'falla: '||left(SQLERRM,70); END;
  EXECUTE 'RESET ROLE'; INSERT INTO _r VALUES ('V01','F-014/U-024 editar factura falla (cuenta 4.1.01.01)', r);

  -- V02 F-018 (C2c, B-029): convertir descuenta stock y la segunda conversión se rechaza
  BEGIN
    PERFORM pg_temp.como(ADMIN);
    SELECT public.crear_cotizacion('a2000000-0000-4000-8000-000000000001', current_date, 15, 'monto', 0, '[SINT] v02',
      '[{"producto_id":"a4000000-0000-4000-8000-000000000002","descripcion":"[SINT] p16","cantidad":3,"precio":250,"tasa_itbis":16}]'::jsonb) INTO cid;
    EXECUTE 'RESET ROLE';
    SELECT stock INTO s1 FROM productos WHERE id='a4000000-0000-4000-8000-000000000002';
    UPDATE cotizaciones SET estado = 'enviada' WHERE id = cid;
    PERFORM pg_temp.como(ADMIN);
    PERFORM public.convertir_cotizacion_a_factura(cid, 'B02', 'contado', NULL);
    BEGIN PERFORM public.convertir_cotizacion_a_factura(cid, 'B02', 'contado', NULL); x := 'permitida';
    EXCEPTION WHEN OTHERS THEN x := 'rechazada: ' || left(SQLERRM, 40); END;
    EXECUTE 'RESET ROLE';
    SELECT stock INTO s2 FROM productos WHERE id='a4000000-0000-4000-8000-000000000002';
    SELECT count(*) INTO n1 FROM facturas f JOIN factura_lineas l ON l.factura_id=f.id WHERE l.descripcion='[SINT] p16';
    r := format('stock antes %s, después %s; facturas de la cotización: %s; segunda conversión %s', s1, s2, n1, x);
    RAISE EXCEPTION 'x' USING ERRCODE='P0099';
  EXCEPTION WHEN SQLSTATE 'P0099' THEN NULL; WHEN OTHERS THEN r := 'error: '||left(SQLERRM,70); END;
  EXECUTE 'RESET ROLE'; INSERT INTO _r VALUES ('V02','F-018 conversión con stock, una sola vez (C2c)', r);

  -- V03 F-020: el generador no crea facturas y avanza plantillas de TODAS las empresas
  BEGIN
    INSERT INTO facturas_recurrentes (tenant_id, nombre, cliente_id, frecuencia, proxima_emision, activo)
      SELECT id, '[SINT] beta rec', 'b2000000-0000-4000-8000-000000000001', 'mensual', current_date - 1, true FROM tenants WHERE email_registro LIKE 'admin.beta%';
    UPDATE facturas_recurrentes SET proxima_emision = current_date - 1 WHERE id='a5000000-0000-4000-8000-000000000001';
    SELECT count(*) INTO n1 FROM facturas;
    PERFORM pg_temp.como(ADMIN);
    x := public.generar_facturas_recurrentes()::text;
    EXECUTE 'RESET ROLE';
    SELECT count(*) INTO n2 FROM facturas;
    r := format('devolvió %s; facturas antes %s después %s; plantilla de BETA avanzó: %s', x, n1, n2,
      (SELECT proxima_emision > current_date FROM facturas_recurrentes WHERE nombre='[SINT] beta rec'));
    RAISE EXCEPTION 'x' USING ERRCODE='P0099';
  EXCEPTION WHEN SQLSTATE 'P0099' THEN NULL; WHEN OTHERS THEN r := 'error: '||left(SQLERRM,70); END;
  EXECUTE 'RESET ROLE'; INSERT INTO _r VALUES ('V03','F-020 generador sin facturas, alcance global (pulsado por Alfa)', r);

  -- V04 U-022: agente crea cliente (RLS lo rechaza)
  BEGIN
    PERFORM pg_temp.como(AGENTE);
    INSERT INTO clientes (tenant_id, tipo_documento, documento, razon_social) VALUES (t, 'rnc_empresa', '999199999', '[SINT] agente');
    r := 'PERMITIDO'; EXECUTE 'RESET ROLE'; RAISE EXCEPTION 'x' USING ERRCODE='P0099';
  EXCEPTION WHEN SQLSTATE 'P0099' THEN NULL; WHEN OTHERS THEN r := 'rechazado: '||left(SQLERRM,70); END;
  EXECUTE 'RESET ROLE'; INSERT INTO _r VALUES ('V04','F-011 agente no puede crear clientes', r);

  -- V05 U-022: agente crea producto (RLS lo permite) y mueve stock (RPC)
  BEGIN
    PERFORM pg_temp.como(AGENTE);
    INSERT INTO productos (tenant_id, nombre, precio) VALUES (t, '[SINT] prod agente', 10);
    PERFORM public.registrar_movimiento_inventario('a4000000-0000-4000-8000-000000000001', 'entrada', 1, '[SINT] agente', current_date);
    r := 'PERMITIDO (crea producto y mueve stock)'; EXECUTE 'RESET ROLE'; RAISE EXCEPTION 'x' USING ERRCODE='P0099';
  EXCEPTION WHEN SQLSTATE 'P0099' THEN NULL; WHEN OTHERS THEN r := 'rechazado: '||left(SQLERRM,70); END;
  EXECUTE 'RESET ROLE'; INSERT INTO _r VALUES ('V05','F-012 agente crea productos y mueve stock', r);

  -- V06 F-012: ajuste a 0 rechazado y salida > stock deja negativo
  BEGIN
    PERFORM pg_temp.como(ADMIN);
    BEGIN PERFORM public.registrar_movimiento_inventario('a4000000-0000-4000-8000-000000000003','ajuste',0,'x',current_date); x := 'ajuste a 0 PERMITIDO';
    EXCEPTION WHEN OTHERS THEN x := 'ajuste a 0 rechazado: '||left(SQLERRM,40); END;
    PERFORM public.registrar_movimiento_inventario('a4000000-0000-4000-8000-000000000003','salida',9999,'x',current_date);
    EXECUTE 'RESET ROLE';
    r := x || ' | stock tras salida 9999: ' || (SELECT stock FROM productos WHERE id='a4000000-0000-4000-8000-000000000003');
    RAISE EXCEPTION 'x' USING ERRCODE='P0099';
  EXCEPTION WHEN SQLSTATE 'P0099' THEN NULL; WHEN OTHERS THEN r := 'error: '||left(SQLERRM,70); END;
  EXECUTE 'RESET ROLE'; INSERT INTO _r VALUES ('V06','F-012 ajuste a 0 imposible; stock negativo', r);

  -- V07 F-013: factura sin líneas; contado pagada con monto_pagado 0; webhooks al crear
  BEGIN
    SELECT count(*) INTO n1 FROM webhook_deliveries;
    PERFORM pg_temp.como(ADMIN);
    fid := public.crear_factura('a2000000-0000-4000-8000-000000000001','B02','contado',current_date,'monto',0,'[]'::jsonb,NULL);
    UPDATE facturas SET fecha_vencimiento = NULL WHERE id = fid;   -- lo que hace la UI tras crear
    EXECUTE 'RESET ROLE';
    SELECT count(*) INTO n2 FROM webhook_deliveries;
    r := format('sin líneas: total %s estado %s monto_pagado %s | webhooks generados al crear (con el UPDATE de la UI): %s [%s]',
      (SELECT total FROM facturas WHERE id=fid), (SELECT estado FROM facturas WHERE id=fid), (SELECT monto_pagado FROM facturas WHERE id=fid),
      n2-n1, (SELECT string_agg(event_type, ',' ORDER BY created_at) FROM webhook_deliveries WHERE payload->>'id' = fid::text));
    RAISE EXCEPTION 'x' USING ERRCODE='P0099';
  EXCEPTION WHEN SQLSTATE 'P0099' THEN NULL; WHEN OTHERS THEN r := 'error: '||left(SQLERRM,70); END;
  EXECUTE 'RESET ROLE'; INSERT INTO _r VALUES ('V07','F-013 sin líneas; contado pagada con 0; factura.updated espurio', r);

  -- V08 F-021: cobro sobre factura ANULADA que la pasa a pagada; sobrepago
  BEGIN
    SELECT id INTO fid FROM facturas WHERE tenant_id=t AND estado='anulada' LIMIT 1;
    PERFORM pg_temp.como(ADMIN);
    PERFORM public.registrar_cobro(_factura_id=>fid, _monto=>(SELECT total FROM facturas WHERE id=fid)+500, _metodo=>'efectivo', _fecha=>current_date, _banco_id=>NULL, _nota=>'[SINT]');
    EXECUTE 'RESET ROLE';
    r := format('factura anulada → estado %s, pagado %s de total %s', (SELECT estado FROM facturas WHERE id=fid), (SELECT monto_pagado FROM facturas WHERE id=fid), (SELECT total FROM facturas WHERE id=fid));
    RAISE EXCEPTION 'x' USING ERRCODE='P0099';
  EXCEPTION WHEN SQLSTATE 'P0099' THEN NULL; WHEN OTHERS THEN r := 'error: '||left(SQLERRM,70); END;
  EXECUTE 'RESET ROLE'; INSERT INTO _r VALUES ('V08','F-021 cobro sobre anulada la pasa a pagada (con sobrepago)', r);

  -- V09 F-022 / B-021: editar cobro deja el cobro sin asiento
  BEGIN
    SELECT c.id INTO cid FROM cobros c WHERE c.tenant_id=t AND c.estado='activo' AND c.asiento_id IS NOT NULL LIMIT 1;
    PERFORM pg_temp.como(ADMIN);
    PERFORM public.editar_cobro(cid, (SELECT monto FROM cobros WHERE id=cid), current_date, 'efectivo', NULL, '[SINT] editado');
    EXECUTE 'RESET ROLE';
    r := 'asiento tras editar: ' || coalesce((SELECT CASE WHEN c.asiento_id IS NULL THEN NULL ELSE 'recreado, cuadrado ' || (SELECT sum(li.debito) = sum(li.credito) FROM asiento_lineas li WHERE li.asiento_id = c.asiento_id) END FROM cobros c WHERE c.id=cid), 'NULL (sin asiento)');
    RAISE EXCEPTION 'x' USING ERRCODE='P0099';
  EXCEPTION WHEN SQLSTATE 'P0099' THEN NULL; WHEN OTHERS THEN r := 'error: '||left(SQLERRM,70); END;
  EXECUTE 'RESET ROLE'; INSERT INTO _r VALUES ('V09','F-022/B-021 editar cobro pierde el asiento', r);

  -- V10 F-016: anular factura con cobros: los cobros siguen activos
  BEGIN
    SELECT f.id INTO fid FROM facturas f WHERE f.tenant_id=t AND f.estado='pendiente' AND EXISTS (SELECT 1 FROM cobros c WHERE c.factura_id=f.id AND c.estado='activo') LIMIT 1;
    PERFORM pg_temp.como(ADMIN);
    PERFORM public.anular_factura(fid, '[SINT] v10');
    EXECUTE 'RESET ROLE';
    r := format('factura %s; cobros activos que siguen: %s; monto_pagado %s', (SELECT estado FROM facturas WHERE id=fid),
      (SELECT count(*) FROM cobros WHERE factura_id=fid AND estado='activo'), (SELECT monto_pagado FROM facturas WHERE id=fid));
    RAISE EXCEPTION 'x' USING ERRCODE='P0099';
  EXCEPTION WHEN SQLSTATE 'P0099' THEN NULL; WHEN OTHERS THEN r := 'error: '||left(SQLERRM,70); END;
  EXECUTE 'RESET ROLE'; INSERT INTO _r VALUES ('V10','F-016 anular no toca los cobros', r);

  -- V11 F-016: cerrar no genera asiento; cerrada se puede anular por RPC
  BEGIN
    SELECT id INTO fid FROM facturas WHERE tenant_id=t AND estado='cerrada' LIMIT 1;
    SELECT count(*) INTO n1 FROM asientos_contables WHERE origen_id=fid;
    PERFORM pg_temp.como(ADMIN);
    PERFORM public.anular_factura(fid, '[SINT] v11');
    EXECUTE 'RESET ROLE';
    r := format('asientos de la cerrada (antes de anular): %s; cerrada → %s', n1, (SELECT estado FROM facturas WHERE id=fid));
    RAISE EXCEPTION 'x' USING ERRCODE='P0099';
  EXCEPTION WHEN SQLSTATE 'P0099' THEN NULL; WHEN OTHERS THEN r := 'error: '||left(SQLERRM,70); END;
  EXECUTE 'RESET ROLE'; INSERT INTO _r VALUES ('V11','F-016 cierre sin asiento propio; cerrada anulable', r);

  -- V12 F-017: agente cambia una cotización convertida a borrador (transición libre por RLS)
  BEGIN
    PERFORM pg_temp.como(AGENTE);
    UPDATE cotizaciones SET estado='borrador' WHERE estado='convertida';
    GET DIAGNOSTICS n1 = ROW_COUNT;
    EXECUTE 'RESET ROLE';
    r := 'filas convertida→borrador: ' || n1;
    RAISE EXCEPTION 'x' USING ERRCODE='P0099';
  EXCEPTION WHEN SQLSTATE 'P0099' THEN NULL; WHEN OTHERS THEN r := 'rechazado: '||left(SQLERRM,70); END;
  EXECUTE 'RESET ROLE'; INSERT INTO _r VALUES ('V12','F-017 transiciones sin validar en el servidor', r);
END $$;

SELECT * FROM _r ORDER BY id;
ROLLBACK;
