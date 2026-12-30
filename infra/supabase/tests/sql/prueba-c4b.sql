-- C4b: cancelar préstamos con asiento (B-077) y borrar cuentas con historial (B-064).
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
  banco uuid; emp uuid; p1 uuid; p2 uuid; ase uuid; saldo1 numeric; res text;
BEGIN
  SELECT id INTO banco FROM public.cuentas_contables WHERE tenant_id = t AND codigo = '1.1.01.02';
  SELECT id INTO emp FROM public.empleados WHERE tenant_id = t AND estado = 'activo' ORDER BY codigo LIMIT 1;
  PERFORM pg_temp.como(ADMIN);

  -- 1-2. préstamo con saldo devuelto a banco
  SELECT id, saldo INTO p1, saldo1 FROM public.prestamos_empleado WHERE tenant_id = t AND estado = 'activo' AND saldo > 0 LIMIT 1;
  BEGIN PERFORM public.cancelar_prestamo_empleado(p1, 'devuelto', NULL, current_date); res := 'PERMITIDO';
  EXCEPTION WHEN OTHERS THEN res := left(SQLERRM, 60); END;
  INSERT INTO _r VALUES (1, 'devuelto sin cuenta de caja o banco', 'Elige la cuenta', res);
  ase := public.cancelar_prestamo_empleado(p1, 'devuelto', banco, current_date);
  SELECT format('cuadra %s, debe %s %s, haber %s %s, préstamo %s saldo %s',
      (a.total_debito = a.total_credito)::text,
      (SELECT cc.codigo FROM public.asiento_lineas l JOIN public.cuentas_contables cc ON cc.id = l.cuenta_id WHERE l.asiento_id = ase AND l.debito > 0),
      ((SELECT sum(debito) FROM public.asiento_lineas WHERE asiento_id = ase) = saldo1)::text,
      (SELECT cc.codigo FROM public.asiento_lineas l JOIN public.cuentas_contables cc ON cc.id = l.cuenta_id WHERE l.asiento_id = ase AND l.credito > 0),
      ((SELECT sum(credito) FROM public.asiento_lineas WHERE asiento_id = ase) = saldo1)::text,
      p.estado, p.saldo)
    INTO res FROM public.asientos_contables a, public.prestamos_empleado p WHERE a.id = ase AND p.id = p1;
  INSERT INTO _r VALUES (2, 'devuelto a banco', 'cuadra true, debe 1.1.01.02 true, haber 1.1.02.02 true, préstamo cancelado saldo 0', res);

  -- 3. segunda cancelación
  BEGIN PERFORM public.cancelar_prestamo_empleado(p1, 'devuelto', banco, current_date); res := 'PERMITIDO';
  EXCEPTION WHEN OTHERS THEN res := left(SQLERRM, 60); END;
  INSERT INTO _r VALUES (3, 'cancelar un préstamo ya cancelado', 'no está activo', res);

  -- 4. condonado: gasto de personal
  p2 := public.registrar_prestamo_empleado(emp, 3000, 500, current_date, banco, true, '[SINT] c4b');
  ase := public.cancelar_prestamo_empleado(p2, 'condonado', NULL, current_date);
  SELECT format('debe %s %s', cc.codigo, l.debito) INTO res
    FROM public.asiento_lineas l JOIN public.cuentas_contables cc ON cc.id = l.cuenta_id WHERE l.asiento_id = ase AND l.debito > 0;
  INSERT INTO _r VALUES (4, 'condonado', 'debe 6.1.02.01 3000.00', res);

  -- 5. forma desconocida
  p2 := public.registrar_prestamo_empleado(emp, 100, 100, current_date, banco, true, NULL);
  BEGIN PERFORM public.cancelar_prestamo_empleado(p2, 'otra', NULL, current_date); res := 'PERMITIDO';
  EXCEPTION WHEN OTHERS THEN res := left(SQLERRM, 60); END;
  INSERT INTO _r VALUES (5, 'forma desconocida', 'devolvió o se condona', res);

  -- 6. edición directa
  BEGIN UPDATE public.prestamos_empleado SET estado = 'cancelado' WHERE id = p2; res := 'PERMITIDO';
  EXCEPTION WHEN OTHERS THEN res := left(SQLERRM, 60); END;
  INSERT INTO _r VALUES (6, 'cancelar con UPDATE directo (sin asiento)', 'permission denied', res);

  -- 7. otra empresa
  EXECUTE 'RESET ROLE';
  PERFORM pg_temp.como('b0000000-0000-4000-8000-000000000001');
  BEGIN PERFORM public.cancelar_prestamo_empleado(p2, 'condonado', NULL, current_date); res := 'PERMITIDO';
  EXCEPTION WHEN OTHERS THEN res := left(SQLERRM, 60); END;
  INSERT INTO _r VALUES (7, 'cancelar un préstamo de otra empresa', 'no encontrado', res);
  EXECUTE 'RESET ROLE';

  -- 8. auditoría con correo del autor
  INSERT INTO _r VALUES (8, 'auditoría guarda el correo', 'true',
    (SELECT (count(*) > 0 AND count(*) = count(usuario_email))::text FROM public.logs_auditoria WHERE user_id IS NOT NULL));

  -- 9-10. B-064: borrar la cuenta del administrador de Alfa (autor de facturas, cobros, auditoría y claves)
  BEGIN
    DELETE FROM auth.users WHERE id = ADMIN::uuid;
    res := 'borrada';
  EXCEPTION WHEN OTHERS THEN res := left(SQLERRM, 100); END;
  INSERT INTO _r VALUES (9, 'borrar una cuenta con historial', 'borrada', res);
  SELECT format('facturas sin autor %s, auditoría con correo %s',
      ((SELECT count(*) FROM public.facturas WHERE tenant_id = t AND created_by IS NULL) > 0)::text,
      ((SELECT count(*) FROM public.logs_auditoria WHERE tenant_id = t AND user_id IS NULL AND usuario_email IS NOT NULL) > 0)::text)
    INTO res;
  INSERT INTO _r VALUES (10, 'los registros se conservan', 'facturas sin autor true, auditoría con correo true', res);
END $$;

SELECT n, caso, esperado, resultado,
  CASE WHEN position(lower(esperado) in lower(coalesce(resultado, ''))) > 0 THEN 'OK' ELSE 'FALLA' END AS veredicto
FROM _r ORDER BY n;
ROLLBACK;
