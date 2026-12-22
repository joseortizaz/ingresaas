-- B-061: escritura directa en tablas (PostgREST) sin pasar por las RPC. Datos sintéticos, cada caso en ROLLBACK.
\set ON_ERROR_STOP 1
BEGIN;
SELECT set_config('fx.t_alfa', (SELECT id::text FROM tenants WHERE email_registro='admin.alfa@ingresaas-sintetico.test'), true) AS _1 \gset
SELECT set_config('fx.fac', (SELECT id::text FROM facturas WHERE tenant_id = current_setting('fx.t_alfa')::uuid AND estado = 'pendiente' ORDER BY created_at LIMIT 1), true) AS _2 \gset
CREATE TEMP TABLE _r (id text, prueba text, resultado text);
GRANT ALL ON _r TO authenticated;
CREATE OR REPLACE FUNCTION pg_temp.como(uid text, aal text DEFAULT 'aal1') RETURNS void LANGUAGE plpgsql AS $f$
BEGIN PERFORM set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal',aal)::text, true); EXECUTE 'SET LOCAL ROLE authenticated'; END $f$;

DO $$
DECLARE r text; n int; v text; fac uuid := current_setting('fx.fac')::uuid; t_alfa uuid := current_setting('fx.t_alfa')::uuid;
  CONT text := 'a0000000-0000-4000-8000-000000000002'; AGEN text := 'a0000000-0000-4000-8000-000000000003';
BEGIN
  IF fac IS NULL THEN RAISE EXCEPTION 'sin factura pendiente en los fixtures'; END IF;

  -- D01 agente: marcar pagada y cambiar el total de una factura emitida
  BEGIN
    PERFORM pg_temp.como(AGEN);
    UPDATE facturas SET total = 1, monto_pagado = 1, estado = 'pagada' WHERE id = fac;
    GET DIAGNOSTICS n = ROW_COUNT;
    SELECT estado::text || ' total=' || total INTO v FROM facturas WHERE id = fac;
    EXECUTE 'RESET ROLE';
    r := CASE WHEN n = 1 THEN 'PERMITIDO: ' || v ELSE 'sin efecto (0 filas)' END;
    RAISE EXCEPTION 'x' USING ERRCODE='P0099';
  EXCEPTION WHEN SQLSTATE 'P0099' THEN NULL; WHEN OTHERS THEN r := 'rechazado: '||left(SQLERRM,90); END;
  EXECUTE 'RESET ROLE'; INSERT INTO _r VALUES ('D01','agente cambia total/estado de factura emitida (UPDATE directo)', r);

  -- D02 agente: cambiar el NCF de una factura emitida
  BEGIN
    PERFORM pg_temp.como(AGEN);
    UPDATE facturas SET ncf = 'B0199999999' WHERE id = fac;
    GET DIAGNOSTICS n = ROW_COUNT;
    EXECUTE 'RESET ROLE';
    r := CASE WHEN n = 1 THEN 'PERMITIDO' ELSE 'sin efecto (0 filas)' END;
    RAISE EXCEPTION 'x' USING ERRCODE='P0099';
  EXCEPTION WHEN SQLSTATE 'P0099' THEN NULL; WHEN OTHERS THEN r := 'rechazado: '||left(SQLERRM,90); END;
  EXECUTE 'RESET ROLE'; INSERT INTO _r VALUES ('D02','agente cambia el NCF de una factura emitida', r);

  -- D03 agente: insertar un cobro directo (sin asiento ni actualizar la factura)
  BEGIN
    PERFORM pg_temp.como(AGEN);
    INSERT INTO cobros (tenant_id, factura_id, monto, metodo) VALUES (t_alfa, fac, 999999, 'efectivo');
    SELECT estado::text || ' pagado=' || monto_pagado INTO v FROM facturas WHERE id = fac;
    EXECUTE 'RESET ROLE';
    r := 'PERMITIDO: cobro de 999999 creado; factura queda ' || v || ' (sin asiento)';
    RAISE EXCEPTION 'x' USING ERRCODE='P0099';
  EXCEPTION WHEN SQLSTATE 'P0099' THEN NULL; WHEN OTHERS THEN r := 'rechazado: '||left(SQLERRM,90); END;
  EXECUTE 'RESET ROLE'; INSERT INTO _r VALUES ('D03','agente inserta un cobro directo', r);

  -- D04 contador: borrar una factura emitida (cascada a líneas, cuotas y cobros; asiento huérfano)
  BEGIN
    PERFORM pg_temp.como(CONT);
    DELETE FROM facturas WHERE id = fac;
    GET DIAGNOSTICS n = ROW_COUNT;
    EXECUTE 'RESET ROLE';
    SELECT count(*) INTO n FROM facturas WHERE id = fac;
    r := CASE WHEN n = 0 THEN 'PERMITIDO: factura borrada (líneas, cuotas y cobros en cascada)' ELSE 'sin efecto' END;
    RAISE EXCEPTION 'x' USING ERRCODE='P0099';
  EXCEPTION WHEN SQLSTATE 'P0099' THEN NULL; WHEN OTHERS THEN r := 'rechazado: '||left(SQLERRM,90); END;
  EXECUTE 'RESET ROLE'; INSERT INTO _r VALUES ('D04','contador borra una factura emitida (DELETE directo)', r);

  -- D05 contador: borrar un asiento contable
  BEGIN
    PERFORM pg_temp.como(CONT);
    DELETE FROM asiento_lineas WHERE tenant_id = t_alfa;
    GET DIAGNOSTICS n = ROW_COUNT;
    EXECUTE 'RESET ROLE';
    r := CASE WHEN n > 0 THEN 'PERMITIDO: ' || n || ' líneas de asiento borradas' ELSE 'sin efecto (0 filas)' END;
    RAISE EXCEPTION 'x' USING ERRCODE='P0099';
  EXCEPTION WHEN SQLSTATE 'P0099' THEN NULL; WHEN OTHERS THEN r := 'rechazado: '||left(SQLERRM,90); END;
  EXECUTE 'RESET ROLE'; INSERT INTO _r VALUES ('D05','contador borra líneas de asiento (DELETE directo)', r);
  -- D06 agente: guardar solo fecha_vencimiento (lo que hace facturas.nueva.tsx) debe seguir permitido
  BEGIN
    PERFORM pg_temp.como(AGEN);
    UPDATE facturas SET fecha_vencimiento = DATE '2027-01-31' WHERE id = fac;
    GET DIAGNOSTICS n = ROW_COUNT;
    EXECUTE 'RESET ROLE';
    r := CASE WHEN n = 1 THEN 'PERMITIDO (esperado)' ELSE 'sin efecto (0 filas)' END;
    RAISE EXCEPTION 'x' USING ERRCODE='P0099';
  EXCEPTION WHEN SQLSTATE 'P0099' THEN NULL; WHEN OTHERS THEN r := 'rechazado: '||left(SQLERRM,90); END;
  EXECUTE 'RESET ROLE'; INSERT INTO _r VALUES ('D06','agente guarda fecha_vencimiento (flujo de la UI)', r);
END $$;
SELECT * FROM _r ORDER BY id;
ROLLBACK;
