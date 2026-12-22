-- Pruebas de B-015 sobre los fixtures sintéticos. Todo se deshace (ROLLBACK).
\set ON_ERROR_STOP 1
BEGIN;
SELECT set_config('fx.cta_alfa', (SELECT id::text FROM public.cuentas_contables WHERE codigo='1.1.01.02'
  AND tenant_id=(SELECT tenant_id FROM public.profiles WHERE id='a0000000-0000-4000-8000-000000000001')), true) AS _a \gset
SELECT set_config('fx.cta_beta', (SELECT id::text FROM public.cuentas_contables WHERE codigo='1.1.01.02'
  AND tenant_id=(SELECT tenant_id FROM public.profiles WHERE id='b0000000-0000-4000-8000-000000000001')), true) AS _b \gset

CREATE TEMP TABLE _r (n int, caso text, esperado text, resultado text, monto_pagado_tras numeric, estado_tras text, asiento_cuadra boolean);
GRANT ALL ON _r TO authenticated, anon;

DO $$
DECLARE c record; res text; mp numeric; est text; cuadra boolean;
  alfa text := current_setting('fx.cta_alfa'); beta text := current_setting('fx.cta_beta');
  g text := 'a6000000-0000-4000-8000-000000000003';  -- gasto de Alfa a crédito, total 3000, pagado 0
BEGIN
  FOR c IN SELECT * FROM (VALUES
    (1, 'admin.alfa paga su gasto (cuenta de Alfa)',          'PERMITIDO',            'authenticated', 'a0000000-0000-4000-8000-000000000001', alfa, 1000::numeric),
    (2, 'contador.alfa paga su gasto',                         'PERMITIDO',            'authenticated', 'a0000000-0000-4000-8000-000000000002', alfa, 3000),
    (3, 'agente.alfa paga gasto de su empresa',                'Sin permiso',          'authenticated', 'a0000000-0000-4000-8000-000000000003', alfa, 100),
    (4, 'admin.beta paga gasto de ALFA (cuenta de Alfa)',      'Gasto no encontrado',  'authenticated', 'b0000000-0000-4000-8000-000000000001', alfa, 100),
    (5, 'admin.beta paga gasto de ALFA (cuenta de Beta)',      'Gasto no encontrado',  'authenticated', 'b0000000-0000-4000-8000-000000000001', beta, 100),
    (6, 'admin.alfa paga con cuenta de BETA',                  'Cuenta de pago no encontrada', 'authenticated', 'a0000000-0000-4000-8000-000000000001', beta, 100),
    (7, 'sesión sin usuario (rol authenticated, sin sub)',     'No autenticado',       'authenticated', NULL, alfa, 100),
    (8, 'ANÓNIMO (rol anon, sin cuenta)',                      'permission denied',    'anon', NULL, alfa, 100),
    (9, 'admin.alfa monto negativo',                           'Monto inválido',       'authenticated', 'a0000000-0000-4000-8000-000000000001', alfa, -500),
    (10,'admin.alfa paga más que el saldo',                    'Pago excede saldo',    'authenticated', 'a0000000-0000-4000-8000-000000000001', alfa, 5000)
  ) v(n, caso, esperado, rol, uid, cta, monto) LOOP
    res := NULL; mp := NULL; est := NULL; cuadra := NULL;
    BEGIN
      PERFORM set_config('request.jwt.claims',
        CASE WHEN c.uid IS NULL THEN json_build_object('role', c.rol)::text
             ELSE json_build_object('sub', c.uid, 'role', c.rol, 'aal', 'aal1')::text END, true);
      EXECUTE format('SET LOCAL ROLE %I', c.rol);
      PERFORM public.registrar_pago_gasto(g::uuid, c.monto, c.cta::uuid, current_date, 'Transferencia');
      EXECUTE 'RESET ROLE';
      SELECT monto_pagado, estado::text INTO mp, est FROM public.gastos WHERE id = g::uuid;
      SELECT bool_and(d = 0) INTO cuadra FROM (
        SELECT sum(l.debito) - sum(l.credito) AS d FROM public.asientos_contables a JOIN public.asiento_lineas l ON l.asiento_id = a.id
        WHERE a.origen = 'pago_gasto' AND a.origen_id = g::uuid GROUP BY a.id) s;
      res := 'PERMITIDO';
      RAISE EXCEPTION 'deshacer' USING ERRCODE = 'P0099';
    EXCEPTION
      WHEN SQLSTATE 'P0099' THEN NULL;
      WHEN OTHERS THEN res := 'denegado: ' || left(SQLERRM, 60);
    END;
    EXECUTE 'RESET ROLE';
    INSERT INTO _r VALUES (c.n, c.caso, c.esperado, res, mp, est, cuadra);
  END LOOP;
END $$;

SELECT n, caso, esperado, resultado,
  CASE WHEN position(lower(esperado) in lower(resultado)) > 0 THEN 'OK' ELSE 'FALLA' END AS veredicto,
  monto_pagado_tras, estado_tras, asiento_cuadra
FROM _r ORDER BY n;
SELECT 'control: monto_pagado real del gasto tras las pruebas' AS control, monto_pagado FROM public.gastos WHERE id = 'a6000000-0000-4000-8000-000000000003';
ROLLBACK;
