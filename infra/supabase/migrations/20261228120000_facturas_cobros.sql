-- C2a: facturas y cobros (B-024, B-032, B-021). Generado a partir de las definiciones vigentes (tras C1b).
--  * B-024 actualizar_factura: editar fallaba siempre (borraba el asiento antes de soltar facturas.asiento_id y buscaba la
--    cuenta 4.1.01.01, que no existe). Además: líneas con total, cliente de la empresa y total > 0. Decisiones del usuario:
--    no se editan facturas con cobros; la fecha no cambia de mes (período fiscal).
--  * B-032 registrar_cobro: una sola versión (la de 4 parámetros era ambigua y fallaba: PGRST203), monto > 0, sin superar
--    el saldo, no sobre facturas anuladas, cerradas o pagadas; efectivo a Caja y transferencia/depósito/cheque a Banco.
--  * B-021 editar_cobro: recrea el asiento con los códigos reales y valida el nuevo importe.
--  * registrar_cobro_api (API pública): mismas validaciones y cuenta según el método que registrar_cobro.
--  * Reparación (decisión del usuario): recrea el asiento de los cobros activos que lo perdieron al editarse.

DROP FUNCTION IF EXISTS public.registrar_cobro(uuid, numeric, text, date);
DROP FUNCTION IF EXISTS public.registrar_cobro(uuid, numeric, text, date, uuid);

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
    _li := _ls * ((_line->>'tasa_itbis')::numeric / 100.0);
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
  -- C2a (B-032): validaciones en el servidor
  IF _monto IS NULL OR _monto <= 0 THEN RAISE EXCEPTION 'El monto del cobro debe ser mayor que cero'; END IF;
  IF _fact.estado IN ('anulada', 'cerrada') THEN RAISE EXCEPTION 'No se puede cobrar una factura %', _fact.estado; END IF;
  IF _fact.estado = 'pagada' THEN RAISE EXCEPTION 'La factura ya está pagada'; END IF;
  IF _monto > (_fact.total - COALESCE(_fact.monto_pagado, 0)) + 0.005 THEN
    RAISE EXCEPTION 'El cobro excede el saldo pendiente (%)', round(_fact.total - COALESCE(_fact.monto_pagado, 0), 2);
  END IF;

  IF _banco_id IS NOT NULL THEN
    PERFORM 1 FROM public.bancos WHERE id = _banco_id AND tenant_id = _tenant;
    IF NOT FOUND THEN RAISE EXCEPTION 'Banco no válido'; END IF;
  END IF;

  -- C2a (B-032): efectivo (o pago inicial) a Caja; transferencia, depósito y cheque a Banco
  SELECT id INTO _cuenta_caja FROM public.cuentas_contables WHERE tenant_id=_tenant
    AND codigo = CASE WHEN lower(_metodo) IN ('transferencia', 'deposito', 'depósito', 'cheque') THEN '1.1.01.02' ELSE '1.1.01.01' END;
  SELECT id INTO _cuenta_cxc FROM public.cuentas_contables WHERE tenant_id=_tenant AND codigo='1.1.02.01';
  IF _cuenta_caja IS NULL OR _cuenta_cxc IS NULL THEN RAISE EXCEPTION 'Faltan cuentas contables del plan (1.1.01.01/1.1.01.02, 1.1.02.01)'; END IF;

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
  -- C2a (B-021): validaciones del nuevo importe (saldo sin contar este mismo cobro)
  IF _monto IS NULL OR _monto <= 0 THEN RAISE EXCEPTION 'El monto del cobro debe ser mayor que cero'; END IF;
  IF _monto > (_fact.total - COALESCE(_fact.monto_pagado, 0) + _cobro.monto) + 0.005 THEN
    RAISE EXCEPTION 'El cobro excede el saldo pendiente (%)', round(_fact.total - COALESCE(_fact.monto_pagado, 0) + _cobro.monto, 2);
  END IF;
  _antes := jsonb_build_object('monto',_cobro.monto,'fecha',_cobro.fecha,'metodo',_cobro.metodo,
    'banco_id',_cobro.banco_id,'nota',_cobro.nota,'asiento_id',_cobro.asiento_id);

  IF _cobro.asiento_id IS NOT NULL THEN
    UPDATE public.cobros SET asiento_id = NULL WHERE id = _cobro_id;
    DELETE FROM public.asiento_lineas WHERE asiento_id = _cobro.asiento_id;
    DELETE FROM public.asientos_contables WHERE id = _cobro.asiento_id;
  END IF;

  UPDATE public.facturas SET monto_pagado = COALESCE(monto_pagado,0) - _cobro.monto + _monto
  WHERE id = _cobro.factura_id;

  -- C2a (B-021): códigos reales del plan (antes '1101'/'1102', inexistentes: el asiento no se recreaba)
  SELECT id INTO _cuenta_caja FROM public.cuentas_contables WHERE tenant_id=_tenant
    AND codigo = CASE WHEN lower(_metodo) IN ('transferencia', 'deposito', 'depósito', 'cheque') THEN '1.1.01.02' ELSE '1.1.01.01' END;
  SELECT id INTO _cuenta_cxc  FROM public.cuentas_contables WHERE tenant_id=_tenant AND codigo='1.1.02.01';
  IF _cuenta_caja IS NULL OR _cuenta_cxc IS NULL THEN RAISE EXCEPTION 'Faltan cuentas contables del plan (1.1.01.01/1.1.01.02, 1.1.02.01)'; END IF;
  IF true THEN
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

CREATE OR REPLACE FUNCTION public.registrar_cobro_api(_tenant uuid, _factura_id uuid, _monto numeric, _metodo text, _fecha date, _banco_id uuid DEFAULT NULL::uuid, _nota text DEFAULT NULL::text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE
  _cobro_id UUID; _asiento_id UUID;
  _cuenta_caja UUID; _cuenta_cxc UUID;
  _fact RECORD;
BEGIN
  SELECT * INTO _fact FROM public.facturas WHERE id = _factura_id AND tenant_id = _tenant;
  IF _fact IS NULL THEN RAISE EXCEPTION 'Factura no encontrada'; END IF;
  -- C2a (B-032): mismas validaciones que registrar_cobro
  IF _monto IS NULL OR _monto <= 0 THEN RAISE EXCEPTION 'El monto del cobro debe ser mayor que cero'; END IF;
  IF _fact.estado IN ('anulada', 'cerrada') THEN RAISE EXCEPTION 'No se puede cobrar una factura %', _fact.estado; END IF;
  IF _fact.estado = 'pagada' THEN RAISE EXCEPTION 'La factura ya está pagada'; END IF;
  IF _monto > (_fact.total - COALESCE(_fact.monto_pagado, 0)) + 0.005 THEN
    RAISE EXCEPTION 'El cobro excede el saldo pendiente (%)', round(_fact.total - COALESCE(_fact.monto_pagado, 0), 2);
  END IF;
  IF _banco_id IS NOT NULL THEN
    PERFORM 1 FROM public.bancos WHERE id = _banco_id AND tenant_id = _tenant;
    IF NOT FOUND THEN RAISE EXCEPTION 'Banco no válido'; END IF;
  END IF;
  -- C2a (B-032): efectivo a Caja; transferencia, depósito y cheque a Banco
  SELECT id INTO _cuenta_caja FROM public.cuentas_contables WHERE tenant_id=_tenant
    AND codigo = CASE WHEN lower(_metodo) IN ('transferencia', 'deposito', 'depósito', 'cheque') THEN '1.1.01.02' ELSE '1.1.01.01' END;
  SELECT id INTO _cuenta_cxc FROM public.cuentas_contables WHERE tenant_id=_tenant AND codigo='1.1.02.01';
  IF _cuenta_caja IS NULL OR _cuenta_cxc IS NULL THEN RAISE EXCEPTION 'Faltan cuentas contables del plan (1.1.01.01/1.1.01.02, 1.1.02.01)'; END IF;

  INSERT INTO public.asientos_contables (tenant_id, fecha, concepto, origen, origen_id, total_debito, total_credito)
  VALUES (_tenant, _fecha, 'Cobro Factura ' || _fact.ncf, 'cobro', _factura_id, _monto, _monto)
  RETURNING id INTO _asiento_id;
  INSERT INTO public.asiento_lineas (tenant_id, asiento_id, cuenta_id, debito, credito, descripcion)
  VALUES (_tenant, _asiento_id, _cuenta_caja, _monto, 0, 'Cobro ' || _fact.ncf);
  INSERT INTO public.asiento_lineas (tenant_id, asiento_id, cuenta_id, debito, credito, descripcion)
  VALUES (_tenant, _asiento_id, _cuenta_cxc, 0, _monto, 'Cancelacion CxC ' || _fact.ncf);

  INSERT INTO public.cobros (tenant_id, factura_id, fecha, monto, metodo, banco_id, asiento_id, nota)
  VALUES (_tenant, _factura_id, _fecha, _monto, _metodo, _banco_id, _asiento_id, _nota)
  RETURNING id INTO _cobro_id;

  UPDATE public.facturas
    SET monto_pagado = monto_pagado + _monto,
        estado = CASE WHEN monto_pagado + _monto >= total THEN 'pagada'::estado_factura ELSE estado END
    WHERE id = _factura_id;
  RETURN _cobro_id;
END $$;

-- ============================================================================================================
-- Reparación de datos (B-021, decisión del usuario): cobros activos que perdieron su asiento al editarse.
-- Se recrea el asiento con la fecha del cobro: débito a Caja (efectivo) o Banco (transferencia, depósito, cheque) y
-- crédito a Clientes. Idempotente: solo actúa sobre cobros activos sin asiento. Deja constancia en la auditoría.
-- ============================================================================================================
CREATE OR REPLACE FUNCTION public.reparar_asientos_cobros() RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  c record; _caja uuid; _cxc uuid; _asiento uuid; _n integer := 0;
BEGIN
  FOR c IN
    SELECT co.id, co.tenant_id, co.fecha, co.monto, co.metodo, f.ncf
      FROM public.cobros co JOIN public.facturas f ON f.id = co.factura_id
     WHERE co.estado <> 'anulado' AND co.asiento_id IS NULL AND co.monto > 0
  LOOP
    SELECT id INTO _caja FROM public.cuentas_contables WHERE tenant_id = c.tenant_id
      AND codigo = CASE WHEN lower(c.metodo) IN ('transferencia', 'deposito', 'depósito', 'cheque') THEN '1.1.01.02' ELSE '1.1.01.01' END;
    SELECT id INTO _cxc FROM public.cuentas_contables WHERE tenant_id = c.tenant_id AND codigo = '1.1.02.01';
    IF _caja IS NULL OR _cxc IS NULL THEN CONTINUE; END IF;
    INSERT INTO public.asientos_contables (tenant_id, fecha, concepto, origen, origen_id, total_debito, total_credito)
    VALUES (c.tenant_id, c.fecha, 'Cobro factura ' || c.ncf || ' (asiento recreado, C2a)', 'cobro', c.id, c.monto, c.monto)
    RETURNING id INTO _asiento;
    INSERT INTO public.asiento_lineas (tenant_id, asiento_id, cuenta_id, debito, credito, descripcion)
    VALUES (c.tenant_id, _asiento, _caja, c.monto, 0, 'Cobro ' || c.ncf),
           (c.tenant_id, _asiento, _cxc, 0, c.monto, 'Cancelacion CxC ' || c.ncf);
    UPDATE public.cobros SET asiento_id = _asiento WHERE id = c.id;
    INSERT INTO public.logs_auditoria (tenant_id, user_id, accion, tabla_afectada, registro_id, detalles)
    VALUES (c.tenant_id, NULL, 'reparar_asiento_cobro', 'cobros', c.id, jsonb_build_object('asiento_id', _asiento, 'motivo', 'B-021 (C2a)'));
    _n := _n + 1;
  END LOOP;
  RETURN _n;
END $$;
REVOKE ALL ON FUNCTION public.reparar_asientos_cobros() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.reparar_asientos_cobros() TO service_role;

SELECT public.reparar_asientos_cobros() AS asientos_de_cobro_recreados;
