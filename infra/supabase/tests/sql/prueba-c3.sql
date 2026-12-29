-- C3: terminaciones (B-012), préstamos en nómina (B-013), pago de gastos al neto (B-048), escala ISR (B-060).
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
  banco uuid; emp uuid; emp2 uuid; nom uuid; ase uuid; c jsonb; res text; x text; pid uuid;
BEGIN
  SELECT id INTO banco FROM public.cuentas_contables WHERE tenant_id = t AND codigo = '1.1.01.02';
  SELECT id INTO emp FROM public.empleados WHERE tenant_id = t AND estado = 'activo' AND forma_pago = 'mensual' ORDER BY codigo LIMIT 1;

  -- 1-4. B-012: prestaciones según antigüedad (salario 23 830 → 1 000 diarios)
  INSERT INTO public.empleados (tenant_id, codigo, nombres, apellidos, cedula, sexo, tipo_contrato, forma_pago, salario_base, fecha_ingreso, estado)
    VALUES (t, 'C3X', '[SINT] Prueba', 'C3', '99900009999', 'M', 'indefinido', 'mensual', 23830, current_date - 60, 'activo') RETURNING id INTO emp2;
  PERFORM pg_temp.como(ADMIN);
  c := public.calcular_prestaciones(emp2, 'desahucio', current_date);
  INSERT INTO _r VALUES (1, 'desahucio con 2 meses: sin preaviso ni cesantía', 'preaviso 0, cesantía 0', format('preaviso %s, cesantía %s', c->>'preaviso_dias', c->>'cesantia_dias'));
  c := public.calcular_prestaciones(emp2, 'desahucio', current_date + 60);    -- unos 4 meses
  INSERT INTO _r VALUES (2, 'desahucio con 4 meses', 'preaviso 7, cesantía 6', format('preaviso %s, cesantía %s', c->>'preaviso_dias', c->>'cesantia_dias'));
  c := public.calcular_prestaciones(emp2, 'desahucio', current_date + 240);   -- unos 10 meses
  INSERT INTO _r VALUES (3, 'desahucio con 10 meses', 'preaviso 14, cesantía 13', format('preaviso %s, cesantía %s', c->>'preaviso_dias', c->>'cesantia_dias'));
  c := public.calcular_prestaciones(emp2, 'desahucio', current_date + 1100);  -- algo más de 3 años
  INSERT INTO _r VALUES (4, 'desahucio con 3 años', 'preaviso 28, cesantía 63, diario 1000.00', format('preaviso %s, cesantía %s, diario %s', c->>'preaviso_dias', c->>'cesantia_dias', c->>'salario_diario'));
  -- 5. registrar la terminación (antes fallaba siempre)
  BEGIN
    pid := public.registrar_terminacion(emp2, 'desahucio', current_date + 240, 0, '[SINT] c3');
    res := format('registrada, empleado %s', (SELECT estado FROM public.empleados WHERE id = emp2));
  EXCEPTION WHEN OTHERS THEN res := 'error: ' || left(SQLERRM, 60); END;
  INSERT INTO _r VALUES (5, 'registrar terminación', 'registrada, empleado terminado', res);
  BEGIN PERFORM public.registrar_terminacion(emp2, 'desahucio', current_date + 240, 0, NULL); res := 'PERMITIDO';
  EXCEPTION WHEN OTHERS THEN res := left(SQLERRM, 60); END;
  INSERT INTO _r VALUES (6, 'segunda terminación del mismo empleado', 'ya tiene una terminación', res);

  -- 7. B-013: préstamo con asiento
  pid := public.registrar_prestamo_empleado(emp, 6000, 1000, current_date, banco, true, '[SINT] c3');
  SELECT format('asiento %s, débito %s en %s', (a.total_debito = a.total_credito)::text, l.debito, cc.codigo) INTO res
    FROM public.prestamos_empleado p JOIN public.asientos_contables a ON a.id = p.asiento_id
    JOIN public.asiento_lineas l ON l.asiento_id = a.id AND l.debito > 0 JOIN public.cuentas_contables cc ON cc.id = l.cuenta_id WHERE p.id = pid;
  INSERT INTO _r VALUES (7, 'préstamo: asiento débito Préstamos a Empleados', 'asiento true, débito 6000.00 en 1.1.02.02', res);
  BEGIN INSERT INTO public.prestamos_empleado (tenant_id, empleado_id, monto_original, saldo, cuota) VALUES (t, emp, 1, 1, 1); res := 'PERMITIDO';
  EXCEPTION WHEN OTHERS THEN res := left(SQLERRM, 60); END;
  INSERT INTO _r VALUES (8, 'préstamo creado sin la función (sin asiento)', 'permission denied', res);
  BEGIN PERFORM public.registrar_prestamo_empleado(emp, 100, 200, current_date, banco, true, NULL); res := 'PERMITIDO';
  EXCEPTION WHEN OTHERS THEN res := left(SQLERRM, 60); END;
  INSERT INTO _r VALUES (9, 'cuota mayor que el monto', 'no superar el monto', res);

  -- 10. nómina con descuento de préstamo: asiento cuadrado y crédito a 1.1.02.02
  INSERT INTO public.nominas (tenant_id, nombre, forma_pago, periodo_inicio, periodo_fin, fecha_pago)
    VALUES (t, '[SINT] C3 nómina', 'mensual', date_trunc('month', current_date)::date, (date_trunc('month', current_date) + interval '1 month - 1 day')::date, current_date)
    RETURNING id INTO nom;
  PERFORM public.procesar_nomina(nom);
  ase := public.cerrar_nomina(nom);
  SELECT format('cuadra %s, préstamos %s', (a.total_debito = a.total_credito AND (SELECT sum(debito) = sum(credito) FROM public.asiento_lineas WHERE asiento_id = ase))::text,
    ((SELECT sum(l.credito) FROM public.asiento_lineas l JOIN public.cuentas_contables cc ON cc.id = l.cuenta_id WHERE l.asiento_id = ase AND cc.codigo = '1.1.02.02') > 0)::text)
    INTO res FROM public.asientos_contables a WHERE a.id = ase;
  INSERT INTO _r VALUES (10, 'nómina con préstamo: asiento cuadrado', 'cuadra true, préstamos true', res);

  -- 11-12. B-060: escala del año del período; si falta, la más reciente con aviso
  INSERT INTO public.nominas (tenant_id, nombre, forma_pago, periodo_inicio, periodo_fin, fecha_pago)
    VALUES (t, '[SINT] C3 futura', 'mensual', '2031-01-01', '2031-01-31', '2031-01-31') RETURNING id INTO nom;
  PERFORM public.procesar_nomina(nom);
  SELECT coalesce(aviso_isr, 'sin aviso') INTO res FROM public.nominas WHERE id = nom;
  INSERT INTO _r VALUES (11, 'período sin escala del año', 'No hay escala de ISR de 2031', res);
  SELECT format('%s empleados con ISR > 0', count(*) FILTER (WHERE isr > 0)) INTO res FROM public.nomina_detalle WHERE nomina_id = nom;
  INSERT INTO _r VALUES (12, 'la escala de respaldo calcula ISR (antes 0)', 'empleados con ISR', CASE WHEN res LIKE '0 %' THEN 'ISR 0' ELSE res END);
  SELECT coalesce(aviso_isr, 'sin aviso') INTO res FROM public.nominas WHERE nombre = '[SINT] C3 nómina' AND tenant_id = t;
  INSERT INTO _r VALUES (13, 'período con escala del año', 'sin aviso', res);
  EXECUTE 'RESET ROLE';
END $$;

-- 14-15. B-048: pago de un gasto a crédito con retención, limitado al neto
DO $$
DECLARE
  t uuid := (SELECT tenant_id FROM public.profiles WHERE id = 'a0000000-0000-4000-8000-000000000001');
  g uuid; banco uuid; res text;
BEGIN
  SELECT id INTO banco FROM public.cuentas_contables WHERE tenant_id = t AND codigo = '1.1.01.02';
  SELECT id INTO g FROM public.gastos WHERE tenant_id = t AND condicion_pago = 'credito' AND isr_retenido > 0 AND estado = 'pendiente' LIMIT 1;
  PERFORM pg_temp.como('a0000000-0000-4000-8000-000000000001');
  BEGIN PERFORM public.registrar_pago_gasto(g, (SELECT total - monto_pagado FROM public.gastos WHERE id = g), banco, current_date, 'transferencia'); res := 'PERMITIDO';
  EXCEPTION WHEN OTHERS THEN res := left(SQLERRM, 60); END;
  INSERT INTO _r VALUES (14, 'pagar el total bruto con retención', 'excede el saldo neto', res);
  PERFORM public.registrar_pago_gasto(g, (SELECT total - isr_retenido - itbis_retenido - monto_pagado FROM public.gastos WHERE id = g), banco, current_date, 'transferencia');
  INSERT INTO _r VALUES (15, 'pagar el neto deja el gasto pagado', 'pagado', (SELECT estado::text FROM public.gastos WHERE id = g));
  EXECUTE 'RESET ROLE';
END $$;

SELECT n, caso, esperado, resultado,
  CASE WHEN position(lower(esperado) in lower(coalesce(resultado, ''))) > 0 THEN 'OK' ELSE 'FALLA' END AS veredicto
FROM _r ORDER BY n;
ROLLBACK;
