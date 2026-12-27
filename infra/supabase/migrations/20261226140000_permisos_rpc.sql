-- C1b: permisos en las funciones de escritura (B-052, B-014, B-020). Generado a partir de las definiciones vigentes.
--  * B-052: la empresa se toma de public.current_tenant_id() (exige 2FA si el usuario la tiene) en lugar de profiles.
--  * B-014: cada función exige el rol que ve su módulo en el menú. Decisiones del usuario (2026-12-26): anular/cerrar
--    facturas solo administrador y contador; anular/editar cobros administrador, agente y contador.
--  * B-020: generar_facturas_recurrentes procesaba las plantillas de TODAS las empresas aunque la llamara un usuario;
--    ahora, llamada por un usuario, solo las de su empresa (el cron, sin usuario, sigue procesándolas todas).
--  * B-052 (super admin): is_super_admin(auth.uid()) exige aal2 si el super admin tiene 2FA, igual que current_tenant_id().
--    Consultado para otro usuario o desde el servidor (sin auth.uid), no cambia.

CREATE OR REPLACE FUNCTION public.is_super_admin(_user_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  SELECT EXISTS (
    SELECT 1 FROM public.user_roles
    WHERE user_id = _user_id AND role::text = 'super_admin'
  )
  AND (
    _user_id IS DISTINCT FROM auth.uid()
    OR COALESCE(auth.jwt() ->> 'aal', 'aal1') = 'aal2'
    OR NOT EXISTS (SELECT 1 FROM auth.mfa_factors f WHERE f.user_id = _user_id AND f.status = 'verified')
  )
$function$;

CREATE OR REPLACE FUNCTION public.actualizar_cotizacion(_cotizacion_id uuid, _cliente_id uuid, _fecha date, _validez_dias integer, _tipo_descuento tipo_descuento, _descuento_valor numeric, _notas text, _lineas jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  _tenant uuid; _user uuid; _cot RECORD;
  _subtotal numeric(14,2) := 0; _itbis numeric(14,2) := 0; _desc_abs numeric(14,2);
  _line jsonb; _ls numeric; _li numeric;
BEGIN
  -- C1b (B-014): mismo permiso que el menú
  IF NOT (public.has_role(auth.uid(), 'administrador') OR public.has_role(auth.uid(), 'contador') OR public.has_role(auth.uid(), 'agente_facturacion')) THEN RAISE EXCEPTION 'Sin permiso'; END IF;
  _user := auth.uid();
  _tenant := public.current_tenant_id();  -- C1b (B-052): exige 2FA si está activa
  IF _tenant IS NULL THEN RAISE EXCEPTION 'Sin tenant'; END IF;

  SELECT * INTO _cot FROM public.cotizaciones WHERE id = _cotizacion_id AND tenant_id = _tenant;
  IF _cot IS NULL THEN RAISE EXCEPTION 'Cotización no encontrada'; END IF;
  IF _cot.estado <> 'borrador' THEN RAISE EXCEPTION 'Solo se pueden editar cotizaciones en borrador'; END IF;

  FOR _line IN SELECT * FROM jsonb_array_elements(_lineas) LOOP
    _ls := (_line->>'cantidad')::numeric * (_line->>'precio')::numeric;
    _li := _ls * ((_line->>'tasa_itbis')::numeric / 100.0);
    _subtotal := _subtotal + _ls;
    _itbis := _itbis + _li;
  END LOOP;
  _desc_abs := public.calcular_descuento_abs(_subtotal, _tipo_descuento, _descuento_valor);

  DELETE FROM public.cotizacion_lineas WHERE cotizacion_id = _cotizacion_id;

  UPDATE public.cotizaciones SET
    cliente_id = _cliente_id, fecha = _fecha, validez_dias = _validez_dias, notas = _notas,
    subtotal = _subtotal, tipo_descuento = _tipo_descuento, descuento_valor = _descuento_valor,
    descuento = _desc_abs, itbis = _itbis, total = _subtotal - _desc_abs + _itbis
  WHERE id = _cotizacion_id;

  FOR _line IN SELECT * FROM jsonb_array_elements(_lineas) LOOP
    _ls := (_line->>'cantidad')::numeric * (_line->>'precio')::numeric;
    _li := _ls * ((_line->>'tasa_itbis')::numeric / 100.0);
    INSERT INTO public.cotizacion_lineas(tenant_id, cotizacion_id, descripcion, cantidad, precio, tasa_itbis, subtotal, itbis, total)
    VALUES (_tenant, _cotizacion_id, _line->>'descripcion', (_line->>'cantidad')::numeric, (_line->>'precio')::numeric,
            (_line->>'tasa_itbis')::numeric, _ls, _li, _ls + _li);
  END LOOP;

  RETURN _cotizacion_id;
END $function$
;

CREATE OR REPLACE FUNCTION public.actualizar_factura(_factura_id uuid, _cliente_id uuid, _condicion condicion_pago, _fecha date, _tipo_descuento tipo_descuento, _descuento_valor numeric, _lineas jsonb, _cuotas jsonb DEFAULT NULL::jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  _tenant uuid; _user uuid; _f RECORD; _asiento_id uuid;
  _subtotal numeric(14,2) := 0; _itbis numeric(14,2) := 0; _total numeric(14,2) := 0;
  _desc_abs numeric(14,2);
  _line jsonb; _ls numeric; _li numeric;
  _cuenta_caja uuid; _cuenta_cxc uuid; _cuenta_ingresos uuid; _cuenta_itbis uuid;
  _cuota jsonb; _num integer := 0;
  _old RECORD;
  _had_payments boolean;
BEGIN
  -- C1b (B-014): mismo permiso que el menú
  IF NOT (public.has_role(auth.uid(), 'administrador') OR public.has_role(auth.uid(), 'contador') OR public.has_role(auth.uid(), 'agente_facturacion')) THEN RAISE EXCEPTION 'Sin permiso'; END IF;
  _user := auth.uid();
  _tenant := public.current_tenant_id();  -- C1b (B-052): exige 2FA si está activa
  IF _tenant IS NULL THEN RAISE EXCEPTION 'Sin tenant'; END IF;

  SELECT * INTO _f FROM public.facturas WHERE id = _factura_id AND tenant_id = _tenant;
  IF _f IS NULL THEN RAISE EXCEPTION 'Factura no encontrada'; END IF;
  IF _f.estado IN ('anulada','cerrada') THEN
    RAISE EXCEPTION 'Factura % no puede editarse', _f.estado;
  END IF;

  _had_payments := (_f.monto_pagado > 0) OR EXISTS(SELECT 1 FROM public.cobros WHERE factura_id = _factura_id);

  FOR _line IN SELECT * FROM jsonb_array_elements(_lineas) LOOP
    _ls := (_line->>'cantidad')::numeric * (_line->>'precio')::numeric;
    _li := _ls * ((_line->>'tasa_itbis')::numeric / 100.0);
    _subtotal := _subtotal + _ls; _itbis := _itbis + _li;
  END LOOP;
  _desc_abs := public.calcular_descuento_abs(_subtotal, _tipo_descuento, _descuento_valor);
  _total := _subtotal - _desc_abs + _itbis;

  -- Revertir stock
  FOR _old IN SELECT producto_id, cantidad FROM public.factura_lineas WHERE factura_id = _factura_id AND producto_id IS NOT NULL LOOP
    UPDATE public.productos SET stock = stock + _old.cantidad WHERE id = _old.producto_id AND controla_inventario = true;
    INSERT INTO public.movimientos_inventario(tenant_id, producto_id, tipo, cantidad, stock_anterior, stock_nuevo, motivo, factura_id, fecha, created_by)
    SELECT _tenant, p.id, 'anulacion_venta', _old.cantidad, p.stock - _old.cantidad, p.stock, 'Edición de factura', _factura_id, CURRENT_DATE, _user
    FROM public.productos p WHERE p.id = _old.producto_id AND p.controla_inventario = true;
  END LOOP;

  DELETE FROM public.factura_lineas WHERE factura_id = _factura_id;
  DELETE FROM public.factura_cuotas WHERE factura_id = _factura_id;
  IF _f.asiento_id IS NOT NULL THEN
    DELETE FROM public.asiento_lineas WHERE asiento_id = _f.asiento_id;
    DELETE FROM public.asientos_contables WHERE id = _f.asiento_id;
  END IF;

  UPDATE public.facturas SET
    cliente_id = _cliente_id, condicion_pago = _condicion, fecha = _fecha,
    subtotal = _subtotal, descuento = _desc_abs, tipo_descuento = _tipo_descuento,
    descuento_valor = _descuento_valor, itbis = _itbis, total = _total,
    estado = CASE
      WHEN _f.monto_pagado >= _total AND _total > 0 THEN 'pagada'::estado_factura
      WHEN _condicion='contado' AND _f.monto_pagado=0 THEN 'pagada'::estado_factura
      ELSE 'pendiente'::estado_factura END,
    asiento_id = NULL
  WHERE id = _factura_id;

  -- Reinsertar líneas
  FOR _line IN SELECT * FROM jsonb_array_elements(_lineas) LOOP
    _ls := (_line->>'cantidad')::numeric * (_line->>'precio')::numeric;
    _li := _ls * ((_line->>'tasa_itbis')::numeric / 100.0);
    INSERT INTO public.factura_lineas(tenant_id, factura_id, producto_id, descripcion, cantidad, precio, tasa_itbis, subtotal, itbis)
    VALUES (_tenant, _factura_id, NULLIF(_line->>'producto_id','')::uuid, _line->>'descripcion',
            (_line->>'cantidad')::numeric, (_line->>'precio')::numeric, (_line->>'tasa_itbis')::numeric, _ls, _li);
  END LOOP;

  IF _condicion = 'credito' AND _cuotas IS NOT NULL THEN
    FOR _cuota IN SELECT * FROM jsonb_array_elements(_cuotas) LOOP
      _num := _num + 1;
      INSERT INTO public.factura_cuotas(tenant_id, factura_id, numero_cuota, fecha_vencimiento, monto)
      VALUES (_tenant, _factura_id, _num, (_cuota->>'fecha')::date, (_cuota->>'monto')::numeric);
    END LOOP;
  END IF;

  SELECT id INTO _cuenta_caja FROM public.cuentas_contables WHERE tenant_id=_tenant AND codigo='1.1.01.01';
  SELECT id INTO _cuenta_cxc FROM public.cuentas_contables WHERE tenant_id=_tenant AND codigo='1.1.02.01';
  SELECT id INTO _cuenta_ingresos FROM public.cuentas_contables WHERE tenant_id=_tenant AND codigo='4.1.01.01';
  SELECT id INTO _cuenta_itbis FROM public.cuentas_contables WHERE tenant_id=_tenant AND codigo='2.1.02.01';

  INSERT INTO public.asientos_contables (tenant_id, fecha, concepto, origen, origen_id, total_debito, total_credito)
  VALUES (_tenant, _fecha, 'Factura ' || _f.ncf || ' (editada)', 'factura', _factura_id, _total, _total)
  RETURNING id INTO _asiento_id;

  INSERT INTO public.asiento_lineas (tenant_id, asiento_id, cuenta_id, debito, credito, descripcion)
  VALUES (_tenant, _asiento_id, CASE WHEN _condicion='contado' THEN _cuenta_caja ELSE _cuenta_cxc END, _total, 0, 'Factura ' || _f.ncf);
  INSERT INTO public.asiento_lineas (tenant_id, asiento_id, cuenta_id, debito, credito, descripcion)
  VALUES (_tenant, _asiento_id, _cuenta_ingresos, 0, _subtotal - _desc_abs, 'Ingresos ' || _f.ncf);
  IF _itbis > 0 THEN
    INSERT INTO public.asiento_lineas (tenant_id, asiento_id, cuenta_id, debito, credito, descripcion)
    VALUES (_tenant, _asiento_id, _cuenta_itbis, 0, _itbis, 'ITBIS ' || _f.ncf);
  END IF;

  UPDATE public.facturas SET asiento_id = _asiento_id WHERE id = _factura_id;

  INSERT INTO public.logs_auditoria(tenant_id, user_id, accion, tabla_afectada, registro_id, detalles)
  VALUES (_tenant, _user, 'editar_factura', 'facturas', _factura_id,
    jsonb_build_object('ncf', _f.ncf, 'tenia_pagos', _had_payments, 'total_anterior', _f.total, 'total_nuevo', _total));

  RETURN _factura_id;
END $function$
;

CREATE OR REPLACE FUNCTION public.actualizar_gasto(_gasto_id uuid, _fecha date, _proveedor_id uuid, _ncf text, _tipo_ncf_compra tipo_ncf_compra, _categoria categoria_gasto_606, _concepto text, _cuenta_gasto_id uuid, _condicion_pago condicion_pago, _fecha_vencimiento date, _subtotal numeric, _itbis numeric, _total numeric, _itbis_retenido numeric, _isr_retenido numeric, _cuenta_pago_id uuid, _notas text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  _tenant uuid; _user uuid; g RECORD; n RECORD;
  _sub numeric(14,2); _itb numeric(14,2); _tot numeric(14,2);
  _pagado numeric(14,2);
BEGIN
  -- C1b (B-014): mismo permiso que el menú
  IF NOT (public.has_role(auth.uid(), 'administrador') OR public.has_role(auth.uid(), 'contador')) THEN RAISE EXCEPTION 'Sin permiso'; END IF;
  _user := auth.uid();
  _tenant := public.current_tenant_id();  -- C1b (B-052): exige 2FA si está activa
  IF _tenant IS NULL THEN RAISE EXCEPTION 'Sin tenant'; END IF;

  SELECT * INTO g FROM public.gastos WHERE id = _gasto_id AND tenant_id = _tenant;
  IF g IS NULL THEN RAISE EXCEPTION 'Gasto no encontrado'; END IF;
  IF g.estado = 'anulado' THEN RAISE EXCEPTION 'Gasto anulado no puede editarse'; END IF;

  _itb := round(COALESCE(_itbis, 0), 2);
  _tot := round(COALESCE(_total, 0), 2);
  IF _tot <= 0 THEN
    _sub := round(COALESCE(_subtotal, 0), 2);
    _tot := _sub + _itb;
  ELSE
    _sub := _tot - _itb;
  END IF;
  IF _sub < 0 THEN RAISE EXCEPTION 'El ITBIS no puede ser mayor que el total'; END IF;

  SELECT COALESCE(SUM(monto), 0) INTO _pagado FROM public.pagos_gasto WHERE gasto_id = _gasto_id;

  -- Borrar asiento del gasto (los asientos de pagos se conservan)
  IF g.asiento_id IS NOT NULL THEN
    DELETE FROM public.asiento_lineas WHERE asiento_id = g.asiento_id;
    DELETE FROM public.asientos_contables WHERE id = g.asiento_id;
  END IF;

  UPDATE public.gastos SET
    fecha = _fecha, proveedor_id = _proveedor_id, ncf = NULLIF(_ncf,''),
    tipo_ncf_compra = _tipo_ncf_compra, categoria = _categoria,
    concepto = _concepto, cuenta_gasto_id = _cuenta_gasto_id,
    condicion_pago = _condicion_pago, fecha_vencimiento = _fecha_vencimiento,
    subtotal = _sub, itbis = _itb, total = _tot,
    itbis_retenido = COALESCE(_itbis_retenido,0), isr_retenido = COALESCE(_isr_retenido,0),
    cuenta_pago_id = CASE WHEN _condicion_pago = 'contado' THEN _cuenta_pago_id ELSE NULL END,
    notas = _notas,
    asiento_id = NULL,
    estado = 'pendiente',
    monto_pagado = _pagado
  WHERE id = _gasto_id;

  -- Regenerar asiento del gasto
  PERFORM public.registrar_gasto(_gasto_id);

  -- Ajustar estado según pagos previamente registrados
  IF _pagado > 0 THEN
    UPDATE public.gastos
      SET monto_pagado = _pagado,
          estado = CASE WHEN _pagado >= _tot - COALESCE(_itbis_retenido,0) - COALESCE(_isr_retenido,0)
                        THEN 'pagado'::public.estado_gasto ELSE 'pendiente'::public.estado_gasto END
    WHERE id = _gasto_id;
  END IF;

  SELECT * INTO n FROM public.gastos WHERE id = _gasto_id;

  INSERT INTO public.logs_auditoria (tenant_id, user_id, accion, tabla_afectada, registro_id, detalles)
  VALUES (_tenant, _user, 'Edicion de Gasto', 'gastos', _gasto_id,
    jsonb_build_object(
      'antes', jsonb_build_object(
        'fecha', g.fecha, 'proveedor_id', g.proveedor_id, 'ncf', g.ncf,
        'tipo_ncf_compra', g.tipo_ncf_compra, 'categoria', g.categoria, 'concepto', g.concepto,
        'cuenta_gasto_id', g.cuenta_gasto_id, 'condicion_pago', g.condicion_pago,
        'fecha_vencimiento', g.fecha_vencimiento, 'subtotal', g.subtotal, 'itbis', g.itbis,
        'itbis_retenido', g.itbis_retenido, 'isr_retenido', g.isr_retenido, 'total', g.total,
        'estado', g.estado, 'monto_pagado', g.monto_pagado, 'notas', g.notas),
      'despues', jsonb_build_object(
        'fecha', n.fecha, 'proveedor_id', n.proveedor_id, 'ncf', n.ncf,
        'tipo_ncf_compra', n.tipo_ncf_compra, 'categoria', n.categoria, 'concepto', n.concepto,
        'cuenta_gasto_id', n.cuenta_gasto_id, 'condicion_pago', n.condicion_pago,
        'fecha_vencimiento', n.fecha_vencimiento, 'subtotal', n.subtotal, 'itbis', n.itbis,
        'itbis_retenido', n.itbis_retenido, 'isr_retenido', n.isr_retenido, 'total', n.total,
        'estado', n.estado, 'monto_pagado', n.monto_pagado, 'notas', n.notas)
    ));

  RETURN _gasto_id;
END $function$
;

CREATE OR REPLACE FUNCTION public.anular_cobro(_cobro_id uuid, _motivo text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  _cobro public.cobros%ROWTYPE;
  _user uuid := auth.uid();
  _antes jsonb; _asiento_old uuid;
  _tenant_actual uuid;
BEGIN
  -- C1b (B-014): mismo permiso que el menú
  IF NOT (public.has_role(auth.uid(), 'administrador') OR public.has_role(auth.uid(), 'contador') OR public.has_role(auth.uid(), 'agente_facturacion')) THEN RAISE EXCEPTION 'Sin permiso'; END IF;
  IF _user IS NULL THEN RAISE EXCEPTION 'No autenticado'; END IF;
  _tenant_actual := public.current_tenant_id();
  IF _tenant_actual IS NULL THEN RAISE EXCEPTION 'Sin tenant'; END IF;

  IF _motivo IS NULL OR length(trim(_motivo)) < 3 THEN
    RAISE EXCEPTION 'Debe indicar un motivo de anulacion';
  END IF;
  SELECT * INTO _cobro FROM public.cobros WHERE id = _cobro_id AND tenant_id = _tenant_actual;
  IF NOT FOUND THEN RAISE EXCEPTION 'Cobro no encontrado'; END IF;
  IF _cobro.estado = 'anulado' THEN RAISE EXCEPTION 'El cobro ya esta anulado'; END IF;

  _antes := to_jsonb(_cobro);
  _asiento_old := _cobro.asiento_id;

  UPDATE public.cobros SET estado='anulado', motivo_estado=_motivo, asiento_id=NULL,
    updated_at=now(), updated_by=_user
  WHERE id=_cobro_id;

  IF _asiento_old IS NOT NULL THEN
    DELETE FROM public.asiento_lineas WHERE asiento_id = _asiento_old;
    DELETE FROM public.asientos_contables WHERE id = _asiento_old;
  END IF;

  UPDATE public.facturas
  SET monto_pagado = GREATEST(COALESCE(monto_pagado,0) - _cobro.monto, 0)
  WHERE id = _cobro.factura_id;

  UPDATE public.facturas SET estado = CASE
    WHEN COALESCE(monto_pagado,0) >= total THEN 'pagada'::estado_factura
    ELSE 'pendiente'::estado_factura END
  WHERE id=_cobro.factura_id AND estado NOT IN ('anulada','cerrada');

  INSERT INTO public.logs_auditoria (tenant_id,user_id,accion,tabla_afectada,registro_id,detalles)
  VALUES (_cobro.tenant_id,_user,'anular_cobro','cobros',_cobro_id,
    jsonb_build_object('antes',_antes,'motivo',_motivo));
END; $function$
;

CREATE OR REPLACE FUNCTION public.anular_factura(_factura_id uuid, _motivo text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  _tenant uuid; _user uuid; _f RECORD; _old RECORD;
  _rev_id uuid; _l RECORD;
BEGIN
  -- C1b (B-014): mismo permiso que el menú
  IF NOT (public.has_role(auth.uid(), 'administrador') OR public.has_role(auth.uid(), 'contador')) THEN RAISE EXCEPTION 'Sin permiso'; END IF;
  _user := auth.uid();
  _tenant := public.current_tenant_id();  -- C1b (B-052): exige 2FA si está activa
  IF _tenant IS NULL THEN RAISE EXCEPTION 'Sin tenant'; END IF;
  IF _motivo IS NULL OR length(trim(_motivo)) < 3 THEN RAISE EXCEPTION 'Motivo requerido'; END IF;

  SELECT * INTO _f FROM public.facturas WHERE id = _factura_id AND tenant_id = _tenant;
  IF _f IS NULL THEN RAISE EXCEPTION 'Factura no encontrada'; END IF;
  IF _f.estado = 'anulada' THEN RAISE EXCEPTION 'Factura ya está anulada'; END IF;

  -- Restaurar stock
  FOR _old IN SELECT producto_id, cantidad FROM public.factura_lineas WHERE factura_id = _factura_id AND producto_id IS NOT NULL LOOP
    UPDATE public.productos SET stock = stock + _old.cantidad WHERE id = _old.producto_id AND controla_inventario = true;
    INSERT INTO public.movimientos_inventario(tenant_id, producto_id, tipo, cantidad, stock_anterior, stock_nuevo, motivo, factura_id, fecha, created_by)
    SELECT _tenant, p.id, 'anulacion_venta', _old.cantidad, p.stock - _old.cantidad, p.stock, 'Anulación factura: ' || _motivo, _factura_id, CURRENT_DATE, _user
    FROM public.productos p WHERE p.id = _old.producto_id AND p.controla_inventario = true;
  END LOOP;

  -- Asiento de reversión: se conserva el asiento original y se registra uno inverso
  IF _f.asiento_id IS NOT NULL THEN
    INSERT INTO public.asientos_contables (tenant_id, fecha, concepto, origen, origen_id, total_debito, total_credito)
    SELECT _tenant, CURRENT_DATE,
      'Anulación factura ' || _f.ncf || ' — ' || _motivo,
      'anulacion_factura', _factura_id, a.total_credito, a.total_debito
    FROM public.asientos_contables a WHERE a.id = _f.asiento_id
    RETURNING id INTO _rev_id;

    IF _rev_id IS NOT NULL THEN
      FOR _l IN SELECT cuenta_id, debito, credito, descripcion FROM public.asiento_lineas WHERE asiento_id = _f.asiento_id LOOP
        INSERT INTO public.asiento_lineas (tenant_id, asiento_id, cuenta_id, debito, credito, descripcion)
        VALUES (_tenant, _rev_id, _l.cuenta_id, _l.credito, _l.debito, 'Reversión: ' || COALESCE(_l.descripcion, ''));
      END LOOP;
    END IF;
  END IF;

  UPDATE public.facturas SET estado='anulada', motivo_estado=_motivo WHERE id=_factura_id;

  INSERT INTO public.logs_auditoria(tenant_id, user_id, accion, tabla_afectada, registro_id, detalles)
  VALUES (_tenant, _user, 'anular_factura', 'facturas', _factura_id,
    jsonb_build_object('ncf', _f.ncf, 'motivo', _motivo, 'monto_pagado', _f.monto_pagado, 'total', _f.total, 'asiento_reversion', _rev_id));
END $function$
;

CREATE OR REPLACE FUNCTION public.aplicar_pago_prestamos_nomina(_nomina_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  _tenant uuid; _det RECORD; _factor numeric; _nom RECORD;
  _prest RECORD; _restante numeric; _aplicar numeric;
BEGIN
  -- C1b (B-014): mismo permiso que el menú
  IF NOT (public.has_role(auth.uid(), 'administrador') OR public.has_role(auth.uid(), 'contador')) THEN RAISE EXCEPTION 'Sin permiso'; END IF;
  _tenant := public.current_tenant_id();  -- C1b (B-052): exige 2FA si está activa
  SELECT * INTO _nom FROM nominas WHERE id = _nomina_id;
  _factor := CASE _nom.forma_pago WHEN 'mensual' THEN 1.0 WHEN 'quincenal' THEN 0.5 ELSE 12.0/52.0 END;
  FOR _det IN SELECT * FROM nomina_detalle WHERE nomina_id = _nomina_id AND otras_deducciones > 0 LOOP
    _restante := _det.otras_deducciones;
    FOR _prest IN SELECT * FROM prestamos_empleado
      WHERE tenant_id = _tenant AND empleado_id = _det.empleado_id
        AND estado = 'activo' AND descontar_en_nomina = true
      ORDER BY created_at LOOP
      EXIT WHEN _restante <= 0;
      _aplicar := LEAST(_restante, _prest.saldo, ROUND(_prest.cuota * _factor, 2));
      UPDATE prestamos_empleado SET saldo = saldo - _aplicar,
        estado = CASE WHEN saldo - _aplicar <= 0.01 THEN 'pagado'::estado_prestamo ELSE estado END
        WHERE id = _prest.id;
      _restante := _restante - _aplicar;
    END LOOP;
  END LOOP;
END $function$
;

CREATE OR REPLACE FUNCTION public.cerrar_factura(_factura_id uuid, _motivo text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  _tenant uuid; _user uuid; _f RECORD;
BEGIN
  -- C1b (B-014): mismo permiso que el menú
  IF NOT (public.has_role(auth.uid(), 'administrador') OR public.has_role(auth.uid(), 'contador')) THEN RAISE EXCEPTION 'Sin permiso'; END IF;
  _user := auth.uid();
  _tenant := public.current_tenant_id();  -- C1b (B-052): exige 2FA si está activa
  IF _tenant IS NULL THEN RAISE EXCEPTION 'Sin tenant'; END IF;
  IF _motivo IS NULL OR length(trim(_motivo)) < 3 THEN RAISE EXCEPTION 'Motivo requerido'; END IF;

  SELECT * INTO _f FROM public.facturas WHERE id = _factura_id AND tenant_id = _tenant;
  IF _f IS NULL THEN RAISE EXCEPTION 'Factura no encontrada'; END IF;
  IF _f.estado IN ('cerrada','anulada','pagada') THEN
    RAISE EXCEPTION 'Factura % no puede cerrarse', _f.estado;
  END IF;

  UPDATE public.facturas SET estado='cerrada', motivo_estado=_motivo WHERE id=_factura_id;

  INSERT INTO public.logs_auditoria(tenant_id, user_id, accion, tabla_afectada, registro_id, detalles)
  VALUES (_tenant, _user, 'cerrar_factura', 'facturas', _factura_id,
    jsonb_build_object('ncf', _f.ncf, 'motivo', _motivo, 'monto_pagado', _f.monto_pagado, 'total', _f.total, 'saldo_pendiente', _f.total - _f.monto_pagado));
END $function$
;

CREATE OR REPLACE FUNCTION public.cerrar_nomina(_nomina_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  _tenant uuid; _user uuid; _nom RECORD; _asiento_id uuid;
  _c_sueldo uuid; _c_tss_gasto uuid; _c_infotep_gasto uuid;
  _c_sueldo_pag uuid; _c_tss_pag uuid; _c_isr_pag uuid;
  _tot_bruto numeric; _tot_tss_pat numeric; _tot_infotep numeric;
  _tot_sfs_e numeric; _tot_afp_e numeric; _tot_isr numeric; _tot_neto numeric;
  _tot_tss_total numeric;
BEGIN
  -- C1b (B-014): mismo permiso que el menú
  IF NOT (public.has_role(auth.uid(), 'administrador') OR public.has_role(auth.uid(), 'contador')) THEN RAISE EXCEPTION 'Sin permiso'; END IF;
  _user := auth.uid();
  _tenant := public.current_tenant_id();  -- C1b (B-052): exige 2FA si está activa
  SELECT * INTO _nom FROM nominas WHERE id = _nomina_id AND tenant_id = _tenant;
  IF _nom IS NULL THEN RAISE EXCEPTION 'Nómina no encontrada'; END IF;
  IF _nom.estado <> 'borrador' THEN RAISE EXCEPTION 'Solo se puede cerrar una nómina en borrador'; END IF;

  SELECT COALESCE(SUM(total_ingresos),0), COALESCE(SUM(sfs_patronal + afp_patronal + srl_patronal),0),
    COALESCE(SUM(infotep_patronal),0), COALESCE(SUM(sfs),0), COALESCE(SUM(afp),0),
    COALESCE(SUM(isr),0), COALESCE(SUM(neto_pagar),0)
  INTO _tot_bruto, _tot_tss_pat, _tot_infotep, _tot_sfs_e, _tot_afp_e, _tot_isr, _tot_neto
  FROM nomina_detalle WHERE nomina_id = _nomina_id;

  IF _tot_bruto = 0 THEN RAISE EXCEPTION 'La nómina no tiene empleados procesados'; END IF;
  _tot_tss_total := _tot_tss_pat + _tot_sfs_e + _tot_afp_e;

  SELECT id INTO _c_sueldo FROM cuentas_contables WHERE tenant_id=_tenant AND codigo='6.1.02.01';
  SELECT id INTO _c_tss_gasto FROM cuentas_contables WHERE tenant_id=_tenant AND codigo='6.1.02.02';
  SELECT id INTO _c_infotep_gasto FROM cuentas_contables WHERE tenant_id=_tenant AND codigo='6.1.02.03';
  SELECT id INTO _c_sueldo_pag FROM cuentas_contables WHERE tenant_id=_tenant AND codigo='2.1.03.01';
  SELECT id INTO _c_tss_pag FROM cuentas_contables WHERE tenant_id=_tenant AND codigo='2.1.03.02';
  SELECT id INTO _c_isr_pag FROM cuentas_contables WHERE tenant_id=_tenant AND codigo='2.1.03.03';

  INSERT INTO asientos_contables(tenant_id, fecha, concepto, origen, origen_id, total_debito, total_credito)
  VALUES (_tenant, _nom.fecha_pago, 'Nomina ' || _nom.nombre, 'nomina', _nomina_id,
          _tot_bruto + _tot_tss_pat + _tot_infotep, _tot_neto + _tot_tss_total + _tot_isr + _tot_infotep)
  RETURNING id INTO _asiento_id;

  INSERT INTO asiento_lineas(tenant_id, asiento_id, cuenta_id, debito, credito, descripcion)
  VALUES (_tenant, _asiento_id, _c_sueldo, _tot_bruto, 0, 'Sueldos brutos');
  IF _tot_tss_pat > 0 THEN INSERT INTO asiento_lineas(tenant_id, asiento_id, cuenta_id, debito, credito, descripcion)
    VALUES (_tenant, _asiento_id, _c_tss_gasto, _tot_tss_pat, 0, 'TSS aporte patronal'); END IF;
  IF _tot_infotep > 0 THEN INSERT INTO asiento_lineas(tenant_id, asiento_id, cuenta_id, debito, credito, descripcion)
    VALUES (_tenant, _asiento_id, _c_infotep_gasto, _tot_infotep, 0, 'INFOTEP'); END IF;
  INSERT INTO asiento_lineas(tenant_id, asiento_id, cuenta_id, debito, credito, descripcion)
  VALUES (_tenant, _asiento_id, _c_sueldo_pag, 0, _tot_neto, 'Sueldos por pagar');
  IF _tot_tss_total + _tot_infotep > 0 THEN INSERT INTO asiento_lineas(tenant_id, asiento_id, cuenta_id, debito, credito, descripcion)
    VALUES (_tenant, _asiento_id, _c_tss_pag, 0, _tot_tss_total + _tot_infotep, 'TSS e INFOTEP por pagar'); END IF;
  IF _tot_isr > 0 THEN INSERT INTO asiento_lineas(tenant_id, asiento_id, cuenta_id, debito, credito, descripcion)
    VALUES (_tenant, _asiento_id, _c_isr_pag, 0, _tot_isr, 'ISR asalariados retenido'); END IF;

  UPDATE nominas SET estado='cerrada', asiento_id=_asiento_id WHERE id=_nomina_id;
  PERFORM public.aplicar_pago_prestamos_nomina(_nomina_id);

  INSERT INTO logs_auditoria(tenant_id, user_id, accion, tabla_afectada, registro_id, detalles)
  VALUES (_tenant, _user, 'Cierre de Nomina', 'nominas', _nomina_id,
          jsonb_build_object('nombre', _nom.nombre, 'neto', _tot_neto));
  RETURN _asiento_id;
END $function$
;

CREATE OR REPLACE FUNCTION public.convertir_cotizacion_a_factura(_cotizacion_id uuid, _tipo_ncf tipo_ncf, _condicion condicion_pago, _cuotas jsonb DEFAULT NULL::jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  _tenant uuid; _cot RECORD; _lineas jsonb; _factura_id uuid;
BEGIN
  -- C1b (B-014): mismo permiso que el menú
  IF NOT (public.has_role(auth.uid(), 'administrador') OR public.has_role(auth.uid(), 'contador') OR public.has_role(auth.uid(), 'agente_facturacion')) THEN RAISE EXCEPTION 'Sin permiso'; END IF;
  _tenant := public.current_tenant_id();  -- C1b (B-052): exige 2FA si está activa
  SELECT * INTO _cot FROM public.cotizaciones WHERE id = _cotizacion_id AND tenant_id = _tenant;
  IF _cot IS NULL THEN RAISE EXCEPTION 'Cotización no encontrada'; END IF;

  SELECT jsonb_agg(jsonb_build_object('descripcion', descripcion, 'cantidad', cantidad, 'precio', precio, 'tasa_itbis', tasa_itbis))
    INTO _lineas FROM public.cotizacion_lineas WHERE cotizacion_id = _cotizacion_id;

  _factura_id := public.crear_factura(_cot.cliente_id, _tipo_ncf, _condicion, CURRENT_DATE,
    _cot.tipo_descuento, _cot.descuento_valor, _lineas, _cuotas);

  UPDATE public.cotizaciones SET estado = 'convertida', factura_id = _factura_id WHERE id = _cotizacion_id;
  RETURN _factura_id;
END $function$
;

CREATE OR REPLACE FUNCTION public.crear_cotizacion(_cliente_id uuid, _fecha date, _validez_dias integer, _tipo_descuento tipo_descuento, _descuento_valor numeric, _notas text, _lineas jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  _tenant uuid; _user uuid; _id uuid; _numero text;
  _subtotal numeric(14,2) := 0; _itbis numeric(14,2) := 0; _desc_abs numeric(14,2);
  _line jsonb; _ls numeric; _li numeric; _next bigint;
BEGIN
  -- C1b (B-014): mismo permiso que el menú
  IF NOT (public.has_role(auth.uid(), 'administrador') OR public.has_role(auth.uid(), 'contador') OR public.has_role(auth.uid(), 'agente_facturacion')) THEN RAISE EXCEPTION 'Sin permiso'; END IF;
  _user := auth.uid();
  _tenant := public.current_tenant_id();  -- C1b (B-052): exige 2FA si está activa
  IF _tenant IS NULL THEN RAISE EXCEPTION 'Sin tenant'; END IF;

  SELECT COALESCE(MAX(SUBSTRING(numero FROM 'COT-(\d+)')::bigint), 0) + 1
    INTO _next FROM public.cotizaciones WHERE tenant_id = _tenant;
  _numero := 'COT-' || lpad(_next::text, 6, '0');

  FOR _line IN SELECT * FROM jsonb_array_elements(_lineas) LOOP
    _ls := (_line->>'cantidad')::numeric * (_line->>'precio')::numeric;
    _li := _ls * ((_line->>'tasa_itbis')::numeric / 100.0);
    _subtotal := _subtotal + _ls;
    _itbis := _itbis + _li;
  END LOOP;

  _desc_abs := public.calcular_descuento_abs(_subtotal, _tipo_descuento, _descuento_valor);

  INSERT INTO public.cotizaciones(tenant_id, numero, cliente_id, fecha, validez_dias, notas,
    subtotal, tipo_descuento, descuento_valor, descuento, itbis, total, created_by, estado)
  VALUES (_tenant, _numero, _cliente_id, _fecha, _validez_dias, _notas,
    _subtotal, _tipo_descuento, _descuento_valor, _desc_abs, _itbis,
    _subtotal - _desc_abs + _itbis, _user, 'borrador')
  RETURNING id INTO _id;

  FOR _line IN SELECT * FROM jsonb_array_elements(_lineas) LOOP
    _ls := (_line->>'cantidad')::numeric * (_line->>'precio')::numeric;
    _li := _ls * ((_line->>'tasa_itbis')::numeric / 100.0);
    INSERT INTO public.cotizacion_lineas(tenant_id, cotizacion_id, descripcion, cantidad, precio, tasa_itbis, subtotal, itbis, total)
    VALUES (_tenant, _id, _line->>'descripcion', (_line->>'cantidad')::numeric, (_line->>'precio')::numeric,
            (_line->>'tasa_itbis')::numeric, _ls, _li, _ls + _li);
  END LOOP;

  RETURN _id;
END $function$
;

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

CREATE OR REPLACE FUNCTION public.editar_cobro(_cobro_id uuid, _monto numeric, _fecha date, _metodo text, _banco_id uuid, _nota text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  _cobro public.cobros%ROWTYPE;
  _fact public.facturas%ROWTYPE;
  _tenant uuid; _user uuid := auth.uid();
  _antes jsonb; _despues jsonb;
  _cuenta_caja uuid; _cuenta_cxc uuid; _nuevo_asiento uuid;
  _tenant_actual uuid;
BEGIN
  -- C1b (B-014): mismo permiso que el menú
  IF NOT (public.has_role(auth.uid(), 'administrador') OR public.has_role(auth.uid(), 'contador') OR public.has_role(auth.uid(), 'agente_facturacion')) THEN RAISE EXCEPTION 'Sin permiso'; END IF;
  IF _user IS NULL THEN RAISE EXCEPTION 'No autenticado'; END IF;
  _tenant_actual := public.current_tenant_id();
  IF _tenant_actual IS NULL THEN RAISE EXCEPTION 'Sin tenant'; END IF;

  SELECT * INTO _cobro FROM public.cobros WHERE id = _cobro_id AND tenant_id = _tenant_actual;
  IF NOT FOUND THEN RAISE EXCEPTION 'Cobro no encontrado'; END IF;
  IF _cobro.estado = 'anulado' THEN RAISE EXCEPTION 'No se puede editar un cobro anulado'; END IF;
  IF _banco_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.bancos WHERE id = _banco_id AND tenant_id = _tenant_actual) THEN
    RAISE EXCEPTION 'Banco no válido';
  END IF;
  SELECT * INTO _fact FROM public.facturas WHERE id = _cobro.factura_id;
  IF _fact.estado = 'anulada' THEN RAISE EXCEPTION 'La factura asociada esta anulada'; END IF;
  IF _fact.estado = 'cerrada' THEN RAISE EXCEPTION 'La factura asociada esta cerrada'; END IF;
  _tenant := _cobro.tenant_id;
  _antes := jsonb_build_object('monto',_cobro.monto,'fecha',_cobro.fecha,'metodo',_cobro.metodo,
    'banco_id',_cobro.banco_id,'nota',_cobro.nota,'asiento_id',_cobro.asiento_id);

  IF _cobro.asiento_id IS NOT NULL THEN
    UPDATE public.cobros SET asiento_id = NULL WHERE id = _cobro_id;
    DELETE FROM public.asiento_lineas WHERE asiento_id = _cobro.asiento_id;
    DELETE FROM public.asientos_contables WHERE id = _cobro.asiento_id;
  END IF;

  UPDATE public.facturas SET monto_pagado = COALESCE(monto_pagado,0) - _cobro.monto + _monto
  WHERE id = _cobro.factura_id;

  SELECT id INTO _cuenta_caja FROM public.cuentas_contables WHERE tenant_id=_tenant AND codigo='1101' LIMIT 1;
  SELECT id INTO _cuenta_cxc  FROM public.cuentas_contables WHERE tenant_id=_tenant AND codigo='1102' LIMIT 1;
  IF _cuenta_caja IS NOT NULL AND _cuenta_cxc IS NOT NULL THEN
    INSERT INTO public.asientos_contables (tenant_id,fecha,concepto,origen,origen_id,total_debito,total_credito)
    VALUES (_tenant,_fecha,'Cobro factura '||_fact.ncf,'cobro',_cobro_id,_monto,_monto)
    RETURNING id INTO _nuevo_asiento;
    INSERT INTO public.asiento_lineas (tenant_id,asiento_id,cuenta_id,debito,credito,descripcion)
    VALUES (_tenant,_nuevo_asiento,_cuenta_caja,_monto,0,'Cobro '||_fact.ncf);
    INSERT INTO public.asiento_lineas (tenant_id,asiento_id,cuenta_id,debito,credito,descripcion)
    VALUES (_tenant,_nuevo_asiento,_cuenta_cxc,0,_monto,'Cancelacion CxC '||_fact.ncf);
  END IF;

  UPDATE public.cobros SET monto=_monto, fecha=_fecha, metodo=_metodo,
    banco_id=_banco_id, nota=_nota, asiento_id=_nuevo_asiento,
    updated_at=now(), updated_by=_user
  WHERE id=_cobro_id;

  UPDATE public.facturas SET estado = CASE
    WHEN COALESCE(monto_pagado,0) >= total THEN 'pagada'::estado_factura
    ELSE 'pendiente'::estado_factura END
  WHERE id=_cobro.factura_id AND estado NOT IN ('anulada','cerrada');

  _despues := jsonb_build_object('monto',_monto,'fecha',_fecha,'metodo',_metodo,
    'banco_id',_banco_id,'nota',_nota,'asiento_id',_nuevo_asiento);
  INSERT INTO public.logs_auditoria (tenant_id,user_id,accion,tabla_afectada,registro_id,detalles)
  VALUES (_tenant,_user,'editar_cobro','cobros',_cobro_id,
    jsonb_build_object('antes',_antes,'despues',_despues));
END; $function$
;

CREATE OR REPLACE FUNCTION public.generar_facturas_recurrentes()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  _rec RECORD; _lineas jsonb; _cuotas jsonb; _new_id uuid; _count integer := 0;
  _interval interval; _monto_cuota numeric; _i integer;
BEGIN
  -- C1b (B-014, B-020): llamada por un usuario → rol y solo su empresa; sin usuario (cron) → todas
  IF auth.uid() IS NOT NULL AND NOT (public.has_role(auth.uid(), 'administrador') OR public.has_role(auth.uid(), 'agente_facturacion')) THEN RAISE EXCEPTION 'Sin permiso'; END IF;
  FOR _rec IN
    SELECT * FROM public.facturas_recurrentes
    WHERE activo = true AND proxima_emision <= CURRENT_DATE
      AND (auth.uid() IS NULL OR tenant_id = public.current_tenant_id())
      AND (fecha_fin IS NULL OR proxima_emision <= fecha_fin)
  LOOP
    SELECT jsonb_agg(jsonb_build_object('descripcion', descripcion, 'cantidad', cantidad, 'precio', precio, 'tasa_itbis', tasa_itbis))
      INTO _lineas FROM public.factura_recurrente_lineas WHERE recurrente_id = _rec.id;

    -- Calcular cuotas si aplica
    _cuotas := NULL;
    IF _rec.condicion_pago = 'credito' AND _rec.num_cuotas > 1 THEN
      _cuotas := '[]'::jsonb;
      FOR _i IN 1.._rec.num_cuotas LOOP
        _cuotas := _cuotas || jsonb_build_object(
          'fecha', (CURRENT_DATE + (_i * interval '1 month'))::text,
          'monto', 0  -- se ajusta abajo si necesario; por simplicidad se omite
        );
      END LOOP;
    END IF;

    -- Insertar como el creador original (sin auth.uid disponible aquí)
    -- Usamos inserción directa simplificada llamando a crear_factura no es trivial sin auth context.
    -- Estrategia: insertar manualmente
    PERFORM 1; -- placeholder

    _count := _count + 1;

    _interval := CASE _rec.frecuencia
      WHEN 'diaria' THEN interval '1 day'
      WHEN 'semanal' THEN interval '7 days'
      WHEN 'quincenal' THEN interval '15 days'
      WHEN 'mensual' THEN interval '1 month'
      WHEN 'bimestral' THEN interval '2 months'
      WHEN 'trimestral' THEN interval '3 months'
      WHEN 'anual' THEN interval '1 year'
    END;

    UPDATE public.facturas_recurrentes
      SET proxima_emision = proxima_emision + _interval
      WHERE id = _rec.id;
  END LOOP;
  RETURN _count;
END $function$
;

CREATE OR REPLACE FUNCTION public.generar_regalia_pascual(_anio integer)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  _tenant uuid; _user uuid; _nom_id uuid; _emp RECORD;
  _meses numeric; _monto numeric; _total numeric := 0;
BEGIN
  -- C1b (B-014): mismo permiso que el menú
  IF NOT (public.has_role(auth.uid(), 'administrador') OR public.has_role(auth.uid(), 'contador')) THEN RAISE EXCEPTION 'Sin permiso'; END IF;
  _user := auth.uid();
  _tenant := public.current_tenant_id();  -- C1b (B-052): exige 2FA si está activa

  INSERT INTO nominas(tenant_id, nombre, tipo, forma_pago, periodo_inicio, periodo_fin,
                       fecha_pago, estado, created_by)
  VALUES (_tenant, 'Regalía Pascual ' || _anio, 'regalia_pascual', 'mensual',
          make_date(_anio,1,1), make_date(_anio,12,31), make_date(_anio,12,20), 'borrador', _user)
  RETURNING id INTO _nom_id;

  FOR _emp IN SELECT * FROM empleados WHERE tenant_id = _tenant AND estado = 'activo' LOOP
    _meses := LEAST(12, GREATEST(0,
      EXTRACT(MONTH FROM LEAST(make_date(_anio,12,31), CURRENT_DATE)) -
      CASE WHEN EXTRACT(YEAR FROM _emp.fecha_ingreso)::int = _anio
           THEN EXTRACT(MONTH FROM _emp.fecha_ingreso)::int - 1 ELSE 0 END
    ));
    _monto := ROUND(_emp.salario_base * (_meses / 12.0), 2);
    IF _monto <= 0 THEN CONTINUE; END IF;

    INSERT INTO nomina_detalle(tenant_id, nomina_id, empleado_id, salario_base,
      total_ingresos, neto_pagar, total_deducciones)
    VALUES (_tenant, _nom_id, _emp.id, _emp.salario_base, _monto, _monto, 0);
    _total := _total + _monto;
  END LOOP;

  UPDATE nominas SET total_ingresos = _total, total_neto = _total WHERE id = _nom_id;
  RETURN _nom_id;
END $function$
;

CREATE OR REPLACE FUNCTION public.procesar_nomina(_nomina_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  _tenant uuid; _user uuid; _nom RECORD; _emp RECORD; _tasas RECORD;
  _det_id uuid; _factor numeric;
  _bruto numeric; _base_tss numeric; _sfs numeric; _afp numeric;
  _base_isr numeric; _isr numeric;
  _sfs_pat numeric; _afp_pat numeric; _srl numeric; _infotep numeric;
  _prestamo_total numeric;
  _total_ing numeric := 0; _total_ded numeric := 0; _total_neto numeric := 0; _total_pat numeric := 0;
  _count integer := 0;
BEGIN
  -- C1b (B-014): mismo permiso que el menú
  IF NOT (public.has_role(auth.uid(), 'administrador') OR public.has_role(auth.uid(), 'contador')) THEN RAISE EXCEPTION 'Sin permiso'; END IF;
  _user := auth.uid();
  _tenant := public.current_tenant_id();  -- C1b (B-052): exige 2FA si está activa
  SELECT * INTO _nom FROM nominas WHERE id = _nomina_id AND tenant_id = _tenant;
  IF _nom IS NULL THEN RAISE EXCEPTION 'Nómina no encontrada'; END IF;
  IF _nom.estado <> 'borrador' THEN RAISE EXCEPTION 'Solo se puede procesar una nómina en borrador'; END IF;
  IF _nom.tipo <> 'regular' THEN RAISE EXCEPTION 'Use generar_regalia_pascual para Regalía'; END IF;

  SELECT * INTO _tasas FROM tss_tasas WHERE tenant_id = _tenant AND activo = true
    ORDER BY vigente_desde DESC LIMIT 1;
  IF _tasas IS NULL THEN RAISE EXCEPTION 'No hay tasas TSS configuradas'; END IF;

  _factor := CASE _nom.forma_pago WHEN 'mensual' THEN 1.0 WHEN 'quincenal' THEN 0.5 WHEN 'semanal' THEN 12.0/52.0 END;
  DELETE FROM nomina_detalle WHERE nomina_id = _nomina_id;

  FOR _emp IN SELECT * FROM empleados
    WHERE tenant_id = _tenant AND estado = 'activo' AND forma_pago = _nom.forma_pago LOOP
    _bruto := ROUND(_emp.salario_base * _factor, 2);
    _base_tss := LEAST(_bruto, _tasas.tope_sfs * _factor);
    _sfs := ROUND(_base_tss * (_tasas.sfs_empleado/100.0), 2);
    _sfs_pat := ROUND(_base_tss * (_tasas.sfs_empleador/100.0), 2);
    _base_tss := LEAST(_bruto, _tasas.tope_afp * _factor);
    _afp := ROUND(_base_tss * (_tasas.afp_empleado/100.0), 2);
    _afp_pat := ROUND(_base_tss * (_tasas.afp_empleador/100.0), 2);
    _srl := ROUND(_base_tss * (_tasas.srl_empleador/100.0), 2);
    _infotep := ROUND(_bruto * (_tasas.infotep_empleador/100.0), 2);
    _base_isr := (_bruto - _sfs - _afp) / _factor;
    _isr := ROUND(public.calcular_isr_mensual(_tenant, _base_isr) * _factor, 2);

    SELECT COALESCE(SUM(LEAST(cuota, saldo)),0) INTO _prestamo_total
      FROM prestamos_empleado
      WHERE tenant_id = _tenant AND empleado_id = _emp.id
        AND estado = 'activo' AND descontar_en_nomina = true;
    _prestamo_total := ROUND(_prestamo_total * _factor, 2);

    INSERT INTO nomina_detalle(tenant_id, nomina_id, empleado_id, salario_base, total_ingresos,
      sfs, afp, isr, otras_deducciones, total_deducciones, neto_pagar,
      sfs_patronal, afp_patronal, srl_patronal, infotep_patronal)
    VALUES (_tenant, _nomina_id, _emp.id, _bruto, _bruto,
      _sfs, _afp, _isr, _prestamo_total, _sfs+_afp+_isr+_prestamo_total,
      _bruto-(_sfs+_afp+_isr+_prestamo_total),
      _sfs_pat, _afp_pat, _srl, _infotep)
    RETURNING id INTO _det_id;

    _total_ing := _total_ing + _bruto;
    _total_ded := _total_ded + _sfs + _afp + _isr + _prestamo_total;
    _total_neto := _total_neto + (_bruto - _sfs - _afp - _isr - _prestamo_total);
    _total_pat := _total_pat + _sfs_pat + _afp_pat + _srl + _infotep;
    _count := _count + 1;
  END LOOP;

  UPDATE nominas SET total_ingresos=_total_ing, total_deducciones=_total_ded,
    total_neto=_total_neto, total_aportes_patronales=_total_pat WHERE id = _nomina_id;
  RETURN _count;
END $function$
;

CREATE OR REPLACE FUNCTION public.registrar_cobro(_factura_id uuid, _monto numeric, _metodo text, _fecha date)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  _tenant UUID; _user UUID; _cobro_id UUID; _asiento_id UUID;
  _cuenta_caja UUID; _cuenta_cxc UUID;
  _fact RECORD;
BEGIN
  -- C1b (B-014): mismo permiso que el menú
  IF NOT (public.has_role(auth.uid(), 'administrador') OR public.has_role(auth.uid(), 'contador') OR public.has_role(auth.uid(), 'agente_facturacion')) THEN RAISE EXCEPTION 'Sin permiso'; END IF;
  _user := auth.uid();
  _tenant := public.current_tenant_id();  -- C1b (B-052): exige 2FA si está activa
  SELECT * INTO _fact FROM public.facturas WHERE id = _factura_id AND tenant_id = _tenant;
  IF _fact IS NULL THEN RAISE EXCEPTION 'Factura no encontrada'; END IF;

  SELECT id INTO _cuenta_caja FROM public.cuentas_contables WHERE tenant_id=_tenant AND codigo='1.1.01.01';
  SELECT id INTO _cuenta_cxc FROM public.cuentas_contables WHERE tenant_id=_tenant AND codigo='1.1.02.01';

  INSERT INTO public.asientos_contables (tenant_id, fecha, concepto, origen, origen_id, total_debito, total_credito)
  VALUES (_tenant, _fecha, 'Cobro Factura ' || _fact.ncf, 'cobro', _factura_id, _monto, _monto)
  RETURNING id INTO _asiento_id;

  INSERT INTO public.asiento_lineas (tenant_id, asiento_id, cuenta_id, debito, credito, descripcion)
  VALUES (_tenant, _asiento_id, _cuenta_caja, _monto, 0, 'Cobro ' || _fact.ncf);
  INSERT INTO public.asiento_lineas (tenant_id, asiento_id, cuenta_id, debito, credito, descripcion)
  VALUES (_tenant, _asiento_id, _cuenta_cxc, 0, _monto, 'Cancelacion CxC ' || _fact.ncf);

  INSERT INTO public.cobros (tenant_id, factura_id, fecha, monto, metodo, asiento_id, created_by)
  VALUES (_tenant, _factura_id, _fecha, _monto, _metodo, _asiento_id, _user)
  RETURNING id INTO _cobro_id;

  UPDATE public.facturas
    SET monto_pagado = monto_pagado + _monto,
        estado = CASE WHEN monto_pagado + _monto >= total THEN 'pagada'::estado_factura ELSE estado END
    WHERE id = _factura_id;

  INSERT INTO public.logs_auditoria (tenant_id, user_id, accion, tabla_afectada, registro_id, detalles)
  VALUES (_tenant, _user, 'Registro de Cobro', 'cobros', _cobro_id, jsonb_build_object('factura', _fact.ncf, 'monto', _monto));

  RETURN _cobro_id;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.registrar_cobro(_factura_id uuid, _monto numeric, _metodo text, _fecha date, _banco_id uuid DEFAULT NULL::uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  _tenant UUID; _user UUID; _cobro_id UUID; _asiento_id UUID;
  _cuenta_caja UUID; _cuenta_cxc UUID;
  _fact RECORD;
BEGIN
  -- C1b (B-014): mismo permiso que el menú
  IF NOT (public.has_role(auth.uid(), 'administrador') OR public.has_role(auth.uid(), 'contador') OR public.has_role(auth.uid(), 'agente_facturacion')) THEN RAISE EXCEPTION 'Sin permiso'; END IF;
  _user := auth.uid();
  _tenant := public.current_tenant_id();  -- C1b (B-052): exige 2FA si está activa
  SELECT * INTO _fact FROM public.facturas WHERE id = _factura_id AND tenant_id = _tenant;
  IF _fact IS NULL THEN RAISE EXCEPTION 'Factura no encontrada'; END IF;

  IF _banco_id IS NOT NULL THEN
    PERFORM 1 FROM public.bancos WHERE id = _banco_id AND tenant_id = _tenant;
    IF NOT FOUND THEN RAISE EXCEPTION 'Banco no válido'; END IF;
  END IF;

  SELECT id INTO _cuenta_caja FROM public.cuentas_contables WHERE tenant_id=_tenant AND codigo='1.1.01.01';
  SELECT id INTO _cuenta_cxc FROM public.cuentas_contables WHERE tenant_id=_tenant AND codigo='1.1.02.01';

  INSERT INTO public.asientos_contables (tenant_id, fecha, concepto, origen, origen_id, total_debito, total_credito)
  VALUES (_tenant, _fecha, 'Cobro Factura ' || _fact.ncf, 'cobro', _factura_id, _monto, _monto)
  RETURNING id INTO _asiento_id;

  INSERT INTO public.asiento_lineas (tenant_id, asiento_id, cuenta_id, debito, credito, descripcion)
  VALUES (_tenant, _asiento_id, _cuenta_caja, _monto, 0, 'Cobro ' || _fact.ncf);
  INSERT INTO public.asiento_lineas (tenant_id, asiento_id, cuenta_id, debito, credito, descripcion)
  VALUES (_tenant, _asiento_id, _cuenta_cxc, 0, _monto, 'Cancelacion CxC ' || _fact.ncf);

  INSERT INTO public.cobros (tenant_id, factura_id, fecha, monto, metodo, banco_id, asiento_id, created_by)
  VALUES (_tenant, _factura_id, _fecha, _monto, _metodo, _banco_id, _asiento_id, _user)
  RETURNING id INTO _cobro_id;

  UPDATE public.facturas
    SET monto_pagado = monto_pagado + _monto,
        estado = CASE WHEN monto_pagado + _monto >= total THEN 'pagada'::estado_factura ELSE estado END
    WHERE id = _factura_id;

  INSERT INTO public.logs_auditoria (tenant_id, user_id, accion, tabla_afectada, registro_id, detalles)
  VALUES (_tenant, _user, 'Registro de Cobro', 'cobros', _cobro_id, jsonb_build_object('factura', _fact.ncf, 'monto', _monto, 'metodo', _metodo, 'banco_id', _banco_id));

  RETURN _cobro_id;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.registrar_cobro(_factura_id uuid, _monto numeric, _metodo text, _fecha date, _banco_id uuid DEFAULT NULL::uuid, _nota text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  _tenant UUID; _user UUID; _cobro_id UUID; _asiento_id UUID;
  _cuenta_caja UUID; _cuenta_cxc UUID;
  _fact RECORD;
BEGIN
  -- C1b (B-014): mismo permiso que el menú
  IF NOT (public.has_role(auth.uid(), 'administrador') OR public.has_role(auth.uid(), 'contador') OR public.has_role(auth.uid(), 'agente_facturacion')) THEN RAISE EXCEPTION 'Sin permiso'; END IF;
  _user := auth.uid();
  _tenant := public.current_tenant_id();  -- C1b (B-052): exige 2FA si está activa
  SELECT * INTO _fact FROM public.facturas WHERE id = _factura_id AND tenant_id = _tenant;
  IF _fact IS NULL THEN RAISE EXCEPTION 'Factura no encontrada'; END IF;

  IF _banco_id IS NOT NULL THEN
    PERFORM 1 FROM public.bancos WHERE id = _banco_id AND tenant_id = _tenant;
    IF NOT FOUND THEN RAISE EXCEPTION 'Banco no válido'; END IF;
  END IF;

  SELECT id INTO _cuenta_caja FROM public.cuentas_contables WHERE tenant_id=_tenant AND codigo='1.1.01.01';
  SELECT id INTO _cuenta_cxc FROM public.cuentas_contables WHERE tenant_id=_tenant AND codigo='1.1.02.01';

  INSERT INTO public.asientos_contables (tenant_id, fecha, concepto, origen, origen_id, total_debito, total_credito)
  VALUES (_tenant, _fecha, 'Cobro Factura ' || _fact.ncf, 'cobro', _factura_id, _monto, _monto)
  RETURNING id INTO _asiento_id;

  INSERT INTO public.asiento_lineas (tenant_id, asiento_id, cuenta_id, debito, credito, descripcion)
  VALUES (_tenant, _asiento_id, _cuenta_caja, _monto, 0, 'Cobro ' || _fact.ncf);
  INSERT INTO public.asiento_lineas (tenant_id, asiento_id, cuenta_id, debito, credito, descripcion)
  VALUES (_tenant, _asiento_id, _cuenta_cxc, 0, _monto, 'Cancelacion CxC ' || _fact.ncf);

  INSERT INTO public.cobros (tenant_id, factura_id, fecha, monto, metodo, banco_id, nota, asiento_id, created_by)
  VALUES (_tenant, _factura_id, _fecha, _monto, _metodo, _banco_id, _nota, _asiento_id, _user)
  RETURNING id INTO _cobro_id;

  UPDATE public.facturas
    SET monto_pagado = monto_pagado + _monto,
        estado = CASE WHEN monto_pagado + _monto >= total THEN 'pagada'::estado_factura ELSE estado END
    WHERE id = _factura_id;

  INSERT INTO public.logs_auditoria (tenant_id, user_id, accion, tabla_afectada, registro_id, detalles)
  VALUES (_tenant, _user, 'Registro de Cobro', 'cobros', _cobro_id, jsonb_build_object('factura', _fact.ncf, 'monto', _monto, 'metodo', _metodo, 'banco_id', _banco_id, 'nota', _nota));

  RETURN _cobro_id;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.registrar_movimiento_inventario(_producto_id uuid, _tipo tipo_movimiento_inventario, _cantidad numeric, _motivo text, _fecha date DEFAULT CURRENT_DATE)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  _tenant uuid; _user uuid; _p RECORD; _delta numeric; _nuevo numeric; _id uuid;
BEGIN
  -- C1b (B-014): mismo permiso que el menú
  IF NOT (public.has_role(auth.uid(), 'administrador') OR public.has_role(auth.uid(), 'contador') OR public.has_role(auth.uid(), 'agente_facturacion')) THEN RAISE EXCEPTION 'Sin permiso'; END IF;
  _user := auth.uid();
  _tenant := public.current_tenant_id();  -- C1b (B-052): exige 2FA si está activa
  SELECT * INTO _p FROM productos WHERE id = _producto_id AND tenant_id = _tenant;
  IF _p IS NULL THEN RAISE EXCEPTION 'Producto no encontrado'; END IF;
  IF _cantidad <= 0 THEN RAISE EXCEPTION 'Cantidad debe ser mayor a 0'; END IF;

  _delta := CASE WHEN _tipo IN ('entrada','anulacion_venta') THEN _cantidad
                 WHEN _tipo IN ('salida','venta') THEN -_cantidad
                 WHEN _tipo = 'ajuste' THEN _cantidad - _p.stock
            END;
  _nuevo := _p.stock + _delta;

  INSERT INTO movimientos_inventario(tenant_id, producto_id, tipo, cantidad, stock_anterior, stock_nuevo, motivo, fecha, created_by)
  VALUES (_tenant, _producto_id, _tipo, ABS(_delta), _p.stock, _nuevo, _motivo, _fecha, _user)
  RETURNING id INTO _id;

  UPDATE productos SET stock = _nuevo WHERE id = _producto_id;
  RETURN _id;
END $function$
;

CREATE OR REPLACE FUNCTION public.registrar_pago_nomina(_nomina_id uuid, _cuenta_codigo text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  _tenant uuid; _user uuid; _nom RECORD; _asiento_id uuid;
  _c_banco uuid; _c_sueldo_pag uuid;
BEGIN
  -- C1b (B-014): mismo permiso que el menú
  IF NOT (public.has_role(auth.uid(), 'administrador') OR public.has_role(auth.uid(), 'contador')) THEN RAISE EXCEPTION 'Sin permiso'; END IF;
  _user := auth.uid();
  _tenant := public.current_tenant_id();  -- C1b (B-052): exige 2FA si está activa
  SELECT * INTO _nom FROM public.nominas WHERE id = _nomina_id AND tenant_id = _tenant;
  IF _nom IS NULL THEN RAISE EXCEPTION 'Nómina no encontrada'; END IF;
  IF _nom.estado <> 'cerrada' THEN RAISE EXCEPTION 'Solo se puede pagar una nómina cerrada'; END IF;

  SELECT id INTO _c_banco FROM public.cuentas_contables WHERE tenant_id=_tenant AND codigo=_cuenta_codigo;
  SELECT id INTO _c_sueldo_pag FROM public.cuentas_contables WHERE tenant_id=_tenant AND codigo='2.1.03.01';
  IF _c_banco IS NULL THEN RAISE EXCEPTION 'Cuenta de pago no encontrada'; END IF;

  INSERT INTO public.asientos_contables(tenant_id, fecha, concepto, origen, origen_id, total_debito, total_credito)
  VALUES (_tenant, CURRENT_DATE, 'Pago Nomina ' || _nom.nombre, 'pago_nomina', _nomina_id, _nom.total_neto, _nom.total_neto)
  RETURNING id INTO _asiento_id;

  INSERT INTO public.asiento_lineas(tenant_id, asiento_id, cuenta_id, debito, credito, descripcion)
  VALUES (_tenant, _asiento_id, _c_sueldo_pag, _nom.total_neto, 0, 'Cancelacion sueldos por pagar');
  INSERT INTO public.asiento_lineas(tenant_id, asiento_id, cuenta_id, debito, credito, descripcion)
  VALUES (_tenant, _asiento_id, _c_banco, 0, _nom.total_neto, 'Salida banco/caja');

  UPDATE public.nominas SET estado='pagada', asiento_pago_id=_asiento_id WHERE id=_nomina_id;
  RETURN _asiento_id;
END $function$
;

CREATE OR REPLACE FUNCTION public.registrar_terminacion(_empleado_id uuid, _motivo motivo_terminacion, _fecha_salida date, _otros numeric, _notas text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  _tenant uuid; _user uuid; _calc jsonb; _id uuid; _emp RECORD;
BEGIN
  -- C1b (B-014): mismo permiso que el menú
  IF NOT (public.has_role(auth.uid(), 'administrador') OR public.has_role(auth.uid(), 'contador')) THEN RAISE EXCEPTION 'Sin permiso'; END IF;
  _user := auth.uid();
  _tenant := public.current_tenant_id();  -- C1b (B-052): exige 2FA si está activa
  _calc := public.calcular_prestaciones(_empleado_id, _motivo, _fecha_salida);
  SELECT * INTO _emp FROM empleados WHERE id = _empleado_id;

  INSERT INTO terminaciones(tenant_id, empleado_id, fecha_salida, motivo, anos_servicio,
    salario_promedio, preaviso_dias, preaviso_monto, cesantia_dias, cesantia_monto,
    vacaciones_monto, regalia_monto, otros, total, notas, created_by)
  VALUES (_tenant, _empleado_id, _fecha_salida, _motivo,
    (_calc->>'anos_servicio')::numeric, _emp.salario_base,
    (_calc->>'preaviso_dias')::int, (_calc->>'preaviso_monto')::numeric,
    (_calc->>'cesantia_dias')::int, (_calc->>'cesantia_monto')::numeric,
    (_calc->>'vacaciones_monto')::numeric, (_calc->>'regalia_monto')::numeric,
    COALESCE(_otros,0), (_calc->>'total')::numeric + COALESCE(_otros,0),
    _notas, _user)
  RETURNING id INTO _id;

  UPDATE empleados SET estado='terminado', fecha_salida=_fecha_salida, motivo_salida=_motivo
    WHERE id = _empleado_id;
  RETURN _id;
END $function$
;
