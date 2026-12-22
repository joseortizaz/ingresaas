-- Regresión de flujos legítimos tras B-018/B-019. Todo con ROLLBACK.
\set ON_ERROR_STOP 1
BEGIN;
SELECT pgmq.create(q) FROM unnest(ARRAY['auth_emails','auth_emails_dlq','transactional_emails','transactional_emails_dlq']) q;
SELECT set_config('fx.t_alfa', (SELECT id::text FROM tenants WHERE email_registro='admin.alfa@ingresaas-sintetico.test'), true) AS _1 \gset
SELECT set_config('fx.f_pend', (SELECT f.id::text FROM facturas f JOIN tenants t ON t.id=f.tenant_id WHERE t.email_registro LIKE 'admin.alfa%' AND f.tipo_ncf='B15' LIMIT 1), true) AS _2 \gset
SELECT set_config('fx.c_alfa', (SELECT c.id::text FROM cobros c JOIN tenants t ON t.id=c.tenant_id WHERE t.email_registro LIKE 'admin.alfa%' AND c.estado='activo' ORDER BY c.fecha LIMIT 1), true) AS _3 \gset
-- banco de OTRA empresa (Beta) para probar la validación de banco en editar_cobro
INSERT INTO bancos (id, tenant_id, nombre) SELECT 'b1000000-0000-4000-8000-000000000001', id, '[SINT] Banco de Beta' FROM tenants WHERE email_registro LIKE 'admin.beta%';

INSERT INTO gastos (id, tenant_id, fecha, proveedor_id, concepto, cuenta_gasto_id, subtotal, itbis, total, condicion_pago) SELECT 'a6000000-0000-4000-8000-0000000000ff', t.id, current_date, 'a3000000-0000-4000-8000-000000000001', '[SINT] gasto sin asiento', (SELECT id FROM cuentas_contables WHERE tenant_id=t.id AND codigo='6.1.01'), 100, 0, 100, 'credito' FROM tenants t WHERE t.email_registro LIKE 'admin.alfa%';
CREATE TEMP TABLE _r (n int, quien text, flujo text, esperado text, resultado text);
GRANT ALL ON _r TO anon, authenticated, service_role, supabase_auth_admin;

DO $$
DECLARE c record; res text;
  t_alfa text := current_setting('fx.t_alfa'); f_pend text := current_setting('fx.f_pend'); c_alfa text := current_setting('fx.c_alfa');
BEGIN
  FOR c IN SELECT * FROM (VALUES
    -- servidor (service_role)
    (1, 'service_role', 'enqueue_email', 'OK', 'SELECT public.enqueue_email(''transactional_emails'', ''{"to":"x@ingresaas-sintetico.test"}''::jsonb)::text'),
    (2, 'service_role', 'read_email_batch', 'OK', 'SELECT count(*)::text FROM public.read_email_batch(''transactional_emails'', 10, 1)'),
    (3, 'service_role', 'crear_factura_api', 'OK', format('SELECT public.crear_factura_api(%L, ''a2000000-0000-4000-8000-000000000001'', ''B01'', ''contado'', current_date, ''monto'', 0, ''[{"descripcion":"[SINT] api","cantidad":1,"precio":100,"tasa_itbis":18}]''::jsonb, NULL)::text', t_alfa)),
    (4, 'service_role', 'registrar_cobro_api', 'OK', format('SELECT public.registrar_cobro_api(%L, %L, 10, ''transferencia'', current_date, NULL, ''[SINT] api'')::text', t_alfa, f_pend)),
    (5, 'service_role', 'verify_api_key', 'OK', 'SELECT coalesce(public.verify_api_key(''token-inexistente'')::text, ''null'')'),
    -- usuarios de la empresa (sesión)
    (10, 'admin.alfa', 'crear_factura (NCF, webhook y cuentas internos)', 'OK', 'SELECT public.crear_factura(''a2000000-0000-4000-8000-000000000001'', ''B01'', ''contado'', current_date, ''monto'', 0, ''[{"descripcion":"[SINT] r","cantidad":1,"precio":100,"tasa_itbis":18}]''::jsonb, NULL)::text'),
    (11, 'admin.alfa', 'registrar_cobro (recálculo de cuotas interno)', 'OK', format('SELECT public.registrar_cobro(_factura_id => %L, _monto => 10, _metodo => ''efectivo'', _fecha => current_date, _banco_id => NULL, _nota => ''[SINT]'')::text', f_pend)),
    (12, 'admin.alfa', 'editar_cobro propio', 'OK', format('SELECT public.editar_cobro(%L, 11800, current_date, ''transferencia'', ''a1000000-0000-4000-8000-000000000001'', ''[SINT] editado'')::text', c_alfa)),
    (13, 'admin.alfa', 'anular_cobro propio', 'OK', format('SELECT public.anular_cobro(%L, ''[SINT] prueba'')::text', c_alfa)),
    (14, 'agente.alfa', 'editar_cobro propio (se conserva para agente)', 'OK', format('SELECT public.editar_cobro(%L, 11800, current_date, ''efectivo'', NULL, ''[SINT] agente'')::text', c_alfa)),
    (15, 'agente.alfa', 'anular_cobro propio (se conserva para agente)', 'OK', format('SELECT public.anular_cobro(%L, ''[SINT] agente'')::text', c_alfa)),
    (16, 'admin.alfa', 'editar_cobro con banco de OTRA empresa', 'Banco no válido', format('SELECT public.editar_cobro(%L, 11800, current_date, ''transferencia'', ''b1000000-0000-4000-8000-000000000001'', ''x'')::text', c_alfa)),
    (17, 'admin.alfa', 'generar_facturas_recurrentes (botón)', 'OK', 'SELECT public.generar_facturas_recurrentes()::text'),
    (18, 'contador.alfa', 'registrar_pago_gasto (B-015)', 'OK', 'SELECT public.registrar_pago_gasto(''a6000000-0000-4000-8000-000000000003'', 100, (SELECT id FROM cuentas_contables WHERE codigo=''1.1.01.02'' AND tenant_id=public.current_tenant_id()), current_date, ''efectivo'')::text'),
    -- cron / sistema (postgres)
    (30, 'contador.alfa', 'registrar_gasto propio (flujo de la UI)', 'OK', 'SELECT public.registrar_gasto(''a6000000-0000-4000-8000-0000000000ff'')::text'),
    (31, 'agente.alfa', 'registrar_gasto (agente no ve gastos)', 'Sin permiso', 'SELECT public.registrar_gasto(''a6000000-0000-4000-8000-0000000000ff'')::text'),
    (20, 'postgres', 'marcar_cuotas_vencidas (pg_cron)', 'OK', 'SELECT public.marcar_cuotas_vencidas()::text'),
    -- alta de usuario: Supabase Auth inserta con supabase_auth_admin → handle_new_user → seed_tenant_defaults
    (21, 'supabase_auth_admin', 'autorregistro (disparador + seed_tenant_defaults)', 'OK',
        'WITH u AS (INSERT INTO auth.users (instance_id,id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at,confirmation_token,email_change,email_change_token_new,recovery_token) VALUES (''00000000-0000-0000-0000-000000000000'',''d0000000-0000-4000-8000-000000000001'',''authenticated'',''authenticated'',''nueva@ingresaas-sintetico.test'','''',now(),''{}''::jsonb,''{"razon_social":"[SINT] Nueva"}''::jsonb,now(),now(),'''','''','''','''') RETURNING id) SELECT id::text FROM u')
  ) v(n, quien, flujo, esperado, sql) LOOP
    res := NULL;
    BEGIN
      IF c.quien IN ('service_role','postgres','supabase_auth_admin') THEN
        PERFORM set_config('request.jwt.claims', json_build_object('role', c.quien)::text, true);
        IF c.quien <> 'postgres' THEN EXECUTE format('SET LOCAL ROLE %I', c.quien); END IF;
      ELSE
        PERFORM set_config('request.jwt.claims', json_build_object('sub',
          CASE c.quien WHEN 'admin.alfa' THEN 'a0000000-0000-4000-8000-000000000001'
                       WHEN 'contador.alfa' THEN 'a0000000-0000-4000-8000-000000000002'
                       WHEN 'agente.alfa' THEN 'a0000000-0000-4000-8000-000000000003' END,
          'role','authenticated','aal','aal1')::text, true);
        EXECUTE 'SET LOCAL ROLE authenticated';
      END IF;
      EXECUTE c.sql INTO res;
      EXECUTE 'RESET ROLE';
      IF c.n = 21 THEN
        SELECT 'OK (empresa creada, cuentas sembradas: '||(SELECT count(*) FROM cuentas_contables cc JOIN tenants t ON t.id=cc.tenant_id WHERE t.email_registro='nueva@ingresaas-sintetico.test')||')' INTO res;
      ELSE res := 'OK'; END IF;
      RAISE EXCEPTION 'deshacer' USING ERRCODE = 'P0099';
    EXCEPTION
      WHEN SQLSTATE 'P0099' THEN NULL;
      WHEN OTHERS THEN res := 'error: ' || left(SQLERRM, 80);
    END;
    EXECUTE 'RESET ROLE';
    INSERT INTO _r VALUES (c.n, c.quien, c.flujo, c.esperado, res);
  END LOOP;
END $$;
SELECT n, quien, flujo, esperado, resultado,
  CASE WHEN position(lower(esperado) in lower(resultado)) > 0 THEN 'OK' ELSE 'FALLA' END AS veredicto
FROM _r ORDER BY n;
ROLLBACK;
