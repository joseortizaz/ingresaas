-- Verificación en lote de afirmaciones de los contratos P2. Todo con ROLLBACK por caso.
\set ON_ERROR_STOP 1
BEGIN;
SELECT set_config('fx.t_alfa', (SELECT id::text FROM tenants WHERE email_registro='admin.alfa@ingresaas-sintetico.test'), true) AS _1 \gset
CREATE TEMP TABLE _r (id text, afirmacion text, resultado text);
GRANT ALL ON _r TO authenticated;
CREATE OR REPLACE FUNCTION pg_temp.como(uid text) RETURNS void LANGUAGE plpgsql AS $f$
BEGIN PERFORM set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal','aal1')::text, true); EXECUTE 'SET LOCAL ROLE authenticated'; END $f$;

DO $$
DECLARE r text; x text; n1 int; n2 int; v1 numeric; v2 numeric; t uuid := current_setting('fx.t_alfa')::uuid; g uuid;
  ADMIN text := 'a0000000-0000-4000-8000-000000000001'; CONT text := 'a0000000-0000-4000-8000-000000000002'; AGENTE text := 'a0000000-0000-4000-8000-000000000003';
BEGIN
  -- W01 F-027: editar gasto sigue funcionando para contador tras ADR-005 (registrar_gasto anidado)
  BEGIN
    g := 'a6000000-0000-4000-8000-000000000002';
    PERFORM pg_temp.como(CONT);
    PERFORM public.actualizar_gasto(g, current_date - 25, 'a3000000-0000-4000-8000-000000000002', 'B0100000902', 'B01', '02_trabajos_suministros',
      '[SINT] editado', (SELECT cuenta_gasto_id FROM gastos WHERE id=g), 'credito', current_date + 5, 10000, 1800, 11800, 0, 1000, NULL, NULL);
    EXECUTE 'RESET ROLE';
    r := format('OK: estado %s, pagado %s, asiento %s, cuadra %s', (SELECT estado FROM gastos WHERE id=g), (SELECT monto_pagado FROM gastos WHERE id=g),
      (SELECT asiento_id IS NOT NULL FROM gastos WHERE id=g),
      (SELECT sum(debito)=sum(credito) FROM asiento_lineas WHERE asiento_id=(SELECT asiento_id FROM gastos WHERE id=g)));
    RAISE EXCEPTION 'x' USING ERRCODE='P0099';
  EXCEPTION WHEN SQLSTATE 'P0099' THEN NULL; WHEN OTHERS THEN r := 'FALLA: '||left(SQLERRM,80); END;
  EXECUTE 'RESET ROLE'; INSERT INTO _r VALUES ('W01','F-027 editar gasto (contador) tras ADR-005', r);

  -- W02 F-027: gasto de contado pagado sin fila en pagos_gasto
  SELECT format('gasto contado: estado %s, monto_pagado %s, filas en pagos_gasto %s', estado, monto_pagado,
    (SELECT count(*) FROM pagos_gasto WHERE gasto_id=gastos.id)) INTO r FROM gastos WHERE id='a6000000-0000-4000-8000-000000000001';
  INSERT INTO _r VALUES ('W02','F-027 contado pagado sin registro de pago', r);

  -- W03 F-032/B-041: sin escalas ISR del año en curso, el ISR sale 0
  BEGIN
    SELECT isr INTO v1 FROM nomina_detalle d JOIN empleados e ON e.id=d.empleado_id WHERE e.codigo='E001' AND d.nomina_id='aa000000-0000-4000-8000-000000000002';
    UPDATE isr_escalas SET anio = anio - 1 WHERE tenant_id = t;   -- simula "no hay escalas del año en curso" (como el 1-ene-2027)
    PERFORM pg_temp.como(CONT);
    PERFORM public.procesar_nomina('aa000000-0000-4000-8000-000000000002');
    EXECUTE 'RESET ROLE';
    SELECT isr INTO v2 FROM nomina_detalle d JOIN empleados e ON e.id=d.empleado_id WHERE e.codigo='E001' AND d.nomina_id='aa000000-0000-4000-8000-000000000002';
    r := format('ISR de E001 (120 000/mes): con escalas %s → sin escalas del año %s', v1, v2);
    RAISE EXCEPTION 'x' USING ERRCODE='P0099';
  EXCEPTION WHEN SQLSTATE 'P0099' THEN NULL; WHEN OTHERS THEN r := 'error: '||left(SQLERRM,80); END;
  EXECUTE 'RESET ROLE'; INSERT INTO _r VALUES ('W03','F-032/B-041 ISR 0 sin escalas del año', r);

  -- W04 F-035: una ausencia sin goce no cambia el neto
  BEGIN
    SELECT neto_pagar INTO v1 FROM nomina_detalle d JOIN empleados e ON e.id=d.empleado_id WHERE e.codigo='E002' AND d.nomina_id='aa000000-0000-4000-8000-000000000002';
    INSERT INTO ausencias (tenant_id, empleado_id, tipo, fecha_inicio, fecha_fin, dias, con_goce)
      VALUES (t, 'a9000000-0000-4000-8000-000000000002', 'sin_goce', date_trunc('month', current_date)::date, date_trunc('month', current_date)::date + 9, 10, false);
    PERFORM pg_temp.como(CONT);
    PERFORM public.procesar_nomina('aa000000-0000-4000-8000-000000000002');
    EXECUTE 'RESET ROLE';
    SELECT neto_pagar INTO v2 FROM nomina_detalle d JOIN empleados e ON e.id=d.empleado_id WHERE e.codigo='E002' AND d.nomina_id='aa000000-0000-4000-8000-000000000002';
    r := format('neto E002 antes %s, con 10 días sin goce %s (igual=%s)', v1, v2, v1=v2);
    RAISE EXCEPTION 'x' USING ERRCODE='P0099';
  EXCEPTION WHEN SQLSTATE 'P0099' THEN NULL; WHEN OTHERS THEN r := 'error: '||left(SQLERRM,80); END;
  EXECUTE 'RESET ROLE'; INSERT INTO _r VALUES ('W04','F-035 ausencias sin efecto en nómina', r);

  -- W05 F-036: regalía generable dos veces para el mismo año
  BEGIN
    PERFORM pg_temp.como(CONT);
    PERFORM public.generar_regalia_pascual(EXTRACT(YEAR FROM current_date)::int);
    PERFORM public.generar_regalia_pascual(EXTRACT(YEAR FROM current_date)::int);
    EXECUTE 'RESET ROLE';
    r := format('nóminas de regalía del año: %s; monto de Elena: %s', (SELECT count(*) FROM nominas WHERE tenant_id=t AND tipo='regalia_pascual'),
      (SELECT d.total_ingresos FROM nomina_detalle d JOIN nominas n ON n.id=d.nomina_id JOIN empleados e ON e.id=d.empleado_id WHERE n.tipo='regalia_pascual' AND e.codigo='E001' LIMIT 1));
    RAISE EXCEPTION 'x' USING ERRCODE='P0099';
  EXCEPTION WHEN SQLSTATE 'P0099' THEN NULL; WHEN OTHERS THEN r := 'error: '||left(SQLERRM,80); END;
  EXECUTE 'RESET ROLE'; INSERT INTO _r VALUES ('W05','F-036 regalía duplicable', r);

  -- W06 F-031: el agente no puede crear empleados (RLS)
  BEGIN
    PERFORM pg_temp.como(AGENTE);
    INSERT INTO empleados (tenant_id, nombres, apellidos, cedula) VALUES (t, '[SINT] x', 'y', '99900009999');
    r := 'PERMITIDO'; EXECUTE 'RESET ROLE'; RAISE EXCEPTION 'x' USING ERRCODE='P0099';
  EXCEPTION WHEN SQLSTATE 'P0099' THEN NULL; WHEN OTHERS THEN r := 'rechazado: '||left(SQLERRM,70); END;
  EXECUTE 'RESET ROLE'; INSERT INTO _r VALUES ('W06','F-031 agente no crea empleados', r);

  -- W07 F-028: una cuenta desactivada sigue recibiendo asientos
  BEGIN
    UPDATE cuentas_contables SET activo = false WHERE tenant_id=t AND codigo='4.1.01';
    PERFORM pg_temp.como(ADMIN);
    PERFORM public.crear_factura('a2000000-0000-4000-8000-000000000001','B02','contado',current_date,'monto',0,'[{"descripcion":"x","cantidad":1,"precio":10,"tasa_itbis":0}]'::jsonb,NULL);
    EXECUTE 'RESET ROLE';
    r := 'factura emitida con la cuenta 4.1.01 desactivada: OK';
    RAISE EXCEPTION 'x' USING ERRCODE='P0099';
  EXCEPTION WHEN SQLSTATE 'P0099' THEN NULL; WHEN OTHERS THEN r := 'falla: '||left(SQLERRM,70); END;
  EXECUTE 'RESET ROLE'; INSERT INTO _r VALUES ('W07','F-028 desactivar cuenta no tiene efecto', r);

  -- W08 F-027 (C3, B-048): el pago al proveedor se limita al neto (total − retenciones)
  BEGIN
    g := 'a6000000-0000-4000-8000-000000000002';   -- total 11 800, ISR retenido 1 000, pagado 4 000
    PERFORM pg_temp.como(CONT);
    BEGIN PERFORM public.registrar_pago_gasto(g, 7800, (SELECT id FROM cuentas_contables WHERE tenant_id=t AND codigo='1.1.01.02'), current_date, 'transferencia'); x := 'pago 7800 permitido';
    EXCEPTION WHEN OTHERS THEN x := 'pago 7800 rechazado'; END;
    PERFORM public.registrar_pago_gasto(g, 6800, (SELECT id FROM cuentas_contables WHERE tenant_id=t AND codigo='1.1.01.02'), current_date, 'transferencia');
    EXECUTE 'RESET ROLE';
    r := format('%s; pagado %s de total %s (neto tras retención %s) → estado %s', x, (SELECT monto_pagado FROM gastos WHERE id=g), (SELECT total FROM gastos WHERE id=g),
      (SELECT total - isr_retenido - itbis_retenido FROM gastos WHERE id=g), (SELECT estado FROM gastos WHERE id=g));
    RAISE EXCEPTION 'x' USING ERRCODE='P0099';
  EXCEPTION WHEN SQLSTATE 'P0099' THEN NULL; WHEN OTHERS THEN r := 'error: '||left(SQLERRM,70); END;
  EXECUTE 'RESET ROLE'; INSERT INTO _r VALUES ('W08','F-027 pago limitado al neto (C3)', r);
END $$;
SELECT * FROM _r ORDER BY id;
ROLLBACK;
