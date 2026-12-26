-- Límites de frecuencia (C1a: B-025 y B-074).
--
-- Contador por clave y ventana fija, con incremento atómico. Lo usan:
--   * el envío de correos desde la app (claves 'correo:usuario:<uid>' y 'correo:empresa:<tenant>');
--   * la API pública (check_api_rate_limit, clave 'api:<tenant>'). Esa función la llamaba el código desde 2026-07,
--     pero su migración de Lovable nunca se aplicó: la API no tenía límite (el código deja pasar si falla, B-074).
-- Solo el servidor (service_role) puede llamar a las funciones.

CREATE TABLE IF NOT EXISTS public.limites_frecuencia (
  clave text NOT NULL,
  ventana timestamptz NOT NULL,
  cuenta integer NOT NULL DEFAULT 0,
  PRIMARY KEY (clave, ventana)
);
ALTER TABLE public.limites_frecuencia ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.limites_frecuencia FROM anon, authenticated;
GRANT ALL ON public.limites_frecuencia TO service_role;
CREATE INDEX IF NOT EXISTS idx_limites_frecuencia_ventana ON public.limites_frecuencia (ventana);

-- Suma 1 al contador de la ventana actual. TRUE si sigue dentro del límite, FALSE si lo supera.
CREATE OR REPLACE FUNCTION public.consumir_limite(_clave text, _max integer, _ventana_segundos integer)
RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  _ventana timestamptz;
  _cuenta integer;
BEGIN
  IF _clave IS NULL OR _max IS NULL OR _ventana_segundos IS NULL OR _ventana_segundos <= 0 THEN
    RAISE EXCEPTION 'Parámetros de límite inválidos';
  END IF;
  _ventana := to_timestamp(floor(extract(epoch FROM now()) / _ventana_segundos) * _ventana_segundos);
  INSERT INTO public.limites_frecuencia (clave, ventana, cuenta)
  VALUES (_clave, _ventana, 1)
  ON CONFLICT (clave, ventana) DO UPDATE SET cuenta = public.limites_frecuencia.cuenta + 1
  RETURNING cuenta INTO _cuenta;
  -- limpieza oportunista de ventanas de más de 2 días
  DELETE FROM public.limites_frecuencia WHERE ventana < now() - interval '2 days' AND random() < 0.01;
  RETURN _cuenta <= _max;
END;
$$;
REVOKE ALL ON FUNCTION public.consumir_limite(text, integer, integer) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.consumir_limite(text, integer, integer) TO service_role;

-- La firma que ya espera src/lib/api-auth.server.ts.
CREATE OR REPLACE FUNCTION public.check_api_rate_limit(_tenant_id uuid, _max_requests integer, _window_seconds integer)
RETURNS boolean
LANGUAGE sql SECURITY DEFINER SET search_path = '' AS $$
  SELECT public.consumir_limite('api:' || _tenant_id::text, _max_requests, _window_seconds);
$$;
REVOKE ALL ON FUNCTION public.check_api_rate_limit(uuid, integer, integer) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.check_api_rate_limit(uuid, integer, integer) TO service_role;
