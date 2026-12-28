-- C1c: invitación de miembros sin empresa huérfana (B-050), indicador de contraseña solo del servidor (B-051) y
-- URL de webhooks (B-057). Todo se deshace (ROLLBACK).
\set ON_ERROR_STOP 1
BEGIN;
CREATE OR REPLACE FUNCTION pg_temp.cuenta(_email text, _app jsonb DEFAULT '{"provider":"email"}') RETURNS uuid LANGUAGE plpgsql AS $f$
DECLARE _id uuid := gen_random_uuid();
BEGIN
  INSERT INTO auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
    created_at, updated_at, confirmation_token, email_change, email_change_token_new, recovery_token)
  VALUES ('00000000-0000-0000-0000-000000000000', _id, 'authenticated', 'authenticated', _email, 'x', now(), _app,
    jsonb_build_object('nombre', '[SINT] Miembro'), now(), now(), '', '', '', '');
  RETURN _id;
END $f$;
SELECT set_config('fx.t_alfa', (SELECT tenant_id::text FROM public.profiles WHERE id = 'a0000000-0000-4000-8000-000000000001'), true) AS _a \gset

-- B-050: con invitación, la cuenta va a la empresa invitada y no se crea empresa; sin invitación (o caducada), sí
SELECT count(*) AS empresas_antes FROM public.tenants \gset
INSERT INTO public.invitaciones_miembro (email, tenant_id) VALUES ('c1c.invitado@ingresaas-sintetico.test', current_setting('fx.t_alfa')::uuid);
INSERT INTO public.invitaciones_miembro (email, tenant_id, creada) VALUES ('c1c.caducada@ingresaas-sintetico.test', current_setting('fx.t_alfa')::uuid, now() - interval '11 minutes');
SELECT pg_temp.cuenta('C1C.Invitado@ingresaas-sintetico.test') AS id_invitado \gset
SELECT pg_temp.cuenta('c1c.caducada@ingresaas-sintetico.test') AS id_caducada \gset
SELECT pg_temp.cuenta('c1c.libre@ingresaas-sintetico.test') AS id_libre \gset
SELECT 'invitado' AS caso, p.tenant_id = current_setting('fx.t_alfa')::uuid AS en_empresa_invitada,
       (SELECT count(*) FROM public.user_roles r WHERE r.user_id = p.id) AS roles_creados,
       (SELECT count(*) FROM public.invitaciones_miembro WHERE email = 'c1c.invitado@ingresaas-sintetico.test') AS invitacion_restante
  FROM public.profiles p WHERE p.id = :'id_invitado';
SELECT 'caducada' AS caso, p.tenant_id <> current_setting('fx.t_alfa')::uuid AS empresa_propia
  FROM public.profiles p WHERE p.id = :'id_caducada';
SELECT 'autoregistro' AS caso, p.tenant_id <> current_setting('fx.t_alfa')::uuid AS empresa_propia
  FROM public.profiles p WHERE p.id = :'id_libre';
SELECT count(*) - :empresas_antes AS empresas_nuevas_esperadas_2 FROM public.tenants;
SELECT r.rol, has_table_privilege(r.rol, 'public.invitaciones_miembro', 'SELECT') AS lee_invitaciones,
       has_table_privilege(r.rol, 'public.invitaciones_miembro', 'INSERT') AS crea_invitaciones
FROM (VALUES ('anon'), ('authenticated'), ('service_role')) r(rol) ORDER BY 1;

-- B-051: el usuario no puede tocar debe_cambiar_password; sí su nombre
DO $$
DECLARE r1 text; r2 text;
BEGIN
  PERFORM set_config('request.jwt.claims', json_build_object('sub', 'a0000000-0000-4000-8000-000000000004', 'role', 'authenticated', 'aal', 'aal1')::text, true);
  SET LOCAL ROLE authenticated;
  BEGIN UPDATE public.profiles SET debe_cambiar_password = false WHERE id = 'a0000000-0000-4000-8000-000000000004'; r1 := 'PERMITIDO';
  EXCEPTION WHEN OTHERS THEN r1 := left(SQLERRM, 40); END;
  BEGIN UPDATE public.profiles SET nombre = nombre WHERE id = 'a0000000-0000-4000-8000-000000000004'; r2 := 'PERMITIDO';
  EXCEPTION WHEN OTHERS THEN r2 := left(SQLERRM, 40); END;
  RESET ROLE;
  CREATE TEMP TABLE _b051 AS SELECT r1 AS quitar_indicador, r2 AS cambiar_nombre;
END $$;
SELECT * FROM _b051;

-- B-057: URL de webhooks
CREATE TEMP TABLE _wh (url text, resultado text);
DO $$
DECLARE u text; res text;
BEGIN
  FOREACH u IN ARRAY ARRAY['https://receptor.ingresaas-sintetico.test/wh', 'http://receptor.ingresaas-sintetico.test/wh', 'https://localhost/wh',
    'https://10.1.2.3/wh', 'https://169.254.169.254/latest', 'https://[::1]/wh', 'https://servidor.internal/wh'] LOOP
    BEGIN
      INSERT INTO public.webhook_endpoints (tenant_id, url, secret, events, active) VALUES (current_setting('fx.t_alfa')::uuid, u, 'sint', ARRAY['*'], true);
      res := 'aceptada';
    EXCEPTION WHEN OTHERS THEN res := 'rechazada';
    END;
    INSERT INTO _wh VALUES (u, res);
  END LOOP;
  -- entorno de pruebas local: se puede permitir la red local
  PERFORM set_config('app.webhooks_red_local', 'on', true);
  BEGIN
    INSERT INTO public.webhook_endpoints (tenant_id, url, secret, events, active) VALUES (current_setting('fx.t_alfa')::uuid, 'http://127.0.0.1:8798/wh', 'sint', ARRAY['*'], true);
    res := 'aceptada';
  EXCEPTION WHEN OTHERS THEN res := 'rechazada'; END;
  INSERT INTO _wh VALUES ('http://127.0.0.1:8798/wh (con app.webhooks_red_local=on)', res);
END $$;
SELECT * FROM _wh;
ROLLBACK;
