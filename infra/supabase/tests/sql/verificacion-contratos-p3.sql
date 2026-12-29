-- Verificación en lote de afirmaciones de los contratos P3. Todo con ROLLBACK por caso.
\set ON_ERROR_STOP 1
BEGIN;
SELECT set_config('fx.t_alfa', (SELECT id::text FROM tenants WHERE email_registro='admin.alfa@ingresaas-sintetico.test'), true) AS _1 \gset
SELECT set_config('fx.t_beta', (SELECT id::text FROM tenants WHERE email_registro='admin.beta@ingresaas-sintetico.test'), true) AS _2 \gset
CREATE TEMP TABLE _r (id text, afirmacion text, resultado text);
GRANT ALL ON _r TO authenticated;
CREATE OR REPLACE FUNCTION pg_temp.como(uid text, aal text DEFAULT 'aal1') RETURNS void LANGUAGE plpgsql AS $f$
BEGIN PERFORM set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal',aal)::text, true); EXECUTE 'SET LOCAL ROLE authenticated'; END $f$;

DO $$
DECLARE r text; n int; t_alfa uuid := current_setting('fx.t_alfa')::uuid; t_beta uuid := current_setting('fx.t_beta')::uuid;
  ADMIN_B text := 'b0000000-0000-4000-8000-000000000001'; NUEVO text := 'a0000000-0000-4000-8000-000000000004';
  ADMIN_A text := 'a0000000-0000-4000-8000-000000000001'; SUPER text := 'c0000000-0000-4000-8000-000000000001';
BEGIN
  -- X01 cambiar el tenant_id propio para entrar en otra empresa
  BEGIN
    PERFORM pg_temp.como(ADMIN_B);
    UPDATE profiles SET tenant_id = t_alfa WHERE id = ADMIN_B::uuid;
    GET DIAGNOSTICS n = ROW_COUNT;
    SELECT count(*) INTO n FROM facturas;   -- ¿ve las facturas de Alfa?
    EXECUTE 'RESET ROLE';
    r := 'PERMITIDO: tras el cambio ve ' || n || ' facturas';
    RAISE EXCEPTION 'x' USING ERRCODE='P0099';
  EXCEPTION WHEN SQLSTATE 'P0099' THEN NULL; WHEN OTHERS THEN r := 'rechazado: '||left(SQLERRM,80); END;
  EXECUTE 'RESET ROLE'; INSERT INTO _r VALUES ('X01','profiles_update_self impide cambiar de empresa', r);

  -- X02 quitar debe_cambiar_password sin cambiar la contraseña
  BEGIN
    PERFORM pg_temp.como(NUEVO);
    UPDATE profiles SET debe_cambiar_password = false WHERE id = NUEVO::uuid;
    GET DIAGNOSTICS n = ROW_COUNT;
    EXECUTE 'RESET ROLE';
    r := 'filas actualizadas: ' || n || ' → debe_cambiar_password = ' || (SELECT debe_cambiar_password FROM profiles WHERE id=NUEVO::uuid);
    RAISE EXCEPTION 'x' USING ERRCODE='P0099';
  EXCEPTION WHEN SQLSTATE 'P0099' THEN NULL; WHEN OTHERS THEN r := 'rechazado: '||left(SQLERRM,80); END;
  EXECUTE 'RESET ROLE'; INSERT INTO _r VALUES ('X02','F-004 el indicador se quita sin cambiar la contraseña', r);

  -- X03 2FA (corregido en C1b, B-052): con factor verificado, aal1 no lee ni escribe (usuario normal ni super admin); aal2 sí
  BEGIN
    INSERT INTO auth.mfa_factors (id, user_id, friendly_name, factor_type, status, created_at, updated_at, secret)
      VALUES (gen_random_uuid(), ADMIN_A::uuid, '[SINT] totp', 'totp', 'verified', now(), now(), 'SINTETICO'),
             (gen_random_uuid(), SUPER::uuid, '[SINT] totp', 'totp', 'verified', now(), now(), 'SINTETICO');
    PERFORM pg_temp.como(ADMIN_A, 'aal1');
    SELECT count(*) INTO n FROM facturas;
    r := 'admin.alfa aal1: facturas visibles ' || n;
    BEGIN
      PERFORM public.crear_factura('a2000000-0000-4000-8000-000000000001','B02','contado',current_date,'monto',0,'[{"descripcion":"x","cantidad":1,"precio":1,"tasa_itbis":0}]'::jsonb,NULL);
      r := r || ' | crear_factura con aal1: PERMITIDO';
    EXCEPTION WHEN OTHERS THEN r := r || ' | crear_factura con aal1: ' || left(SQLERRM, 40); END;
    EXECUTE 'RESET ROLE';
    PERFORM pg_temp.como(ADMIN_A, 'aal2');
    BEGIN
      PERFORM public.crear_factura('a2000000-0000-4000-8000-000000000001','B02','contado',current_date,'monto',0,'[{"descripcion":"x","cantidad":1,"precio":1,"tasa_itbis":0}]'::jsonb,NULL);
      r := r || ' | con aal2: PERMITIDO';
    EXCEPTION WHEN OTHERS THEN r := r || ' | con aal2: ' || left(SQLERRM, 40); END;
    EXECUTE 'RESET ROLE';
    PERFORM pg_temp.como(SUPER, 'aal1');
    SELECT count(*) INTO n FROM facturas;
    r := r || ' | super.admin aal1: facturas visibles ' || n;
    EXECUTE 'RESET ROLE';
    PERFORM pg_temp.como(SUPER, 'aal2');
    SELECT count(*) INTO n FROM facturas;
    r := r || ' | con aal2: ' || n;
    EXECUTE 'RESET ROLE';
    RAISE EXCEPTION 'x' USING ERRCODE='P0099';
  EXCEPTION WHEN SQLSTATE 'P0099' THEN NULL; WHEN OTHERS THEN r := coalesce(r,'') || ' | error: '||left(SQLERRM,80); END;
  EXECUTE 'RESET ROLE'; INSERT INTO _r VALUES ('X03','F-005 qué protege la 2FA (aal1 con factor verificado)', r);

  -- X04 F-009 (C2c, B-054): la factura por encima del tope de la secuencia NCF se rechaza
  BEGIN
    UPDATE ncf_secuencias SET secuencia_hasta = secuencia_actual WHERE tenant_id = t_alfa AND tipo = 'B02';
    PERFORM pg_temp.como(ADMIN_A, 'aal1');
    PERFORM public.crear_factura('a2000000-0000-4000-8000-000000000001','B02','contado',current_date,'monto',0,'[{"descripcion":"x","cantidad":1,"precio":1,"tasa_itbis":0}]'::jsonb,NULL);
    EXECUTE 'RESET ROLE';
    r := format('tope %s, NCF asignado %s', (SELECT secuencia_hasta FROM ncf_secuencias WHERE tenant_id=t_alfa AND tipo='B02'),
      (SELECT ncf FROM facturas WHERE tenant_id=t_alfa AND tipo_ncf='B02' ORDER BY created_at DESC LIMIT 1));
    RAISE EXCEPTION 'x' USING ERRCODE='P0099';
  EXCEPTION WHEN SQLSTATE 'P0099' THEN NULL; WHEN OTHERS THEN r := 'rechazado: '||left(SQLERRM,80); END;
  EXECUTE 'RESET ROLE'; INSERT INTO _r VALUES ('X04','F-009 tope de NCF comprobado (C2c)', r);
END $$;
SELECT * FROM _r ORDER BY id;
ROLLBACK;
