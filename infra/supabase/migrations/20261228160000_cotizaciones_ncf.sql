-- C2c: cotizaciones que se convierten bien (B-029) y tope y vencimiento de las secuencias NCF (B-054).
-- Generada a partir de las definiciones vigentes (ver 09-migration-log, C2c). Decisiones del usuario (2026-12-28):
--   se facturan cotizaciones enviadas o aprobadas, una sola vez; al convertir se eligen tipo NCF y condición
--   (crédito a 30 días, sin cuotas); se bloquea la emisión con la secuencia agotada o vencida y se avisa antes
--   (menos de 50 números o 30 días).
-- Además: las cotizaciones guardan el producto de cada línea (la factura convertida descuenta stock), validan que
-- cliente y productos sean de la empresa, y el descuento de stock rechaza productos de otra empresa.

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

  INSERT INTO public.cotizaciones(tenant_id, numero, cliente_id, fecha, validez_dias, notas,
    subtotal, tipo_descuento, descuento_valor, descuento, itbis, total, created_by, estado)
  VALUES (_tenant, _numero, _cliente_id, _fecha, _validez_dias, _notas,
    _subtotal, _tipo_descuento, _descuento_valor, _desc_abs, _itbis,
    _subtotal - _desc_abs + _itbis, _user, 'borrador')
  RETURNING id INTO _id;

  FOR _line IN SELECT * FROM jsonb_array_elements(_lineas) LOOP
    _ls := (_line->>'cantidad')::numeric * (_line->>'precio')::numeric;
    _li := _ls * ((_line->>'tasa_itbis')::numeric / 100.0);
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
  _line jsonb; _ls numeric; _li numeric;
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

  DELETE FROM public.cotizacion_lineas WHERE cotizacion_id = _cotizacion_id;

  UPDATE public.cotizaciones SET
    cliente_id = _cliente_id, fecha = _fecha, validez_dias = _validez_dias, notas = _notas,
    subtotal = _subtotal, tipo_descuento = _tipo_descuento, descuento_valor = _descuento_valor,
    descuento = _desc_abs, itbis = _itbis, total = _subtotal - _desc_abs + _itbis
  WHERE id = _cotizacion_id;

  FOR _line IN SELECT * FROM jsonb_array_elements(_lineas) LOOP
    _ls := (_line->>'cantidad')::numeric * (_line->>'precio')::numeric;
    _li := _ls * ((_line->>'tasa_itbis')::numeric / 100.0);
    INSERT INTO public.cotizacion_lineas(tenant_id, cotizacion_id, producto_id, descripcion, cantidad, precio, tasa_itbis, subtotal, itbis, total)
    VALUES (_tenant, _cotizacion_id, NULLIF(_line->>'producto_id','')::uuid, _line->>'descripcion', (_line->>'cantidad')::numeric, (_line->>'precio')::numeric,
            (_line->>'tasa_itbis')::numeric, _ls, _li, _ls + _li);
  END LOOP;

  RETURN _cotizacion_id;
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
  -- C2c (B-029): bloquea la fila (doble clic o dos pestañas) y solo se factura una vez, desde enviada o aprobada
  SELECT * INTO _cot FROM public.cotizaciones WHERE id = _cotizacion_id AND tenant_id = _tenant FOR UPDATE;
  IF _cot IS NULL THEN RAISE EXCEPTION 'Cotización no encontrada'; END IF;
  IF _cot.estado = 'convertida' OR _cot.factura_id IS NOT NULL THEN RAISE EXCEPTION 'La cotización ya fue facturada'; END IF;
  IF _cot.estado NOT IN ('enviada', 'aprobada') THEN RAISE EXCEPTION 'Solo se facturan cotizaciones enviadas o aprobadas'; END IF;

  SELECT jsonb_agg(jsonb_build_object('producto_id', producto_id, 'descripcion', descripcion, 'cantidad', cantidad, 'precio', precio, 'tasa_itbis', tasa_itbis))
    INTO _lineas FROM public.cotizacion_lineas WHERE cotizacion_id = _cotizacion_id;
  IF _lineas IS NULL THEN RAISE EXCEPTION 'La cotización no tiene líneas'; END IF;

  _factura_id := public.crear_factura(_cot.cliente_id, _tipo_ncf, _condicion, CURRENT_DATE,
    _cot.tipo_descuento, _cot.descuento_valor, _lineas, _cuotas);

  -- C2c: a crédito sin cuotas vence a 30 días (crear_factura no guarda el vencimiento)
  IF _condicion = 'credito' THEN
    UPDATE public.facturas SET fecha_vencimiento = COALESCE(
      (SELECT max(fecha_vencimiento) FROM public.factura_cuotas WHERE factura_id = _factura_id), CURRENT_DATE + 30)
    WHERE id = _factura_id;
  END IF;

  UPDATE public.cotizaciones SET estado = 'convertida', factura_id = _factura_id WHERE id = _cotizacion_id;
  RETURN _factura_id;
END $function$
;

CREATE OR REPLACE FUNCTION public.fn_descontar_stock_factura()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE _p RECORD; _nuevo numeric;
BEGIN
  IF NEW.producto_id IS NULL THEN RETURN NEW; END IF;
  SELECT * INTO _p FROM productos WHERE id = NEW.producto_id;
  -- C2c: un producto de otra empresa no se descuenta ni se enlaza
  IF _p IS NULL OR _p.tenant_id <> NEW.tenant_id THEN RAISE EXCEPTION 'Producto no encontrado'; END IF;
  IF _p.controla_inventario = false THEN RETURN NEW; END IF;
  _nuevo := _p.stock - NEW.cantidad;
  INSERT INTO movimientos_inventario(tenant_id, producto_id, tipo, cantidad, stock_anterior, stock_nuevo, motivo, factura_id, fecha, created_by)
  VALUES (NEW.tenant_id, NEW.producto_id, 'venta', NEW.cantidad, _p.stock, _nuevo, 'Venta factura', NEW.factura_id, CURRENT_DATE, auth.uid());
  UPDATE productos SET stock = _nuevo WHERE id = NEW.producto_id;
  RETURN NEW;
END $function$
;

CREATE OR REPLACE FUNCTION public.siguiente_ncf_libre(_tenant uuid, _tipo tipo_ncf)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE _next bigint; _prefijo text; _ncf text; _i int := 0; _hasta bigint; _vence date;
BEGIN
  -- C2c (B-054): no se emite con la secuencia vencida ni por encima del tope autorizado
  SELECT fecha_vencimiento INTO _vence FROM public.ncf_secuencias WHERE tenant_id = _tenant AND tipo = _tipo AND activo = true;
  IF _vence IS NOT NULL AND _vence < CURRENT_DATE THEN
    RAISE EXCEPTION 'La secuencia NCF % venció el %. Actualízala en Configuración', _tipo, to_char(_vence, 'DD/MM/YYYY');
  END IF;
  LOOP
    _i := _i + 1;
    IF _i > 10000 THEN RAISE EXCEPTION 'No se pudo asignar un NCF libre'; END IF;
    UPDATE public.ncf_secuencias SET secuencia_actual = secuencia_actual + 1
      WHERE tenant_id = _tenant AND tipo = _tipo AND activo = true
      RETURNING secuencia_actual, prefijo, secuencia_hasta INTO _next, _prefijo, _hasta;
    IF _next IS NULL THEN RAISE EXCEPTION 'Secuencia NCF no configurada para %', _tipo; END IF;
    IF _next > _hasta THEN
      RAISE EXCEPTION 'La secuencia NCF % está agotada (tope %). Solicita un nuevo rango a la DGII y actualízalo en Configuración', _tipo, _hasta;
    END IF;
    _ncf := _prefijo || lpad(_next::text, 8, '0');
    IF NOT EXISTS (SELECT 1 FROM public.facturas f WHERE f.tenant_id = _tenant AND f.ncf = _ncf) THEN
      RETURN _ncf;
    END IF;
  END LOOP;
END;
$function$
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
  _line jsonb; _ls numeric; _li numeric;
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
  _total := _subtotal - _desc_abs + _itbis;

  INSERT INTO public.facturas (tenant_id, cliente_id, tipo_ncf, ncf, fecha, condicion_pago,
    subtotal, descuento, tipo_descuento, descuento_valor, itbis, total, estado)
  VALUES (_tenant, _cliente_id, _tipo_ncf, _ncf, _fecha, _condicion,
    _subtotal, _desc_abs, _tipo_descuento, _descuento_valor, _itbis, _total,
    CASE WHEN _condicion='contado' THEN 'pagada'::estado_factura ELSE 'pendiente'::estado_factura END)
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
  RETURN _factura_id;
END $function$

;

CREATE OR REPLACE FUNCTION public.estado_ncf()
 RETURNS TABLE(tipo tipo_ncf, restantes bigint, fecha_vencimiento date, aviso text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE _tenant uuid;
BEGIN
  -- C2c (B-054): aviso de secuencias por agotarse o vencer, para quien factura (la tabla solo la lee el administrador)
  IF NOT (public.has_role(auth.uid(), 'administrador') OR public.has_role(auth.uid(), 'contador') OR public.has_role(auth.uid(), 'agente_facturacion')) THEN RAISE EXCEPTION 'Sin permiso'; END IF;
  _tenant := public.current_tenant_id();
  IF _tenant IS NULL THEN RAISE EXCEPTION 'Sin tenant'; END IF;
  RETURN QUERY
  SELECT s.tipo, greatest(s.secuencia_hasta - s.secuencia_actual, 0), s.fecha_vencimiento,
    CASE
      WHEN s.fecha_vencimiento IS NOT NULL AND s.fecha_vencimiento < CURRENT_DATE THEN 'vencida'
      WHEN s.secuencia_actual >= s.secuencia_hasta THEN 'agotada'
      WHEN s.secuencia_hasta - s.secuencia_actual < 50 THEN 'por_agotarse'
      WHEN s.fecha_vencimiento IS NOT NULL AND s.fecha_vencimiento <= CURRENT_DATE + 30 THEN 'por_vencer'
    END
  FROM public.ncf_secuencias s WHERE s.tenant_id = _tenant AND s.activo = true ORDER BY s.tipo;
END $function$
;
REVOKE ALL ON FUNCTION public.estado_ncf() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.estado_ncf() TO authenticated;
