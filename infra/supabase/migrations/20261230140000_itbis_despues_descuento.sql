-- D1 (U-023, decisión del usuario 2026-12-30): ITBIS después del descuento.
-- Afecta a las facturas y cotizaciones que se creen o editen desde ahora (las emitidas no se tocan) y a las
-- recurrentes (emiten con crear_factura_api). El ITBIS de cada línea se guarda ya con su parte del descuento,
-- de modo que la suma de las líneas coincide con el ITBIS del documento.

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
  _line jsonb; _ls numeric; _li numeric; _factor numeric := 1;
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
  -- D1 (U-023): el ITBIS se calcula sobre el importe después del descuento, repartido entre las líneas en
  -- proporción a su importe. Sin descuento el factor es 1 y el resultado es el mismo que antes.
  _factor := CASE WHEN _subtotal > 0 THEN (_subtotal - _desc_abs) / _subtotal ELSE 1 END;
  _itbis := _itbis * _factor;
  _total := _subtotal - _desc_abs + _itbis;

  INSERT INTO public.facturas (tenant_id, cliente_id, tipo_ncf, ncf, fecha, condicion_pago,
    subtotal, descuento, tipo_descuento, descuento_valor, itbis, total, estado, created_by)
  VALUES (_tenant, _cliente_id, _tipo_ncf, _ncf, _fecha, _condicion,
    _subtotal, _desc_abs, _tipo_descuento, _descuento_valor, _itbis, _total,
    CASE WHEN _condicion='contado' THEN 'pagada'::estado_factura ELSE 'pendiente'::estado_factura END, _user)
  RETURNING id INTO _factura_id;

  FOR _line IN SELECT * FROM jsonb_array_elements(_lineas) LOOP
    _ls := (_line->>'cantidad')::numeric * (_line->>'precio')::numeric;
    _li := _ls * ((_line->>'tasa_itbis')::numeric / 100.0) * _factor;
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
  _line jsonb; _ls numeric; _li numeric; _factor numeric := 1;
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

  _had_payments := (_f.monto_pagado > 0) OR EXISTS(SELECT 1 FROM public.cobros WHERE factura_id = _factura_id AND estado <> 'anulado');
  -- C2a (B-024, decisiones del usuario): no se editan facturas con cobros ni se cambian de período fiscal
  IF _had_payments THEN
    RAISE EXCEPTION 'La factura tiene cobros registrados: anúlalos antes de editarla';
  END IF;
  IF date_trunc('month', _fecha) <> date_trunc('month', _f.fecha) THEN
    RAISE EXCEPTION 'La fecha debe quedar en el mismo mes de la factura (período fiscal)';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.clientes WHERE id = _cliente_id AND tenant_id = _tenant) THEN
    RAISE EXCEPTION 'Cliente no encontrado';
  END IF;

  FOR _line IN SELECT * FROM jsonb_array_elements(_lineas) LOOP
    _ls := (_line->>'cantidad')::numeric * (_line->>'precio')::numeric;
    _li := _ls * ((_line->>'tasa_itbis')::numeric / 100.0);
    _subtotal := _subtotal + _ls; _itbis := _itbis + _li;
  END LOOP;
  _desc_abs := public.calcular_descuento_abs(_subtotal, _tipo_descuento, _descuento_valor);
  -- D1 (U-023): el ITBIS se calcula sobre el importe después del descuento, repartido entre las líneas en
  -- proporción a su importe. Sin descuento el factor es 1 y el resultado es el mismo que antes.
  _factor := CASE WHEN _subtotal > 0 THEN (_subtotal - _desc_abs) / _subtotal ELSE 1 END;
  _itbis := _itbis * _factor;
  _total := _subtotal - _desc_abs + _itbis;
  IF _total <= 0 THEN RAISE EXCEPTION 'El total de la factura debe ser mayor que cero'; END IF;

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
    UPDATE public.facturas SET asiento_id = NULL WHERE id = _factura_id;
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
    _li := _ls * ((_line->>'tasa_itbis')::numeric / 100.0) * _factor;
    INSERT INTO public.factura_lineas(tenant_id, factura_id, producto_id, descripcion, cantidad, precio, tasa_itbis, subtotal, itbis, total)
    VALUES (_tenant, _factura_id, NULLIF(_line->>'producto_id','')::uuid, _line->>'descripcion',
            (_line->>'cantidad')::numeric, (_line->>'precio')::numeric, (_line->>'tasa_itbis')::numeric, _ls, _li, _ls + _li);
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
  SELECT id INTO _cuenta_ingresos FROM public.cuentas_contables WHERE tenant_id=_tenant AND codigo='4.1.01';  -- C2a (B-024): la cuenta de ingresos del plan (4.1.01.01 no existe)
  SELECT id INTO _cuenta_itbis FROM public.cuentas_contables WHERE tenant_id=_tenant AND codigo='2.1.02.01';
  IF _cuenta_caja IS NULL OR _cuenta_cxc IS NULL OR _cuenta_ingresos IS NULL OR _cuenta_itbis IS NULL THEN
    RAISE EXCEPTION 'Faltan cuentas contables del plan (1.1.01.01, 1.1.02.01, 4.1.01, 2.1.02.01)';
  END IF;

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

CREATE OR REPLACE FUNCTION public.crear_factura_api(_tenant uuid, _cliente_id uuid, _tipo_ncf tipo_ncf, _condicion condicion_pago, _fecha date, _tipo_descuento tipo_descuento, _descuento_valor numeric, _lineas jsonb, _cuotas jsonb DEFAULT NULL::jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  _next bigint; _prefijo text; _ncf text; _factura_id uuid; _asiento_id uuid;
  _subtotal numeric(14,2) := 0; _itbis numeric(14,2) := 0; _total numeric(14,2) := 0;
  _desc_abs numeric(14,2);
  _line jsonb; _ls numeric; _li numeric; _factor numeric := 1;
  _cuenta_caja uuid; _cuenta_cxc uuid; _cuenta_ingresos uuid; _cuenta_itbis uuid;
  _cuota jsonb; _num integer := 0;
BEGIN
  PERFORM 1 FROM public.clientes WHERE id = _cliente_id AND tenant_id = _tenant;
  IF NOT FOUND THEN RAISE EXCEPTION 'Cliente no pertenece al tenant'; END IF;

  -- C2c (B-054): mismo asignador que la app (tope, vencimiento y NCF ya usados)
  _ncf := public.siguiente_ncf_libre(_tenant, _tipo_ncf);

  FOR _line IN SELECT * FROM jsonb_array_elements(_lineas) LOOP
    _ls := (_line->>'cantidad')::numeric * (_line->>'precio')::numeric;
    _li := _ls * ((_line->>'tasa_itbis')::numeric / 100.0);
    _subtotal := _subtotal + _ls; _itbis := _itbis + _li;
  END LOOP;
  _desc_abs := public.calcular_descuento_abs(_subtotal, _tipo_descuento, _descuento_valor);
  -- D1 (U-023): el ITBIS se calcula sobre el importe después del descuento, repartido entre las líneas en
  -- proporción a su importe. Sin descuento el factor es 1 y el resultado es el mismo que antes.
  _factor := CASE WHEN _subtotal > 0 THEN (_subtotal - _desc_abs) / _subtotal ELSE 1 END;
  _itbis := _itbis * _factor;
  _total := _subtotal - _desc_abs + _itbis;

  INSERT INTO public.facturas (tenant_id, cliente_id, tipo_ncf, ncf, fecha, condicion_pago,
    subtotal, descuento, tipo_descuento, descuento_valor, itbis, total, estado)
  VALUES (_tenant, _cliente_id, _tipo_ncf, _ncf, _fecha, _condicion,
    _subtotal, _desc_abs, _tipo_descuento, _descuento_valor, _itbis, _total,
    CASE WHEN _condicion='contado' THEN 'pagada'::estado_factura ELSE 'pendiente'::estado_factura END)
  RETURNING id INTO _factura_id;

  FOR _line IN SELECT * FROM jsonb_array_elements(_lineas) LOOP
    _ls := (_line->>'cantidad')::numeric * (_line->>'precio')::numeric;
    _li := _ls * ((_line->>'tasa_itbis')::numeric / 100.0) * _factor;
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
  _line jsonb; _ls numeric; _li numeric; _factor numeric := 1; _next bigint;
BEGIN
  -- C1b (B-014): mismo permiso que el menú
  IF NOT (public.has_role(auth.uid(), 'administrador') OR public.has_role(auth.uid(), 'contador') OR public.has_role(auth.uid(), 'agente_facturacion')) THEN RAISE EXCEPTION 'Sin permiso'; END IF;
  _user := auth.uid();
  _tenant := public.current_tenant_id();  -- C1b (B-052): exige 2FA si está activa
  IF _tenant IS NULL THEN RAISE EXCEPTION 'Sin tenant'; END IF;

  -- C2c: el cliente y los productos deben ser de la empresa
  PERFORM 1 FROM public.clientes WHERE id = _cliente_id AND tenant_id = _tenant;
  IF NOT FOUND THEN RAISE EXCEPTION 'Cliente no encontrado'; END IF;
  IF EXISTS (SELECT 1 FROM jsonb_array_elements(_lineas) l
              WHERE NULLIF(l->>'producto_id','') IS NOT NULL
                AND NOT EXISTS (SELECT 1 FROM public.productos p WHERE p.id = (l->>'producto_id')::uuid AND p.tenant_id = _tenant)) THEN
    RAISE EXCEPTION 'Producto no encontrado';
  END IF;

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
  -- D1 (U-023): el ITBIS se calcula sobre el importe después del descuento, repartido entre las líneas en
  -- proporción a su importe. Sin descuento el factor es 1 y el resultado es el mismo que antes.
  _factor := CASE WHEN _subtotal > 0 THEN (_subtotal - _desc_abs) / _subtotal ELSE 1 END;
  _itbis := _itbis * _factor;

  INSERT INTO public.cotizaciones(tenant_id, numero, cliente_id, fecha, validez_dias, notas,
    subtotal, tipo_descuento, descuento_valor, descuento, itbis, total, created_by, estado)
  VALUES (_tenant, _numero, _cliente_id, _fecha, _validez_dias, _notas,
    _subtotal, _tipo_descuento, _descuento_valor, _desc_abs, _itbis,
    _subtotal - _desc_abs + _itbis, _user, 'borrador')
  RETURNING id INTO _id;

  FOR _line IN SELECT * FROM jsonb_array_elements(_lineas) LOOP
    _ls := (_line->>'cantidad')::numeric * (_line->>'precio')::numeric;
    _li := _ls * ((_line->>'tasa_itbis')::numeric / 100.0) * _factor;
    INSERT INTO public.cotizacion_lineas(tenant_id, cotizacion_id, producto_id, descripcion, cantidad, precio, tasa_itbis, subtotal, itbis, total)
    VALUES (_tenant, _id, NULLIF(_line->>'producto_id','')::uuid, _line->>'descripcion', (_line->>'cantidad')::numeric, (_line->>'precio')::numeric,
            (_line->>'tasa_itbis')::numeric, _ls, _li, _ls + _li);
  END LOOP;

  RETURN _id;
END $function$
;

CREATE OR REPLACE FUNCTION public.actualizar_cotizacion(_cotizacion_id uuid, _cliente_id uuid, _fecha date, _validez_dias integer, _tipo_descuento tipo_descuento, _descuento_valor numeric, _notas text, _lineas jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  _tenant uuid; _user uuid; _cot RECORD;
  _subtotal numeric(14,2) := 0; _itbis numeric(14,2) := 0; _desc_abs numeric(14,2);
  _line jsonb; _ls numeric; _li numeric; _factor numeric := 1;
BEGIN
  -- C1b (B-014): mismo permiso que el menú
  IF NOT (public.has_role(auth.uid(), 'administrador') OR public.has_role(auth.uid(), 'contador') OR public.has_role(auth.uid(), 'agente_facturacion')) THEN RAISE EXCEPTION 'Sin permiso'; END IF;
  _user := auth.uid();
  _tenant := public.current_tenant_id();  -- C1b (B-052): exige 2FA si está activa
  IF _tenant IS NULL THEN RAISE EXCEPTION 'Sin tenant'; END IF;

  -- C2c: el cliente y los productos deben ser de la empresa
  PERFORM 1 FROM public.clientes WHERE id = _cliente_id AND tenant_id = _tenant;
  IF NOT FOUND THEN RAISE EXCEPTION 'Cliente no encontrado'; END IF;
  IF EXISTS (SELECT 1 FROM jsonb_array_elements(_lineas) l
              WHERE NULLIF(l->>'producto_id','') IS NOT NULL
                AND NOT EXISTS (SELECT 1 FROM public.productos p WHERE p.id = (l->>'producto_id')::uuid AND p.tenant_id = _tenant)) THEN
    RAISE EXCEPTION 'Producto no encontrado';
  END IF;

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
  -- D1 (U-023): el ITBIS se calcula sobre el importe después del descuento, repartido entre las líneas en
  -- proporción a su importe. Sin descuento el factor es 1 y el resultado es el mismo que antes.
  _factor := CASE WHEN _subtotal > 0 THEN (_subtotal - _desc_abs) / _subtotal ELSE 1 END;
  _itbis := _itbis * _factor;

  DELETE FROM public.cotizacion_lineas WHERE cotizacion_id = _cotizacion_id;

  UPDATE public.cotizaciones SET
    cliente_id = _cliente_id, fecha = _fecha, validez_dias = _validez_dias, notas = _notas,
    subtotal = _subtotal, tipo_descuento = _tipo_descuento, descuento_valor = _descuento_valor,
    descuento = _desc_abs, itbis = _itbis, total = _subtotal - _desc_abs + _itbis
  WHERE id = _cotizacion_id;

  FOR _line IN SELECT * FROM jsonb_array_elements(_lineas) LOOP
    _ls := (_line->>'cantidad')::numeric * (_line->>'precio')::numeric;
    _li := _ls * ((_line->>'tasa_itbis')::numeric / 100.0) * _factor;
    INSERT INTO public.cotizacion_lineas(tenant_id, cotizacion_id, producto_id, descripcion, cantidad, precio, tasa_itbis, subtotal, itbis, total)
    VALUES (_tenant, _cotizacion_id, NULLIF(_line->>'producto_id','')::uuid, _line->>'descripcion', (_line->>'cantidad')::numeric, (_line->>'precio')::numeric,
            (_line->>'tasa_itbis')::numeric, _ls, _li, _ls + _li);
  END LOOP;

  RETURN _cotizacion_id;
END $function$
;

CREATE OR REPLACE FUNCTION public.generar_facturas_recurrentes()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  _rec RECORD; _lineas jsonb; _cuotas jsonb; _factura_id uuid; _count integer := 0;
  _interval interval; _proxima date; _i integer;
  _subtotal numeric; _itbis numeric; _total numeric; _desc_abs numeric; _cuota numeric; _venc date;
  _solo_tenant uuid := NULL;
BEGIN
  -- C1b (B-014, B-020): llamada por un usuario → rol y solo su empresa; sin usuario (cron) → todas
  IF auth.uid() IS NOT NULL THEN
    IF NOT (public.has_role(auth.uid(), 'administrador') OR public.has_role(auth.uid(), 'agente_facturacion')) THEN RAISE EXCEPTION 'Sin permiso'; END IF;
    _solo_tenant := public.current_tenant_id();
    IF _solo_tenant IS NULL THEN RAISE EXCEPTION 'Sin tenant'; END IF;
  END IF;

  FOR _rec IN
    SELECT * FROM public.facturas_recurrentes
    WHERE activo = true AND proxima_emision <= CURRENT_DATE
      AND (_solo_tenant IS NULL OR tenant_id = _solo_tenant)
      AND (fecha_fin IS NULL OR proxima_emision <= fecha_fin)
    ORDER BY tenant_id, proxima_emision
    FOR UPDATE SKIP LOCKED  -- el cron y el botón a la vez no emiten dos veces
  LOOP
    BEGIN
      SELECT jsonb_agg(jsonb_build_object('descripcion', descripcion, 'cantidad', cantidad, 'precio', precio, 'tasa_itbis', tasa_itbis)),
             sum(cantidad * precio), sum(cantidad * precio * tasa_itbis / 100.0)
        INTO _lineas, _subtotal, _itbis
        FROM public.factura_recurrente_lineas WHERE recurrente_id = _rec.id;
      IF _lineas IS NULL THEN RAISE EXCEPTION 'La plantilla no tiene líneas'; END IF;
      -- D1 (U-023): mismo cálculo que crear_factura_api (ITBIS después del descuento), para que las cuotas sumen el total
      _desc_abs := public.calcular_descuento_abs(_subtotal, _rec.tipo_descuento, _rec.descuento_valor);
      IF _subtotal > 0 THEN _itbis := _itbis * (_subtotal - _desc_abs) / _subtotal; END IF;
      _total := _subtotal - _desc_abs + _itbis;
      IF _total <= 0 THEN RAISE EXCEPTION 'El total de la plantilla debe ser mayor que cero'; END IF;

      -- crédito en cuotas: importes iguales, mensuales desde hoy; la última absorbe el redondeo
      _cuotas := NULL; _venc := NULL;
      IF _rec.condicion_pago = 'credito' THEN
        IF _rec.num_cuotas > 1 THEN
          _cuotas := '[]'::jsonb;
          _cuota := round(_total / _rec.num_cuotas, 2);
          FOR _i IN 1.._rec.num_cuotas LOOP
            _cuotas := _cuotas || jsonb_build_object(
              'fecha', (CURRENT_DATE + make_interval(months => _i))::date::text,
              'monto', CASE WHEN _i < _rec.num_cuotas THEN _cuota ELSE round(_total - _cuota * (_rec.num_cuotas - 1), 2) END);
          END LOOP;
          _venc := (CURRENT_DATE + make_interval(months => _rec.num_cuotas))::date;
        ELSE
          _venc := CURRENT_DATE + 30;
        END IF;
      END IF;

      -- misma emisión que la API: cliente de la empresa, NCF con tope y vencimiento (C2c), asiento contable
      _factura_id := public.crear_factura_api(_rec.tenant_id, _rec.cliente_id, _rec.tipo_ncf, _rec.condicion_pago, CURRENT_DATE,
        _rec.tipo_descuento, _rec.descuento_valor, _lineas, _cuotas);
      UPDATE public.facturas SET created_by = _rec.created_by, fecha_vencimiento = _venc WHERE id = _factura_id;

      _interval := CASE _rec.frecuencia
        WHEN 'diaria' THEN interval '1 day'
        WHEN 'semanal' THEN interval '7 days'
        WHEN 'quincenal' THEN interval '15 days'
        WHEN 'mensual' THEN interval '1 month'
        WHEN 'bimestral' THEN interval '2 months'
        WHEN 'trimestral' THEN interval '3 months'
        WHEN 'anual' THEN interval '1 year'
      END;
      -- una sola factura aunque esté atrasada: la próxima emisión salta al primer periodo futuro
      _proxima := _rec.proxima_emision;
      LOOP
        _proxima := (_proxima + _interval)::date;
        EXIT WHEN _proxima > CURRENT_DATE;
      END LOOP;

      UPDATE public.facturas_recurrentes
        SET proxima_emision = _proxima, ultima_emision = CURRENT_DATE, ultima_factura_id = _factura_id, ultimo_error = NULL
        WHERE id = _rec.id;
      INSERT INTO public.logs_auditoria (tenant_id, user_id, accion, tabla_afectada, registro_id, detalles)
      VALUES (_rec.tenant_id, auth.uid(), 'emitir_factura_recurrente', 'facturas', _factura_id,
        jsonb_build_object('recurrente_id', _rec.id, 'total', _total, 'automatica', auth.uid() IS NULL));
      _count := _count + 1;
    EXCEPTION WHEN OTHERS THEN
      -- se deshace solo esta plantilla; queda el motivo y se reintenta en la siguiente ejecución
      UPDATE public.facturas_recurrentes SET ultimo_error = left(SQLERRM, 300) WHERE id = _rec.id;
    END;
  END LOOP;
  RETURN _count;
END $function$
;

NOTIFY pgrst, 'reload schema';
