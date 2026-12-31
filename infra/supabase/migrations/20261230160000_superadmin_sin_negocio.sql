-- D2 (U-021, decisión del usuario 2026-12-30): el super admin no lee datos de negocio de las empresas.
--
-- 1. Fuera las políticas que le daban lectura de facturas, cobros, clientes, asientos y líneas de asiento de todas
--    las empresas (las de su propia empresa siguen como las de cualquier usuario).
-- 2. Auditoría: solo los eventos de plataforma (altas y bajas de empresas y miembros, solicitudes de plan).
-- 3. Panel: totales por empresa con una función (número de facturas, volumen total y del mes), sin documentos.
-- Se conservan: empresas, perfiles, roles y suscripciones (los necesita para administrar la plataforma).

DROP POLICY IF EXISTS super_admin_select_all_facturas ON public.facturas;
DROP POLICY IF EXISTS super_admin_select_all_cobros ON public.cobros;
DROP POLICY IF EXISTS super_admin_select_all_clientes ON public.clientes;
DROP POLICY IF EXISTS super_admin_select_all_asientos ON public.asientos_contables;
DROP POLICY IF EXISTS super_admin_select_all_alineas ON public.asiento_lineas;

DROP POLICY IF EXISTS super_admin_select_all_logs ON public.logs_auditoria;
CREATE POLICY super_admin_select_logs_plataforma ON public.logs_auditoria
  FOR SELECT TO authenticated
  USING (
    public.is_super_admin(auth.uid())
    AND accion IN ('registro_empresa', 'empresa_eliminada', 'miembro_agregado', 'solicitar_plan')
  );

CREATE OR REPLACE FUNCTION public.resumen_empresas_superadmin()
 RETURNS TABLE(tenant_id uuid, facturas bigint, total numeric, total_mes numeric)
 LANGUAGE plpgsql
 STABLE
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  _inicio_mes date := date_trunc('month', (now() AT TIME ZONE 'America/Santo_Domingo'))::date;
BEGIN
  IF NOT public.is_super_admin(auth.uid()) THEN RAISE EXCEPTION 'Sin permiso'; END IF;
  RETURN QUERY
  SELECT f.tenant_id,
         count(*)::bigint,
         coalesce(sum(f.total), 0)::numeric,
         coalesce(sum(f.total) FILTER (WHERE f.fecha >= _inicio_mes AND f.estado <> 'anulada'), 0)::numeric
    FROM public.facturas f
   GROUP BY f.tenant_id;
END $function$;
REVOKE ALL ON FUNCTION public.resumen_empresas_superadmin() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.resumen_empresas_superadmin() TO authenticated;

NOTIFY pgrst, 'reload schema';
