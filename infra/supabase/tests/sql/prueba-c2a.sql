-- C2a: reglas de edición de facturas y de cobros (B-024, B-032, B-021). Todo se deshace (ROLLBACK).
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
  cli uuid := (SELECT id FROM public.clientes WHERE tenant_id = t ORDER BY created_at LIMIT 1);
  cli_ajeno uuid := (SELECT id FROM public.clientes WHERE tenant_id <> t ORDER BY created_at LIMIT 1);
  pend uuid := (SELECT f.id FROM public.facturas f WHERE f.tenant_id = t AND f.estado = 'pendiente' AND f.monto_pagado = 0
                AND NOT EXISTS (SELECT 1 FROM public.cobros c WHERE c.factura_id = f.id) ORDER BY f.ncf LIMIT 1);
  con_cobro uuid := (SELECT c.factura_id FROM public.cobros c JOIN public.facturas f ON f.id = c.factura_id
                     WHERE c.tenant_id = t AND c.estado = 'activo' AND f.estado = 'pendiente' ORDER BY f.ncf LIMIT 1);
  pagada uuid := (SELECT id FROM public.facturas WHERE tenant_id = t AND estado = 'pagada' ORDER BY ncf LIMIT 1);
  -- C5d: orden determinista (con los índices nuevos el plan cambió y LIMIT 1 sin ORDER BY daba otro cobro)
  cob uuid := (SELECT c.id FROM public.cobros c JOIN public.facturas f ON f.id = c.factura_id
               WHERE c.tenant_id = t AND c.estado = 'activo' ORDER BY f.ncf, c.monto, c.fecha LIMIT 1);
  lineas jsonb := '[{"descripcion":"[SINT] c2a","cantidad":1,"precio":100,"tasa_itbis":18}]';
  c record; res text;
BEGIN
  FOR c IN SELECT * FROM (VALUES
    (1, 'editar factura con cobros',              'tiene cobros',        format('SELECT public.actualizar_factura(%L, (SELECT cliente_id FROM public.facturas WHERE id=%L), %L, (SELECT fecha FROM public.facturas WHERE id=%L), %L, 0, %L::jsonb, NULL)', con_cobro, con_cobro, 'credito', con_cobro, 'monto', lineas)),
    (2, 'editar factura moviéndola de mes',       'mismo mes',           format('SELECT public.actualizar_factura(%L, %L, %L, (SELECT fecha FROM public.facturas WHERE id=%L) + 40, %L, 0, %L::jsonb, NULL)', pend, cli, 'credito', pend, 'monto', lineas)),
    (3, 'editar factura con cliente de otra empresa', 'Cliente no encontrado', format('SELECT public.actualizar_factura(%L, %L, %L, (SELECT fecha FROM public.facturas WHERE id=%L), %L, 0, %L::jsonb, NULL)', pend, cli_ajeno, 'credito', pend, 'monto', lineas)),
    (4, 'editar factura sin cobros, mismo mes',   'PERMITIDO',           format('SELECT public.actualizar_factura(%L, %L, %L, (SELECT fecha FROM public.facturas WHERE id=%L), %L, 0, %L::jsonb, NULL)', pend, cli, 'credito', pend, 'monto', lineas)),
    (5, 'pago inicial con 4 parámetros',          'PERMITIDO',           format('SELECT public.registrar_cobro(%L, 10, %L, current_date)', pend, 'Pago inicial')),
    (6, 'cobro negativo',                         'mayor que cero',      format('SELECT public.registrar_cobro(%L, -5, %L, current_date)', pend, 'efectivo')),
    (7, 'cobro mayor que el saldo',               'excede el saldo',     format('SELECT public.registrar_cobro(%L, 999999, %L, current_date)', pend, 'efectivo')),
    (8, 'cobro de una factura ya pagada',         'ya está pagada',      format('SELECT public.registrar_cobro(%L, 1, %L, current_date)', pagada, 'efectivo')),
    (9, 'editar cobro a un importe mayor que el saldo', 'excede el saldo', format('SELECT public.editar_cobro(%L, 999999, current_date, %L, NULL, NULL)', cob, 'efectivo'))
  ) v(n, caso, esperado, sql) LOOP
    res := NULL;
    BEGIN
      PERFORM pg_temp.como(ADMIN);
      EXECUTE c.sql;
      res := 'PERMITIDO';
      EXECUTE 'RESET ROLE';
      RAISE EXCEPTION 'deshacer' USING ERRCODE = 'P0099';
    EXCEPTION
      WHEN SQLSTATE 'P0099' THEN NULL;
      WHEN OTHERS THEN res := left(SQLERRM, 70);
    END;
    EXECUTE 'RESET ROLE';
    INSERT INTO _r VALUES (c.n, c.caso, c.esperado, res);
  END LOOP;

  -- cuenta según el método: transferencia → Banco Principal (1.1.01.02), efectivo → Caja General (1.1.01.01)
  BEGIN
    PERFORM pg_temp.como(ADMIN);
    PERFORM public.registrar_cobro(pend, 1, 'transferencia', current_date, NULL, NULL);
    PERFORM public.registrar_cobro(pend, 1, 'efectivo', current_date, NULL, NULL);
    EXECUTE 'RESET ROLE';
    SELECT string_agg(cc.codigo || ' ' || c2.metodo, ', ' ORDER BY c2.metodo) INTO res
      FROM public.cobros c2 JOIN public.asiento_lineas li ON li.asiento_id = c2.asiento_id AND li.debito > 0
      JOIN public.cuentas_contables cc ON cc.id = li.cuenta_id
      WHERE c2.factura_id = pend AND c2.metodo IN ('transferencia', 'efectivo');
    RAISE EXCEPTION 'deshacer' USING ERRCODE = 'P0099';
  EXCEPTION WHEN SQLSTATE 'P0099' THEN NULL; WHEN OTHERS THEN res := 'error: ' || left(SQLERRM, 60); END;
  EXECUTE 'RESET ROLE';
  INSERT INTO _r VALUES (10, 'cuenta del cobro según el método', 'efectivo 1.1.01.01, transferencia 1.1.01.02', res);
END $$;

SELECT n, caso, esperado, resultado,
  CASE WHEN position(lower(esperado) in lower(resultado)) > 0
         OR (n = 10 AND resultado = '1.1.01.01 efectivo, 1.1.01.02 transferencia') THEN 'OK' ELSE 'FALLA' END AS veredicto
FROM _r ORDER BY n;
SELECT 'versiones de registrar_cobro' AS control, count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname = 'public' AND p.proname = 'registrar_cobro';
-- API pública (service_role): mismas validaciones que la app
SET LOCAL ROLE service_role;
DO $$
DECLARE t uuid := (SELECT tenant_id FROM public.profiles WHERE id = 'a0000000-0000-4000-8000-000000000001');
  pend uuid := (SELECT id FROM public.facturas WHERE tenant_id = t AND estado = 'pendiente' ORDER BY ncf LIMIT 1); r1 text; r2 text;
BEGIN
  BEGIN PERFORM public.registrar_cobro_api(t, pend, -1, 'efectivo', current_date); r1 := 'PERMITIDO'; EXCEPTION WHEN OTHERS THEN r1 := left(SQLERRM, 45); END;
  BEGIN PERFORM public.registrar_cobro_api(t, pend, 999999, 'efectivo', current_date); r2 := 'PERMITIDO'; EXCEPTION WHEN OTHERS THEN r2 := left(SQLERRM, 45); END;
  CREATE TEMP TABLE _api AS SELECT r1 AS api_negativo, r2 AS api_supera_saldo;
END $$;
RESET ROLE;
SELECT * FROM _api;

-- Reparación de cobros sin asiento (B-021): un cobro sintético por transferencia sin asiento recibe uno cuadrado a Banco
DO $$
DECLARE t uuid := (SELECT tenant_id FROM public.profiles WHERE id = 'a0000000-0000-4000-8000-000000000001');
  fac uuid := (SELECT id FROM public.facturas WHERE tenant_id = t AND estado = 'pendiente' ORDER BY ncf LIMIT 1);
BEGIN
  INSERT INTO public.cobros (id, tenant_id, factura_id, fecha, monto, metodo, asiento_id)
  VALUES ('c2a00000-0000-4000-8000-000000000001', t, fac, current_date, 25, 'transferencia', NULL);
END $$;
SELECT public.reparar_asientos_cobros() AS recreados;
SELECT (c.asiento_id IS NOT NULL) AS tiene_asiento,
       (SELECT cc.codigo FROM public.asiento_lineas li JOIN public.cuentas_contables cc ON cc.id = li.cuenta_id WHERE li.asiento_id = c.asiento_id AND li.debito > 0) AS cuenta_debito,
       (SELECT sum(debito) = sum(credito) FROM public.asiento_lineas WHERE asiento_id = c.asiento_id) AS cuadrado,
       (SELECT count(*) FROM public.logs_auditoria WHERE registro_id = c.id AND accion = 'reparar_asiento_cobro') AS en_auditoria,
       public.reparar_asientos_cobros() AS segunda_pasada
  FROM public.cobros c WHERE c.id = 'c2a00000-0000-4000-8000-000000000001';
SELECT r.rol, has_function_privilege(r.rol, 'public.reparar_asientos_cobros()', 'EXECUTE') AS puede_reparar
FROM (VALUES ('anon'), ('authenticated'), ('service_role')) r(rol) ORDER BY 1;
ROLLBACK;
