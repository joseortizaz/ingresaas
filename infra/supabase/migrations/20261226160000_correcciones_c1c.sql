-- C1c: correcciones puntuales de seguridad (B-050, B-051, B-057). B-053 se corrige en el servidor (team.functions.ts).

-- ============================================================================================================
-- B-050: "Agregar miembro" creaba una empresa huérfana "Mi Empresa". Supabase Auth inserta la cuenta y DESPUÉS
-- escribe app_metadata, así que handle_new_user() no veía invited_to_tenant. Ahora el servidor deja una invitación
-- (tabla que solo escribe service_role) justo antes de crear la cuenta y el disparador la consume por el correo.
-- ============================================================================================================
CREATE TABLE IF NOT EXISTS public.invitaciones_miembro (
  email text PRIMARY KEY,
  tenant_id uuid NOT NULL REFERENCES public.tenants(id) ON DELETE CASCADE,
  creada timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.invitaciones_miembro ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.invitaciones_miembro FROM anon, authenticated;
GRANT ALL ON public.invitaciones_miembro TO service_role;

CREATE OR REPLACE FUNCTION public.handle_new_user() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE
  _tenant_id UUID;
  _invited   UUID;
  _razon TEXT;
  _nombre TEXT;
BEGIN
  _nombre := COALESCE(NEW.raw_user_meta_data->>'nombre', split_part(NEW.email, '@', 1));

  BEGIN
    _invited := NULLIF(NEW.raw_app_meta_data->>'invited_to_tenant', '')::uuid;
  EXCEPTION WHEN others THEN
    _invited := NULL;
  END;

  -- C1c (B-050): invitación pendiente creada por el servidor (addMember) en los últimos 10 minutos.
  IF _invited IS NULL THEN
    DELETE FROM public.invitaciones_miembro
     WHERE email = lower(NEW.email) AND creada > now() - interval '10 minutes'
    RETURNING tenant_id INTO _invited;
  END IF;

  IF _invited IS NOT NULL AND EXISTS (SELECT 1 FROM public.tenants WHERE id = _invited) THEN
    -- Miembro agregado por un administrador: va directo a esa empresa.
    INSERT INTO public.profiles (id, tenant_id, nombre, email)
    VALUES (NEW.id, _invited, _nombre, NEW.email);
    -- El rol lo asigna el servidor (addMember) según lo elegido por el administrador.
    RETURN NEW;
  END IF;

  _razon := COALESCE(NEW.raw_user_meta_data->>'razon_social', 'Mi Empresa');

  INSERT INTO public.tenants (razon_social, nombre_comercial, email_registro, origen)
  VALUES (_razon, _razon, NEW.email, 'autoregistro')
  RETURNING id INTO _tenant_id;

  INSERT INTO public.profiles (id, tenant_id, nombre, email)
  VALUES (NEW.id, _tenant_id, _nombre, NEW.email);

  INSERT INTO public.user_roles (user_id, tenant_id, role)
  VALUES (NEW.id, _tenant_id, 'administrador');

  INSERT INTO public.logs_auditoria (tenant_id, user_id, accion, tabla_afectada, registro_id, detalles)
  VALUES (_tenant_id, NEW.id, 'registro_empresa', 'tenants', _tenant_id,
          jsonb_build_object('email', NEW.email, 'razon_social', _razon, 'nombre', _nombre));

  PERFORM public.seed_tenant_defaults(_tenant_id);
  RETURN NEW;
END;
$$;

-- ============================================================================================================
-- B-051: el usuario podía quitarse debe_cambiar_password sin cambiar la contraseña. Ahora solo puede modificar
-- nombre y correo de su perfil; el indicador lo quita el servidor al cambiar la contraseña (cambiarPasswordObligatoria).
-- ============================================================================================================
REVOKE UPDATE ON public.profiles FROM anon, authenticated;
GRANT UPDATE (nombre, email) ON public.profiles TO authenticated;

-- ============================================================================================================
-- B-057: la URL de los webhooks no se restringía (SSRF). Debe ser https y no apuntar a localhost ni a redes
-- privadas o internas. Disparador (no CHECK) para no bloquear la edición de otros campos de endpoints antiguos.
-- En el entorno de pruebas LOCAL se puede permitir la red local con: SET app.webhooks_red_local = 'on'.
-- ============================================================================================================
CREATE OR REPLACE FUNCTION public.url_webhook_permitida(_url text) RETURNS boolean
LANGUAGE plpgsql IMMUTABLE SET search_path = '' AS $$
DECLARE
  _host text := lower(substring(_url from '^https://([^/:?#]+)'));
BEGIN
  IF _url IS NULL OR _host IS NULL OR length(_url) > 2048 THEN RETURN false; END IF;
  IF _host = 'localhost' OR _host LIKE '%.localhost' OR _host LIKE '%.local' OR _host LIKE '%.internal'
     OR _host LIKE '%.lan' OR _host LIKE '%.home.arpa' OR _host NOT LIKE '%.%' THEN RETURN false; END IF;
  IF _host LIKE '[%' THEN RETURN false; END IF;  -- IPv6 literal
  IF _host ~ '^[0-9.]+$' THEN  -- IPv4 literal: solo direcciones públicas
    IF _host ~ '^(0|10|127)\.' OR _host ~ '^169\.254\.' OR _host ~ '^192\.168\.' OR _host ~ '^172\.(1[6-9]|2[0-9]|3[01])\.'
       OR _host ~ '^100\.(6[4-9]|[7-9][0-9]|1[01][0-9]|12[0-7])\.' OR _host ~ '^(22[4-9]|2[3-5][0-9])\.' THEN
      RETURN false;
    END IF;
  END IF;
  RETURN true;
END;
$$;

CREATE OR REPLACE FUNCTION public.validar_url_webhook() RETURNS trigger
LANGUAGE plpgsql SET search_path = '' AS $$
BEGIN
  IF NOT public.url_webhook_permitida(NEW.url) AND coalesce(current_setting('app.webhooks_red_local', true), '') <> 'on' THEN
    RAISE EXCEPTION 'URL de webhook no permitida: debe ser https y no apuntar a redes internas' USING ERRCODE = '22023';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS validar_url_webhook ON public.webhook_endpoints;
CREATE TRIGGER validar_url_webhook BEFORE INSERT OR UPDATE OF url ON public.webhook_endpoints
  FOR EACH ROW EXECUTE FUNCTION public.validar_url_webhook();
