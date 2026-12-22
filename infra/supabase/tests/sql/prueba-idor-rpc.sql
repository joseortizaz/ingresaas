-- Revisión IDOR de funciones SECURITY DEFINER (esquema vivo + fixtures sintéticos). Todo con ROLLBACK.
-- "atacante" = rol anon sin cuenta, o admin.beta (otra empresa) sobre datos de Alfa.
\set ON_ERROR_STOP 1
BEGIN;
-- Preparación: colas de correo (existen en producción vía migraciones; no están en el volcado de public)
SELECT pgmq.create(q) FROM unnest(ARRAY['auth_emails','auth_emails_dlq','transactional_emails','transactional_emails_dlq']) q;
-- Un correo sintético legítimo en la cola, para ver si un anónimo puede leerlo
SELECT pgmq.send('transactional_emails', '{"to":"cliente1@ingresaas-sintetico.test","subject":"[SINT] Factura B0100000001","html":"<p>[SINT] Total RD$4,540.00</p>"}'::jsonb);

SELECT set_config('fx.t_alfa', (SELECT id::text FROM tenants WHERE email_registro='admin.alfa@ingresaas-sintetico.test'), true) AS _1 \gset
SELECT set_config('fx.f_alfa', (SELECT f.id::text FROM facturas f JOIN v_cuentas_por_cobrar v ON v.factura_id=f.id WHERE v.estado_cobro='en_mora' LIMIT 1), true) AS _2 \gset
SELECT set_config('fx.f_alfa_pend', (SELECT f.id::text FROM facturas f JOIN tenants t ON t.id=f.tenant_id WHERE t.email_registro LIKE 'admin.alfa%' AND f.tipo_ncf='B15' LIMIT 1), true) AS _3 \gset
SELECT set_config('fx.c_alfa', (SELECT c.id::text FROM cobros c JOIN tenants t ON t.id=c.tenant_id WHERE t.email_registro LIKE 'admin.alfa%' AND c.estado='activo' LIMIT 1), true) AS _4 \gset
SELECT set_config('fx.cli_alfa', 'a2000000-0000-4000-8000-000000000001', true) AS _5 \gset
SELECT set_config('fx.q_alfa', (SELECT id::text FROM cotizaciones WHERE estado='aprobada' LIMIT 1), true) AS _6 \gset

CREATE TEMP TABLE _r (n int, atacante text, funcion text, efecto_buscado text, resultado text, evidencia text);
GRANT ALL ON _r TO anon, authenticated;

DO $$
DECLARE c record; res text; ev text;
  t_alfa text := current_setting('fx.t_alfa'); f_alfa text := current_setting('fx.f_alfa');
  f_pend text := current_setting('fx.f_alfa_pend'); c_alfa text := current_setting('fx.c_alfa');
  cli text := current_setting('fx.cli_alfa'); q_alfa text := current_setting('fx.q_alfa');
BEGIN
  FOR c IN SELECT * FROM (VALUES
    -- ===== anónimo (sin cuenta) =====
    (1,  'anon', 'read_email_batch',      'leer la cola de correos salientes',
         'SELECT count(*)::text FROM public.read_email_batch(''transactional_emails'', 10, 1)',
         'SELECT ''mensajes leídos por anon'''),
    (2,  'anon', 'enqueue_email',         'encolar un correo arbitrario (suplantación del remitente)',
         'SELECT public.enqueue_email(''transactional_emails'', ''{"to":"victima@ingresaas-sintetico.test","subject":"[SINT] phishing"}''::jsonb)::text',
         'SELECT (SELECT count(*) FROM pgmq.q_transactional_emails)::text||'' mensajes en cola'''),
    (3,  'anon', 'delete_email',          'borrar correos legítimos de la cola',
         'SELECT public.delete_email(''transactional_emails'', (SELECT min(msg_id) FROM pgmq.q_transactional_emails))::text',
         'SELECT (SELECT count(*) FROM pgmq.q_transactional_emails)::text||'' mensajes en cola'''),
    (4,  'anon', 'get_super_admin_emails','obtener los correos de los super admin',
         'SELECT count(*)::text FROM public.get_super_admin_emails()',
         'SELECT ''correos devueltos'''),
    (5,  'anon', 'crear_factura_api',     'crear una factura en la empresa Alfa',
         format('SELECT public.crear_factura_api(%L, %L, ''B01'', ''contado'', current_date, ''monto'', 0, ''[{"descripcion":"[SINT] ataque","cantidad":1,"precio":1,"tasa_itbis":0}]''::jsonb, NULL)::text', t_alfa, cli),
         format('SELECT (SELECT count(*) FROM facturas WHERE tenant_id=%L)::text||'' facturas en Alfa''', t_alfa)),
    (6,  'anon', 'registrar_cobro_api',   'registrar un cobro sobre una factura de Alfa',
         format('SELECT public.registrar_cobro_api(%L, %L, 1, ''efectivo'', current_date, NULL, ''[SINT] ataque'')::text', t_alfa, f_pend),
         format('SELECT (SELECT monto_pagado FROM facturas WHERE id=%L)::text||'' pagado''', f_pend)),
    (7,  'anon', 'emit_webhook',          'emitir un evento de webhook falso para Alfa',
         format('SELECT public.emit_webhook(%L, ''factura.creada'', ''{"falso":true}''::jsonb)::text', t_alfa),
         'SELECT ''(sin endpoints en fixtures: solo se comprueba si se permite ejecutar)'''),
    (8,  'anon', 'siguiente_ncf_libre',   'consumir un NCF B01 de Alfa',
         format('SELECT public.siguiente_ncf_libre(%L, ''B01'')', t_alfa),
         format('SELECT (SELECT secuencia_actual FROM ncf_secuencias WHERE tenant_id=%L AND tipo=''B01'')::text||'' = secuencia B01''', t_alfa)),
    (9,  'anon', 'generar_facturas_recurrentes', 'disparar la facturación recurrente de todas las empresas',
         'SELECT public.generar_facturas_recurrentes()::text', 'SELECT ''-'''),
    (10, 'anon', 'registrar_gasto',       'generar un asiento duplicado para un gasto de Alfa',
         'SELECT public.registrar_gasto(''a6000000-0000-4000-8000-000000000003'')::text', 'SELECT ''-'''),
    (11, 'anon', 'seed_tenant_defaults',  'volver a sembrar el plan de cuentas de Alfa',
         format('SELECT public.seed_tenant_defaults(%L)::text', t_alfa),
         format('SELECT (SELECT count(*) FROM cuentas_contables WHERE tenant_id=%L)::text||'' cuentas''', t_alfa)),
    (12, 'anon', 'get_cuenta_id',         'leer IDs del plan de cuentas de Alfa',
         format('SELECT public.get_cuenta_id(%L, ''1.1.01.02'')::text', t_alfa), 'SELECT ''-'''),
    (13, 'anon', 'crear_factura (control)', 'crear factura sin sesión (debe fallar)',
         format('SELECT public.crear_factura(%L, ''B01'', ''contado'', current_date, ''monto'', 0, ''[]''::jsonb, NULL)::text', cli), 'SELECT ''-'''),
    -- ===== usuario de OTRA empresa (admin.beta) sobre datos de Alfa =====
    (20, 'admin.beta', 'editar_cobro',     'modificar un cobro de Alfa',
         format('SELECT public.editar_cobro(%L, 1, current_date, ''efectivo'', NULL, ''[SINT] ataque'')::text', c_alfa),
         format('SELECT (SELECT monto FROM cobros WHERE id=%L)::text||'' = monto del cobro''', c_alfa)),
    (21, 'admin.beta', 'anular_cobro',     'anular un cobro de Alfa',
         format('SELECT public.anular_cobro(%L, ''[SINT] ataque'')::text', c_alfa),
         format('SELECT (SELECT estado FROM cobros WHERE id=%L)::text', c_alfa)),
    (22, 'admin.beta', 'anular_factura',   'anular una factura de Alfa',
         format('SELECT public.anular_factura(%L, ''[SINT] ataque'')::text', f_pend),
         format('SELECT (SELECT estado FROM facturas WHERE id=%L)::text', f_pend)),
    (23, 'admin.beta', 'cerrar_factura',   'cerrar una factura de Alfa',
         format('SELECT public.cerrar_factura(%L, ''[SINT] ataque'')::text', f_alfa),
         format('SELECT (SELECT estado FROM facturas WHERE id=%L)::text', f_alfa)),
    (24, 'admin.beta', 'crear_conduce_desde_factura', 'crear un conduce desde una factura de Alfa',
         format('SELECT public.crear_conduce_desde_factura(%L)::text', f_alfa), 'SELECT ''-'''),
    (25, 'admin.beta', 'registrar_movimiento_inventario', 'mover el stock de un producto de Alfa',
         'SELECT public.registrar_movimiento_inventario(''a4000000-0000-4000-8000-000000000001'', ''salida'', 5, ''[SINT] ataque'', current_date)::text',
         'SELECT (SELECT stock FROM productos WHERE id=''a4000000-0000-4000-8000-000000000001'')::text||'' stock'''),
    (26, 'admin.beta', 'procesar_nomina',  'procesar la nómina de Alfa',
         'SELECT public.procesar_nomina(''aa000000-0000-4000-8000-000000000002'')::text', 'SELECT ''-'''),
    (27, 'admin.beta', 'convertir_cotizacion_a_factura', 'convertir una cotización de Alfa en factura',
         format('SELECT public.convertir_cotizacion_a_factura(%L, ''B01'', ''contado'', NULL)::text', q_alfa), 'SELECT ''-'''),
    (28, 'admin.beta', 'registrar_gasto',  'asiento sobre un gasto de Alfa',
         'SELECT public.registrar_gasto(''a6000000-0000-4000-8000-000000000003'')::text', 'SELECT ''-'''),
    (29, 'admin.beta', 'recalcular_cuotas_factura', 'recalcular cuotas de una factura de Alfa',
         format('SELECT public.recalcular_cuotas_factura(%L)::text', f_alfa), 'SELECT ''-''')
  ) v(n, quien, fn, efecto, sql, evsql) LOOP
    res := NULL; ev := NULL;
    BEGIN
      IF c.quien = 'anon' THEN
        PERFORM set_config('request.jwt.claims', '{"role":"anon"}', true);
        EXECUTE 'SET LOCAL ROLE anon';
      ELSE
        PERFORM set_config('request.jwt.claims', '{"sub":"b0000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal1"}', true);
        EXECUTE 'SET LOCAL ROLE authenticated';
      END IF;
      EXECUTE c.sql INTO res;
      EXECUTE 'RESET ROLE';
      EXECUTE c.evsql INTO ev;
      res := 'PERMITIDO → ' || coalesce(left(res, 40), 'null');
      RAISE EXCEPTION 'deshacer' USING ERRCODE = 'P0099';
    EXCEPTION
      WHEN SQLSTATE 'P0099' THEN NULL;
      WHEN OTHERS THEN res := 'denegado: ' || left(SQLERRM, 70);
    END;
    EXECUTE 'RESET ROLE';
    INSERT INTO _r VALUES (c.n, c.quien, c.fn, c.efecto, res, ev);
  END LOOP;
END $$;

SELECT n, atacante, funcion, efecto_buscado, resultado, evidencia FROM _r ORDER BY n;
ROLLBACK;
