-- C4: correcciones pequeñas (B-076, B-055) y solicitud de planes.
--
-- 1. crear_factura (F-013, B-076): rechaza un cliente de otra empresa.
-- 2. solicitar_plan (F-042, B-055): la solicitud de plan pasa por una RPC que fija el estado (pendiente) y los
--    precios en el servidor. Antes, la política susc_insert_admin dejaba al administrador de la empresa insertar
--    cualquier estado (también 'activa') y cualquier precio. Una sola solicitud pendiente por empresa (índice único
--    parcial). El super admin conserva su política susc_super_admin_all.
--    Los precios deben coincidir con src/lib/planes.ts (lo comprueban prueba-c4 y planes.test.ts).

CREATE OR REPLACE FUNCTION public.crear_factura(_cliente_id uuid, _tipo_ncf tipo_ncf, _condicion condicion_pago, _fecha date, _tipo_descuento tipo_descuento, _descuento_valor numeric, _lineas jsonb, _cuotas jsonb DEFAULT NULL::jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  _tenant uuid; _user uuid; _ncf text;
  _factura_id uuid; _asiento_id uuid;
  _subtotal numeric(14,2) := 0; _itbis numeric(14,2) := 0; _total numeric(14,2) := 0;
  _desc_abs numeric(14,2);
  _line jsonb; _ls numeric; _li numeric;
  _cuenta_caja uuid; _cuenta_cxc uuid; _cuenta_ingresos uuid; _cuenta_itbis uuid;
  _cuota jsonb; _num integer := 0;
BEGIN
  -- C1b (B-014): mismo permiso que el menú
  IF NOT (public.has_role(auth.uid(), 'administrador') OR public.has_role(auth.uid(), 'contador') OR public.has_role(auth.uid(), 'agente_facturacion')) THEN RAISE EXCEPTION 'Sin permiso'; END IF;
  _user := auth.uid();
  IF _user IS NULL THEN RAISE EXCEPTION 'No autenticado'; END IF;
  _tenant := public.current_tenant_id();  -- C1b (B-052): exige 2FA si está activa
  IF _tenant IS NULL THEN RAISE EXCEPTION 'Sin tenant'; END IF;
  -- C4 (B-076): el cliente debe ser de la empresa, como en crear_factura_api y actualizar_factura
  PERFORM 1 FROM public.clientes WHERE id = _cliente_id AND tenant_id = _tenant;
  IF NOT FOUND THEN RAISE EXCEPTION 'Cliente no encontrado'; END IF;

  _ncf := public.siguiente_ncf_libre(_tenant, _tipo_ncf);

  FOR _line IN SELECT * FROM jsonb_array_elements(_lineas) LOOP
    _ls := (_line->>'cantidad')::numeric * (_line->>'precio')::numeric;
    _li := _ls * ((_line->>'tasa_itbis')::numeric / 100.0);
    _subtotal := _subtotal + _ls; _itbis := _itbis + _li;
  END LOOP;

  _desc_abs := public.calcular_descuento_abs(_subtotal, _tipo_descuento, _descuento_valor);
  _total := _subtotal - _desc_abs + _itbis;

  INSERT INTO public.facturas (tenant_id, cliente_id, tipo_ncf, ncf, fecha, condicion_pago,
    subtotal, descuento, tipo_descuento, descuento_valor, itbis, total, estado, created_by)
  VALUES (_tenant, _cliente_id, _tipo_ncf, _ncf, _fecha, _condicion,
    _subtotal, _desc_abs, _tipo_descuento, _descuento_valor, _itbis, _total,
    CASE WHEN _condicion='contado' THEN 'pagada'::estado_factura ELSE 'pendiente'::estado_factura END, _user)
  RETURNING id INTO _factura_id;

  FOR _line IN SELECT * FROM jsonb_array_elements(_lineas) LOOP
    _ls := (_line->>'cantidad')::numeric * (_line->>'precio')::numeric;
    _li := _ls * ((_line->>'tasa_itbis')::numeric / 100.0);
    INSERT INTO public.factura_lineas (tenant_id, factura_id, producto_id, descripcion, cantidad, precio, tasa_itbis, subtotal, itbis, total)
    VALUES (_tenant, _factura_id, NULLIF(_line->>'producto_id','')::uuid, _line->>'descripcion',
      (_line->>'cantidad')::numeric, (_line->>'precio')::numeric, (_line->>'tasa_itbis')::numeric,
      _ls, _li, _ls + _li);
  END LOOP;

  IF _condicion = 'credito' AND _cuotas IS NOT NULL AND jsonb_array_length(_cuotas) > 0 THEN
    FOR _cuota IN SELECT * FROM jsonb_array_elements(_cuotas) LOOP
      _num := _num + 1;
      INSERT INTO public.factura_cuotas(tenant_id, factura_id, numero_cuota, fecha_vencimiento, monto)
      VALUES (_tenant, _factura_id, _num, (_cuota->>'fecha')::date, (_cuota->>'monto')::numeric);
    END LOOP;
  END IF;

  SELECT id INTO _cuenta_caja FROM public.cuentas_contables WHERE tenant_id=_tenant AND codigo='1.1.01.01';
  SELECT id INTO _cuenta_cxc FROM public.cuentas_contables WHERE tenant_id=_tenant AND codigo='1.1.02.01';
  SELECT id INTO _cuenta_ingresos FROM public.cuentas_contables WHERE tenant_id=_tenant AND codigo='4.1.01';
  SELECT id INTO _cuenta_itbis FROM public.cuentas_contables WHERE tenant_id=_tenant AND codigo='2.1.02.01';

  INSERT INTO public.asientos_contables (tenant_id, fecha, concepto, origen, origen_id, total_debito, total_credito)
  VALUES (_tenant, _fecha, 'Factura ' || _ncf, 'factura', _factura_id, _total, _total)
  RETURNING id INTO _asiento_id;

  INSERT INTO public.asiento_lineas (tenant_id, asiento_id, cuenta_id, debito, credito, descripcion)
  VALUES (_tenant, _asiento_id, CASE WHEN _condicion='contado' THEN _cuenta_caja ELSE _cuenta_cxc END, _total, 0, 'Factura ' || _ncf);
  INSERT INTO public.asiento_lineas (tenant_id, asiento_id, cuenta_id, debito, credito, descripcion)
  VALUES (_tenant, _asiento_id, _cuenta_ingresos, 0, _subtotal - _desc_abs, 'Ingresos ' || _ncf);
  IF _itbis > 0 THEN
    INSERT INTO public.asiento_lineas (tenant_id, asiento_id, cuenta_id, debito, credito, descripcion)
    VALUES (_tenant, _asiento_id, _cuenta_itbis, 0, _itbis, 'ITBIS ' || _ncf);
  END IF;

  UPDATE public.facturas SET asiento_id = _asiento_id WHERE id = _factura_id;

  INSERT INTO public.logs_auditoria (tenant_id, user_id, accion, tabla_afectada, registro_id, detalles)
  VALUES (_tenant, _user, 'Creacion de Factura', 'facturas', _factura_id, jsonb_build_object('ncf', _ncf, 'total', _total));

  RETURN _factura_id;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.precio_plan(_plan public.plan_codigo,
  OUT precio_plan numeric, OUT precio_nomina numeric, OUT limite_facturacion numeric)
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  SELECT v.p, v.n, v.l FROM (VALUES
    ('emprendedor'::public.plan_codigo, 1190::numeric, 300::numeric, 500000::numeric),
    ('mipyme'::public.plan_codigo,      3190::numeric, 600::numeric, 1200000::numeric),
    ('corporativo'::public.plan_codigo, 5190::numeric, 900::numeric, 4500000::numeric)
  ) AS v(c, p, n, l) WHERE v.c = _plan;
$function$;
REVOKE ALL ON FUNCTION public.precio_plan(public.plan_codigo) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.precio_plan(public.plan_codigo) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.solicitar_plan(_plan public.plan_codigo, _incluye_nomina boolean DEFAULT false)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  _user uuid := auth.uid(); _tenant uuid; _id uuid;
  _p numeric; _n numeric; _l numeric;
BEGIN
  IF _user IS NULL THEN RAISE EXCEPTION 'No autenticado'; END IF;
  IF NOT public.has_role(_user, 'administrador') THEN
    RAISE EXCEPTION 'Solo los administradores pueden solicitar un plan';
  END IF;
  _tenant := public.current_tenant_id();
  IF _tenant IS NULL THEN RAISE EXCEPTION 'Sin tenant'; END IF;

  SELECT pp.precio_plan, pp.precio_nomina, pp.limite_facturacion INTO _p, _n, _l FROM public.precio_plan(_plan) pp;
  IF _p IS NULL THEN RAISE EXCEPTION 'Plan no válido'; END IF;
  IF NOT coalesce(_incluye_nomina, false) THEN _n := 0; END IF;

  PERFORM 1 FROM public.suscripciones WHERE tenant_id = _tenant AND estado = 'pendiente';
  IF FOUND THEN RAISE EXCEPTION 'Ya tienes una solicitud pendiente de activación'; END IF;

  INSERT INTO public.suscripciones (tenant_id, plan, incluye_nomina, estado, precio_plan, precio_nomina, precio_total,
    limite_facturacion_mensual, metodo_pago, nomina_estado, created_by)
  VALUES (_tenant, _plan, coalesce(_incluye_nomina, false), 'pendiente', _p, _n, _p + _n,
    _l, 'transferencia_bancaria',
    CASE WHEN coalesce(_incluye_nomina, false) THEN 'pendiente'::public.estado_modulo_nomina ELSE 'no_solicitado'::public.estado_modulo_nomina END,
    _user)
  RETURNING id INTO _id;

  INSERT INTO public.logs_auditoria (tenant_id, user_id, accion, tabla_afectada, registro_id, detalles)
  VALUES (_tenant, _user, 'solicitar_plan', 'suscripciones', _id,
    jsonb_build_object('plan', _plan, 'incluye_nomina', coalesce(_incluye_nomina, false), 'precio_total', _p + _n));
  RETURN _id;
EXCEPTION WHEN unique_violation THEN
  RAISE EXCEPTION 'Ya tienes una solicitud pendiente de activación';
END;
$function$;
REVOKE ALL ON FUNCTION public.solicitar_plan(public.plan_codigo, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.solicitar_plan(public.plan_codigo, boolean) TO authenticated;

DROP POLICY IF EXISTS susc_insert_admin ON public.suscripciones;

CREATE UNIQUE INDEX IF NOT EXISTS uq_suscripciones_pendiente_tenant
  ON public.suscripciones (tenant_id) WHERE estado = 'pendiente';

NOTIFY pgrst, 'reload schema';
