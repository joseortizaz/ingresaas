-- C1b: matriz de permisos de las funciones de escritura (B-014, B-052, B-020). Todo se deshace (ROLLBACK).
-- Cada caso llama a la función como un usuario y se deshace. "Sin permiso" = denegado por rol; cualquier otro
-- resultado (PERMITIDO o un error de negocio posterior) significa que pasó la comprobación de permisos.
\set ON_ERROR_STOP 1
BEGIN;
CREATE OR REPLACE FUNCTION pg_temp.como(uid text, aal text DEFAULT 'aal1') RETURNS void LANGUAGE plpgsql AS $f$
BEGIN PERFORM set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated', 'aal', aal)::text, true); EXECUTE 'SET LOCAL ROLE authenticated'; END $f$;

CREATE TEMP TABLE _r (n int, quien text, llamada text, esperado text, resultado text);
GRANT ALL ON _r TO authenticated;

DO $$
DECLARE
  ADMIN text := 'a0000000-0000-4000-8000-000000000001'; CONT text := 'a0000000-0000-4000-8000-000000000002';
  AGEN text := 'a0000000-0000-4000-8000-000000000003';
  t_alfa uuid := (SELECT tenant_id FROM public.profiles WHERE id = 'a0000000-0000-4000-8000-000000000001');
  fac uuid := (SELECT id FROM public.facturas WHERE tenant_id = t_alfa AND estado = 'pendiente' ORDER BY ncf LIMIT 1);
  cob uuid := (SELECT id FROM public.cobros WHERE tenant_id = t_alfa ORDER BY fecha LIMIT 1);
  nom uuid := (SELECT id FROM public.nominas WHERE tenant_id = t_alfa ORDER BY created_at LIMIT 1);
  emp uuid := (SELECT id FROM public.empleados WHERE tenant_id = t_alfa ORDER BY created_at LIMIT 1);
  prod uuid := (SELECT id FROM public.productos WHERE tenant_id = t_alfa ORDER BY created_at LIMIT 1);
  c record; res text;
BEGIN
  FOR c IN SELECT * FROM (VALUES
    (1,  'agente',   AGEN, 'anular_factura',                 'Sin permiso', format('SELECT public.anular_factura(%L, %L)', fac, '[SINT] prueba')),
    (2,  'contador', CONT, 'anular_factura',                 'pasa',        format('SELECT public.anular_factura(%L, %L)', fac, '[SINT] prueba')),
    (3,  'agente',   AGEN, 'cerrar_factura',                 'Sin permiso', format('SELECT public.cerrar_factura(%L, %L)', fac, '[SINT] prueba')),
    (4,  'admin',    ADMIN,'cerrar_factura',                 'pasa',        format('SELECT public.cerrar_factura(%L, %L)', fac, '[SINT] prueba')),
    (5,  'agente',   AGEN, 'registrar_cobro',                'pasa',        format('SELECT public.registrar_cobro(%L, 1, %L, current_date, NULL::uuid, NULL::text)', fac, 'efectivo')),
    (6,  'contador', CONT, 'registrar_cobro (pago inicial)', 'pasa',        format('SELECT public.registrar_cobro(%L, 1, %L, current_date, NULL::uuid, NULL::text)', fac, 'efectivo')),
    (7,  'contador', CONT, 'anular_cobro',                   'pasa',        format('SELECT public.anular_cobro(%L, %L)', cob, '[SINT] prueba')),
    (8,  'agente',   AGEN, 'editar_cobro',                   'pasa',        format('SELECT public.editar_cobro(%L, 1, current_date, %L, NULL::uuid, NULL::text)', cob, 'efectivo')),
    (9,  'agente',   AGEN, 'procesar_nomina',                'Sin permiso', format('SELECT public.procesar_nomina(%L)', nom)),
    (10, 'agente',   AGEN, 'cerrar_nomina',                  'Sin permiso', format('SELECT public.cerrar_nomina(%L)', nom)),
    (11, 'agente',   AGEN, 'registrar_pago_nomina',          'Sin permiso', format('SELECT public.registrar_pago_nomina(%L, %L)', nom, '1.1.01.01')),
    (12, 'agente',   AGEN, 'generar_regalia_pascual',        'Sin permiso', 'SELECT public.generar_regalia_pascual(2026)'),
    (13, 'agente',   AGEN, 'registrar_terminacion',          'Sin permiso', format('SELECT public.registrar_terminacion(%L, %L, current_date, 0, NULL)', emp, 'dimision')),
    (14, 'contador', CONT, 'procesar_nomina',                'pasa',        format('SELECT public.procesar_nomina(%L)', nom)),
    (15, 'agente',   AGEN, 'actualizar_gasto (rol)',         'Sin permiso', 'SELECT public.actualizar_gasto(NULL::uuid, NULL::date, NULL::uuid, NULL::text, NULL::tipo_ncf_compra, NULL::categoria_gasto_606, NULL::text, NULL::uuid, NULL::condicion_pago, NULL::date, NULL::numeric, NULL::numeric, NULL::numeric, NULL::numeric, NULL::numeric, NULL::uuid, NULL::text)'),
    (16, 'agente',   AGEN, 'registrar_movimiento_inventario','pasa',        format('SELECT public.registrar_movimiento_inventario(%L, %L, 1, %L, current_date)', prod, 'entrada', '[SINT] prueba')),
    (17, 'agente',   AGEN, 'crear_factura',                  'pasa',        $q$SELECT public.crear_factura('a2000000-0000-4000-8000-000000000001','B02','contado',current_date,'monto',0,'[{"descripcion":"x","cantidad":1,"precio":1,"tasa_itbis":0}]'::jsonb,NULL)$q$),
    (18, 'contador', CONT, 'generar_facturas_recurrentes',   'Sin permiso', 'SELECT public.generar_facturas_recurrentes()'),
    (19, 'admin',    ADMIN,'generar_facturas_recurrentes',   'pasa',        'SELECT public.generar_facturas_recurrentes()')
  ) v(n, quien, uid, llamada, esperado, sql) LOOP
    res := NULL;
    BEGIN
      PERFORM pg_temp.como(c.uid);
      EXECUTE c.sql;
      res := 'PERMITIDO';
      EXECUTE 'RESET ROLE';
      RAISE EXCEPTION 'deshacer' USING ERRCODE = 'P0099';
    EXCEPTION
      WHEN SQLSTATE 'P0099' THEN NULL;
      WHEN OTHERS THEN res := left(SQLERRM, 60);
    END;
    EXECUTE 'RESET ROLE';
    INSERT INTO _r VALUES (c.n, c.quien, c.llamada, c.esperado, res);
  END LOOP;
END $$;

SELECT n, quien, llamada, esperado,
  CASE WHEN esperado = 'Sin permiso' THEN resultado ELSE CASE WHEN resultado = 'Sin permiso' THEN 'Sin permiso' ELSE 'pasa' END END AS resultado,
  CASE WHEN (esperado = 'Sin permiso') = (resultado = 'Sin permiso') THEN 'OK' ELSE 'FALLA' END AS veredicto
FROM _r ORDER BY n;
ROLLBACK;
