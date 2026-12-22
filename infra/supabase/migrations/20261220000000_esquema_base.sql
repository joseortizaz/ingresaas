-- Migración base de IngreSaaS (ADR-008, slice S2).
-- Origen: volcado del esquema vivo de producción (Lovable Cloud, 2026-12-20; solo estructura, sin datos).
-- Ajustes respecto al volcado:
--   * sin objetos de la plataforma (CREATE SCHEMA public, privilegios por defecto de supabase_admin);
--   * sin public.rls_auto_enable() (ya no existe en producción; fallo de B-018 del 2026-12-21);
--   * la cola de correo ya no llama a la URL fija del proyecto de Lovable: la lee del secreto
--     'email_queue_process_url' del vault (si no existe, no se envía nada). S4 la sustituye por Resend;
--   * se añaden lo que el volcado de public no incluye: extensiones, colas pgmq, disparador de alta en
--     auth.users, buckets y políticas de storage (desde las migraciones históricas, pendiente de U-028) y
--     el trabajo pg_cron marcar-cuotas-vencidas (desde las migraciones históricas, pendiente de U-005).
-- Las correcciones B-015, B-018/B-019, B-041 y B-061 van en las migraciones siguientes.

CREATE EXTENSION IF NOT EXISTS pg_cron;
CREATE EXTENSION IF NOT EXISTS pgmq;
CREATE EXTENSION IF NOT EXISTS pg_net WITH SCHEMA extensions;
CREATE EXTENSION IF NOT EXISTS supabase_vault;

--
-- PostgreSQL database dump
--


-- Dumped from database version 17.12
-- Dumped by pg_dump version 19.0

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: public; Type: SCHEMA; Schema: -; Owner: -
--



--
-- Name: SCHEMA public; Type: COMMENT; Schema: -; Owner: -
--



--
-- Name: app_role; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.app_role AS ENUM (
    'administrador',
    'contador',
    'agente_facturacion',
    'super_admin'
);


--
-- Name: categoria_gasto_606; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.categoria_gasto_606 AS ENUM (
    '01_personal',
    '02_trabajos_suministros',
    '03_arrendamientos',
    '04_activos_fijos',
    '05_operacionales',
    '06_financieros',
    '07_seguros',
    '08_combustibles',
    '09_otros'
);


--
-- Name: condicion_pago; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.condicion_pago AS ENUM (
    'contado',
    'credito'
);


--
-- Name: estado_cobro; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.estado_cobro AS ENUM (
    'activo',
    'anulado'
);


--
-- Name: estado_conduce; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.estado_conduce AS ENUM (
    'borrador',
    'despachado',
    'entregado',
    'anulado'
);


--
-- Name: estado_cotizacion; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.estado_cotizacion AS ENUM (
    'borrador',
    'enviada',
    'aprobada',
    'rechazada',
    'convertida',
    'vencida'
);


--
-- Name: estado_cuota; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.estado_cuota AS ENUM (
    'pendiente',
    'pagada',
    'vencida',
    'parcial'
);


--
-- Name: estado_empleado; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.estado_empleado AS ENUM (
    'activo',
    'suspendido',
    'terminado'
);


--
-- Name: estado_factura; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.estado_factura AS ENUM (
    'pendiente',
    'pagada',
    'anulada',
    'cerrada'
);


--
-- Name: estado_gasto; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.estado_gasto AS ENUM (
    'pendiente',
    'pagado',
    'anulado'
);


--
-- Name: estado_modulo_nomina; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.estado_modulo_nomina AS ENUM (
    'no_solicitado',
    'pendiente',
    'activa',
    'suspendida'
);


--
-- Name: estado_nomina; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.estado_nomina AS ENUM (
    'borrador',
    'cerrada',
    'pagada'
);


--
-- Name: estado_prestamo; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.estado_prestamo AS ENUM (
    'activo',
    'cancelado',
    'pagado'
);


--
-- Name: estado_suscripcion; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.estado_suscripcion AS ENUM (
    'pendiente',
    'activa',
    'vencida',
    'suspendida',
    'cancelada'
);


--
-- Name: forma_pago_empleado; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.forma_pago_empleado AS ENUM (
    'mensual',
    'quincenal',
    'semanal'
);


--
-- Name: frecuencia_recurrencia; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.frecuencia_recurrencia AS ENUM (
    'diaria',
    'semanal',
    'quincenal',
    'mensual',
    'bimestral',
    'trimestral',
    'anual'
);


--
-- Name: motivo_terminacion; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.motivo_terminacion AS ENUM (
    'desahucio',
    'despido_justificado',
    'dimision',
    'mutuo_acuerdo',
    'otro'
);


--
-- Name: plan_codigo; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.plan_codigo AS ENUM (
    'emprendedor',
    'mipyme',
    'corporativo'
);


--
-- Name: regimen_fiscal; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.regimen_fiscal AS ENUM (
    'ordinario',
    'rst'
);


--
-- Name: tipo_ausencia; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.tipo_ausencia AS ENUM (
    'vacaciones',
    'licencia_medica',
    'permiso',
    'maternidad',
    'sin_goce',
    'otro'
);


--
-- Name: tipo_concepto_nomina; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.tipo_concepto_nomina AS ENUM (
    'ingreso',
    'deduccion'
);


--
-- Name: tipo_contrato; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.tipo_contrato AS ENUM (
    'indefinido',
    'fijo',
    'obra'
);


--
-- Name: tipo_cuenta; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.tipo_cuenta AS ENUM (
    'activo',
    'pasivo',
    'capital',
    'ingreso',
    'costo',
    'gasto'
);


--
-- Name: tipo_descuento; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.tipo_descuento AS ENUM (
    'porcentaje',
    'monto'
);


--
-- Name: tipo_documento; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.tipo_documento AS ENUM (
    'rnc_empresa',
    'rnc_persona',
    'cedula'
);


--
-- Name: tipo_movimiento_inventario; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.tipo_movimiento_inventario AS ENUM (
    'entrada',
    'salida',
    'ajuste',
    'venta',
    'anulacion_venta'
);


--
-- Name: tipo_ncf; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.tipo_ncf AS ENUM (
    'B01',
    'B02',
    'B04',
    'B15'
);


--
-- Name: tipo_ncf_compra; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.tipo_ncf_compra AS ENUM (
    'B01',
    'B11',
    'B14',
    'B15',
    'E31',
    'E32',
    'E34',
    'E41',
    'E43',
    'E44',
    'E45',
    'E47'
);


--
-- Name: tipo_nomina; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.tipo_nomina AS ENUM (
    'regular',
    'regalia_pascual',
    'bonificacion'
);


--
-- Name: actualizar_conduce(uuid, uuid, date, text, text, text, text, jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.actualizar_conduce(_conduce_id uuid, _cliente_id uuid, _fecha date, _direccion_entrega text, _transportista text, _vehiculo text, _notas text, _lineas jsonb) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE
  _tenant uuid := public.current_tenant_id();
  _user uuid := auth.uid();
  _con RECORD; _line jsonb;
BEGIN
  IF _tenant IS NULL THEN RAISE EXCEPTION 'Sin empresa'; END IF;
  IF NOT (public.has_role(_user, 'administrador') OR public.has_role(_user, 'contador') OR public.has_role(_user, 'agente_facturacion')) THEN
    RAISE EXCEPTION 'Sin permiso para editar conduces';
  END IF;
  SELECT * INTO _con FROM public.conduces WHERE id = _conduce_id AND tenant_id = _tenant;
  IF _con IS NULL THEN RAISE EXCEPTION 'Conduce no encontrado'; END IF;
  IF _con.estado <> 'borrador' THEN RAISE EXCEPTION 'Solo se pueden editar conduces en borrador'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.clientes WHERE id = _cliente_id AND tenant_id = _tenant) THEN
    RAISE EXCEPTION 'Cliente no encontrado';
  END IF;
  IF _lineas IS NULL OR jsonb_typeof(_lineas) <> 'array' OR jsonb_array_length(_lineas) = 0 THEN
    RAISE EXCEPTION 'El conduce necesita al menos una línea';
  END IF;

  UPDATE public.conduces SET
    cliente_id = _cliente_id, fecha = COALESCE(_fecha, fecha),
    direccion_entrega = NULLIF(btrim(_direccion_entrega), ''),
    transportista = NULLIF(btrim(_transportista), ''),
    vehiculo = NULLIF(btrim(_vehiculo), ''),
    notas = NULLIF(btrim(_notas), '')
  WHERE id = _conduce_id;

  DELETE FROM public.conduce_lineas WHERE conduce_id = _conduce_id;
  FOR _line IN SELECT * FROM jsonb_array_elements(_lineas) LOOP
    IF COALESCE(btrim(_line->>'descripcion'), '') = '' OR COALESCE((_line->>'cantidad')::numeric, 0) <= 0 THEN
      RAISE EXCEPTION 'Cada línea necesita descripción y cantidad mayor que cero';
    END IF;
    INSERT INTO public.conduce_lineas(tenant_id, conduce_id, descripcion, cantidad, unidad, producto_id)
    VALUES (_tenant, _conduce_id, btrim(_line->>'descripcion'), (_line->>'cantidad')::numeric,
            COALESCE(NULLIF(btrim(_line->>'unidad'), ''), 'und'),
            NULLIF(_line->>'producto_id', '')::uuid);
  END LOOP;

  RETURN _conduce_id;
END $$;


--
-- Name: actualizar_cotizacion(uuid, uuid, date, integer, public.tipo_descuento, numeric, text, jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.actualizar_cotizacion(_cotizacion_id uuid, _cliente_id uuid, _fecha date, _validez_dias integer, _tipo_descuento public.tipo_descuento, _descuento_valor numeric, _notas text, _lineas jsonb) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE
  _tenant uuid; _user uuid; _cot RECORD;
  _subtotal numeric(14,2) := 0; _itbis numeric(14,2) := 0; _desc_abs numeric(14,2);
  _line jsonb; _ls numeric; _li numeric;
BEGIN
  _user := auth.uid();
  SELECT tenant_id INTO _tenant FROM public.profiles WHERE id = _user;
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
END $$;


--
-- Name: actualizar_factura(uuid, uuid, public.condicion_pago, date, public.tipo_descuento, numeric, jsonb, jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.actualizar_factura(_factura_id uuid, _cliente_id uuid, _condicion public.condicion_pago, _fecha date, _tipo_descuento public.tipo_descuento, _descuento_valor numeric, _lineas jsonb, _cuotas jsonb DEFAULT NULL::jsonb) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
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
  _user := auth.uid();
  SELECT tenant_id INTO _tenant FROM public.profiles WHERE id = _user;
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
END $$;


--
-- Name: actualizar_gasto(uuid, date, uuid, text, public.tipo_ncf_compra, public.categoria_gasto_606, text, uuid, public.condicion_pago, date, numeric, numeric, numeric, numeric, numeric, uuid, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.actualizar_gasto(_gasto_id uuid, _fecha date, _proveedor_id uuid, _ncf text, _tipo_ncf_compra public.tipo_ncf_compra, _categoria public.categoria_gasto_606, _concepto text, _cuenta_gasto_id uuid, _condicion_pago public.condicion_pago, _fecha_vencimiento date, _subtotal numeric, _itbis numeric, _total numeric, _itbis_retenido numeric, _isr_retenido numeric, _cuenta_pago_id uuid, _notas text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE
  _tenant uuid; _user uuid; g RECORD; n RECORD;
  _sub numeric(14,2); _itb numeric(14,2); _tot numeric(14,2);
  _pagado numeric(14,2);
BEGIN
  _user := auth.uid();
  SELECT tenant_id INTO _tenant FROM public.profiles WHERE id = _user;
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
END $$;


--
-- Name: anular_cobro(uuid, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.anular_cobro(_cobro_id uuid, _motivo text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE
  _cobro public.cobros%ROWTYPE;
  _user uuid := auth.uid();
  _antes jsonb; _asiento_old uuid;
BEGIN
  IF _motivo IS NULL OR length(trim(_motivo)) < 3 THEN
    RAISE EXCEPTION 'Debe indicar un motivo de anulacion';
  END IF;
  SELECT * INTO _cobro FROM public.cobros WHERE id = _cobro_id;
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
END; $$;


--
-- Name: anular_factura(uuid, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.anular_factura(_factura_id uuid, _motivo text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE
  _tenant uuid; _user uuid; _f RECORD; _old RECORD;
  _rev_id uuid; _l RECORD;
BEGIN
  _user := auth.uid();
  SELECT tenant_id INTO _tenant FROM public.profiles WHERE id = _user;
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
END $$;


--
-- Name: aplicar_pago_prestamos_nomina(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.aplicar_pago_prestamos_nomina(_nomina_id uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE
  _tenant uuid; _det RECORD; _factor numeric; _nom RECORD;
  _prest RECORD; _restante numeric; _aplicar numeric;
BEGIN
  SELECT tenant_id INTO _tenant FROM profiles WHERE id = auth.uid();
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
END $$;


--
-- Name: calcular_descuento_abs(numeric, public.tipo_descuento, numeric); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.calcular_descuento_abs(_subtotal numeric, _tipo public.tipo_descuento, _valor numeric) RETURNS numeric
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
  SELECT CASE WHEN _tipo = 'porcentaje' THEN ROUND(_subtotal * (_valor/100.0), 2) ELSE COALESCE(_valor,0) END
$$;


--
-- Name: calcular_isr_mensual(uuid, numeric); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.calcular_isr_mensual(_tenant uuid, _gravable_mensual numeric) RETURNS numeric
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE
  _gravable_anual numeric;
  _tramo RECORD;
  _isr_anual numeric := 0;
  _anio int := EXTRACT(YEAR FROM CURRENT_DATE)::int;
BEGIN
  _gravable_anual := _gravable_mensual * 12;
  SELECT * INTO _tramo FROM public.isr_escalas
    WHERE tenant_id = _tenant AND anio = _anio
      AND _gravable_anual >= desde AND (hasta IS NULL OR _gravable_anual <= hasta)
    ORDER BY tramo DESC LIMIT 1;
  IF _tramo IS NULL THEN RETURN 0; END IF;
  _isr_anual := _tramo.cuota_fija + ((_gravable_anual - _tramo.desde) * _tramo.tasa);
  RETURN ROUND(_isr_anual / 12.0, 2);
END $$;


--
-- Name: calcular_prestaciones(uuid, public.motivo_terminacion, date); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.calcular_prestaciones(_empleado_id uuid, _motivo public.motivo_terminacion, _fecha_salida date) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE
  _tenant uuid; _emp RECORD; _anios numeric; _dia numeric;
  _preaviso_d int := 0; _cesantia_d int := 0;
  _preaviso_m numeric := 0; _cesantia_m numeric := 0;
  _vac_dias numeric := 0; _vac_m numeric := 0;
  _reg_m numeric := 0; _meses_trab numeric;
BEGIN
  SELECT tenant_id INTO _tenant FROM profiles WHERE id = auth.uid();
  SELECT * INTO _emp FROM empleados WHERE id = _empleado_id AND tenant_id = _tenant;
  IF _emp IS NULL THEN RAISE EXCEPTION 'Empleado no encontrado'; END IF;

  _anios := EXTRACT(EPOCH FROM (_fecha_salida - _emp.fecha_ingreso)) / (365.25 * 86400);
  _dia := _emp.salario_base / 23.83;

  IF _motivo IN ('desahucio','despido_justificado','mutuo_acuerdo') THEN
    IF _motivo = 'desahucio' THEN
      IF _anios >= 1.0/12 AND _anios < 0.25 THEN _preaviso_d := 7;
      ELSIF _anios < 0.5 THEN _preaviso_d := 14;
      ELSIF _anios >= 0.5 THEN _preaviso_d := 28; END IF;
    END IF;
    IF _motivo = 'desahucio' OR _motivo = 'mutuo_acuerdo' THEN
      IF _anios >= 3.0/12 AND _anios < 0.5 THEN _cesantia_d := 6;
      ELSIF _anios < 1 THEN _cesantia_d := 13;
      ELSIF _anios < 5 THEN _cesantia_d := FLOOR(_anios) * 21;
      ELSE _cesantia_d := FLOOR(_anios) * 23; END IF;
    END IF;
  END IF;

  _preaviso_m := ROUND(_preaviso_d * _dia, 2);
  _cesantia_m := ROUND(_cesantia_d * _dia, 2);

  IF _anios >= 1 THEN _vac_dias := CASE WHEN _anios < 5 THEN 14 ELSE 18 END;
  ELSE _vac_dias := ROUND(14 * _anios, 2); END IF;
  _vac_m := ROUND(_vac_dias * _dia, 2);

  _meses_trab := EXTRACT(MONTH FROM _fecha_salida) + (EXTRACT(DAY FROM _fecha_salida)/30.0);
  _reg_m := ROUND(_emp.salario_base * (_meses_trab / 12.0), 2);

  RETURN jsonb_build_object(
    'anos_servicio', ROUND(_anios::numeric, 3),
    'salario_diario', ROUND(_dia::numeric, 2),
    'preaviso_dias', _preaviso_d, 'preaviso_monto', _preaviso_m,
    'cesantia_dias', _cesantia_d, 'cesantia_monto', _cesantia_m,
    'vacaciones_dias', _vac_dias, 'vacaciones_monto', _vac_m,
    'regalia_monto', _reg_m,
    'total', _preaviso_m + _cesantia_m + _vac_m + _reg_m
  );
END $$;


--
-- Name: cambiar_estado_conduce(uuid, public.estado_conduce, text, date, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.cambiar_estado_conduce(_conduce_id uuid, _estado public.estado_conduce, _recibido_por text DEFAULT NULL::text, _fecha_entrega date DEFAULT NULL::date, _motivo text DEFAULT NULL::text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE
  _tenant uuid := public.current_tenant_id();
  _user uuid := auth.uid();
  _con RECORD;
BEGIN
  IF _tenant IS NULL THEN RAISE EXCEPTION 'Sin empresa'; END IF;
  IF NOT (public.has_role(_user, 'administrador') OR public.has_role(_user, 'contador') OR public.has_role(_user, 'agente_facturacion')) THEN
    RAISE EXCEPTION 'Sin permiso';
  END IF;
  SELECT * INTO _con FROM public.conduces WHERE id = _conduce_id AND tenant_id = _tenant;
  IF _con IS NULL THEN RAISE EXCEPTION 'Conduce no encontrado'; END IF;

  IF _estado = 'despachado' AND _con.estado = 'borrador' THEN
    UPDATE public.conduces SET estado = 'despachado' WHERE id = _conduce_id;
  ELSIF _estado = 'entregado' AND _con.estado IN ('borrador', 'despachado') THEN
    UPDATE public.conduces SET estado = 'entregado',
      recibido_por = NULLIF(btrim(_recibido_por), ''),
      fecha_entrega = COALESCE(_fecha_entrega, CURRENT_DATE)
    WHERE id = _conduce_id;
  ELSIF _estado = 'anulado' AND _con.estado IN ('borrador', 'despachado') THEN
    IF COALESCE(btrim(_motivo), '') = '' THEN RAISE EXCEPTION 'Indica el motivo de la anulación'; END IF;
    UPDATE public.conduces SET estado = 'anulado', motivo_anulacion = btrim(_motivo) WHERE id = _conduce_id;
  ELSIF _estado = 'borrador' AND _con.estado = 'despachado' THEN
    UPDATE public.conduces SET estado = 'borrador' WHERE id = _conduce_id;
  ELSE
    RAISE EXCEPTION 'Cambio de estado no permitido (% → %)', _con.estado, _estado;
  END IF;
END $$;


--
-- Name: cerrar_factura(uuid, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.cerrar_factura(_factura_id uuid, _motivo text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE
  _tenant uuid; _user uuid; _f RECORD;
BEGIN
  _user := auth.uid();
  SELECT tenant_id INTO _tenant FROM public.profiles WHERE id = _user;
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
END $$;


--
-- Name: cerrar_nomina(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.cerrar_nomina(_nomina_id uuid) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE
  _tenant uuid; _user uuid; _nom RECORD; _asiento_id uuid;
  _c_sueldo uuid; _c_tss_gasto uuid; _c_infotep_gasto uuid;
  _c_sueldo_pag uuid; _c_tss_pag uuid; _c_isr_pag uuid;
  _tot_bruto numeric; _tot_tss_pat numeric; _tot_infotep numeric;
  _tot_sfs_e numeric; _tot_afp_e numeric; _tot_isr numeric; _tot_neto numeric;
  _tot_tss_total numeric;
BEGIN
  _user := auth.uid();
  SELECT tenant_id INTO _tenant FROM profiles WHERE id = _user;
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
END $$;


--
-- Name: convertir_cotizacion_a_factura(uuid, public.tipo_ncf, public.condicion_pago, jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.convertir_cotizacion_a_factura(_cotizacion_id uuid, _tipo_ncf public.tipo_ncf, _condicion public.condicion_pago, _cuotas jsonb DEFAULT NULL::jsonb) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE
  _tenant uuid; _cot RECORD; _lineas jsonb; _factura_id uuid;
BEGIN
  SELECT tenant_id INTO _tenant FROM public.profiles WHERE id = auth.uid();
  SELECT * INTO _cot FROM public.cotizaciones WHERE id = _cotizacion_id AND tenant_id = _tenant;
  IF _cot IS NULL THEN RAISE EXCEPTION 'Cotización no encontrada'; END IF;

  SELECT jsonb_agg(jsonb_build_object('descripcion', descripcion, 'cantidad', cantidad, 'precio', precio, 'tasa_itbis', tasa_itbis))
    INTO _lineas FROM public.cotizacion_lineas WHERE cotizacion_id = _cotizacion_id;

  _factura_id := public.crear_factura(_cot.cliente_id, _tipo_ncf, _condicion, CURRENT_DATE,
    _cot.tipo_descuento, _cot.descuento_valor, _lineas, _cuotas);

  UPDATE public.cotizaciones SET estado = 'convertida', factura_id = _factura_id WHERE id = _cotizacion_id;
  RETURN _factura_id;
END $$;


--
-- Name: crear_conduce(uuid, date, text, text, text, text, jsonb, uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.crear_conduce(_cliente_id uuid, _fecha date, _direccion_entrega text, _transportista text, _vehiculo text, _notas text, _lineas jsonb, _factura_id uuid DEFAULT NULL::uuid) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE
  _tenant uuid := public.current_tenant_id();
  _user uuid := auth.uid();
  _id uuid; _next bigint; _numero text; _line jsonb;
BEGIN
  IF _tenant IS NULL THEN RAISE EXCEPTION 'Sin empresa'; END IF;
  IF NOT (public.has_role(_user, 'administrador') OR public.has_role(_user, 'contador') OR public.has_role(_user, 'agente_facturacion')) THEN
    RAISE EXCEPTION 'Sin permiso para crear conduces';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.clientes WHERE id = _cliente_id AND tenant_id = _tenant) THEN
    RAISE EXCEPTION 'Cliente no encontrado';
  END IF;
  IF _factura_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.facturas WHERE id = _factura_id AND tenant_id = _tenant) THEN
    RAISE EXCEPTION 'Factura no encontrada';
  END IF;
  IF _lineas IS NULL OR jsonb_typeof(_lineas) <> 'array' OR jsonb_array_length(_lineas) = 0 THEN
    RAISE EXCEPTION 'El conduce necesita al menos una línea';
  END IF;

  PERFORM pg_advisory_xact_lock(hashtext('conduce:' || _tenant::text));
  SELECT COALESCE(MAX(SUBSTRING(numero FROM 'CON-(\d+)')::bigint), 0) + 1
    INTO _next FROM public.conduces WHERE tenant_id = _tenant;
  _numero := 'CON-' || lpad(_next::text, 6, '0');

  INSERT INTO public.conduces(tenant_id, numero, cliente_id, factura_id, fecha, direccion_entrega,
                              transportista, vehiculo, notas, created_by)
  VALUES (_tenant, _numero, _cliente_id, _factura_id, COALESCE(_fecha, CURRENT_DATE),
          NULLIF(btrim(_direccion_entrega), ''), NULLIF(btrim(_transportista), ''),
          NULLIF(btrim(_vehiculo), ''), NULLIF(btrim(_notas), ''), _user)
  RETURNING id INTO _id;

  FOR _line IN SELECT * FROM jsonb_array_elements(_lineas) LOOP
    IF COALESCE(btrim(_line->>'descripcion'), '') = '' OR COALESCE((_line->>'cantidad')::numeric, 0) <= 0 THEN
      RAISE EXCEPTION 'Cada línea necesita descripción y cantidad mayor que cero';
    END IF;
    INSERT INTO public.conduce_lineas(tenant_id, conduce_id, descripcion, cantidad, unidad, producto_id)
    VALUES (_tenant, _id, btrim(_line->>'descripcion'), (_line->>'cantidad')::numeric,
            COALESCE(NULLIF(btrim(_line->>'unidad'), ''), 'und'),
            NULLIF(_line->>'producto_id', '')::uuid);
  END LOOP;

  RETURN _id;
END $$;


--
-- Name: crear_conduce_desde_factura(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.crear_conduce_desde_factura(_factura_id uuid) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE
  _tenant uuid := public.current_tenant_id();
  _f RECORD; _lineas jsonb;
BEGIN
  IF _tenant IS NULL THEN RAISE EXCEPTION 'Sin empresa'; END IF;
  SELECT * INTO _f FROM public.facturas WHERE id = _factura_id AND tenant_id = _tenant;
  IF _f IS NULL THEN RAISE EXCEPTION 'Factura no encontrada'; END IF;
  IF _f.estado = 'anulada' THEN RAISE EXCEPTION 'No se puede crear un conduce de una factura anulada'; END IF;

  SELECT jsonb_agg(jsonb_build_object('descripcion', descripcion, 'cantidad', cantidad,
                                      'unidad', 'und', 'producto_id', producto_id))
    INTO _lineas FROM public.factura_lineas WHERE factura_id = _factura_id AND tenant_id = _tenant;
  IF _lineas IS NULL THEN RAISE EXCEPTION 'La factura no tiene líneas'; END IF;

  RETURN public.crear_conduce(
    _f.cliente_id, CURRENT_DATE,
    (SELECT direccion FROM public.clientes WHERE id = _f.cliente_id),
    NULL, NULL, NULL, _lineas, _factura_id);
END $$;


--
-- Name: crear_cotizacion(uuid, date, integer, public.tipo_descuento, numeric, text, jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.crear_cotizacion(_cliente_id uuid, _fecha date, _validez_dias integer, _tipo_descuento public.tipo_descuento, _descuento_valor numeric, _notas text, _lineas jsonb) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE
  _tenant uuid; _user uuid; _id uuid; _numero text;
  _subtotal numeric(14,2) := 0; _itbis numeric(14,2) := 0; _desc_abs numeric(14,2);
  _line jsonb; _ls numeric; _li numeric; _next bigint;
BEGIN
  _user := auth.uid();
  SELECT tenant_id INTO _tenant FROM public.profiles WHERE id = _user;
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
END $$;


--
-- Name: crear_factura(uuid, public.tipo_ncf, public.condicion_pago, date, public.tipo_descuento, numeric, jsonb, jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.crear_factura(_cliente_id uuid, _tipo_ncf public.tipo_ncf, _condicion public.condicion_pago, _fecha date, _tipo_descuento public.tipo_descuento, _descuento_valor numeric, _lineas jsonb, _cuotas jsonb DEFAULT NULL::jsonb) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE
  _tenant uuid; _user uuid; _ncf text;
  _factura_id uuid; _asiento_id uuid;
  _subtotal numeric(14,2) := 0; _itbis numeric(14,2) := 0; _total numeric(14,2) := 0;
  _desc_abs numeric(14,2);
  _line jsonb; _ls numeric; _li numeric;
  _cuenta_caja uuid; _cuenta_cxc uuid; _cuenta_ingresos uuid; _cuenta_itbis uuid;
  _cuota jsonb; _num integer := 0;
BEGIN
  _user := auth.uid();
  IF _user IS NULL THEN RAISE EXCEPTION 'No autenticado'; END IF;
  SELECT tenant_id INTO _tenant FROM public.profiles WHERE id = _user;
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
$$;


--
-- Name: crear_factura_api(uuid, uuid, public.tipo_ncf, public.condicion_pago, date, public.tipo_descuento, numeric, jsonb, jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.crear_factura_api(_tenant uuid, _cliente_id uuid, _tipo_ncf public.tipo_ncf, _condicion public.condicion_pago, _fecha date, _tipo_descuento public.tipo_descuento, _descuento_valor numeric, _lineas jsonb, _cuotas jsonb DEFAULT NULL::jsonb) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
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

  UPDATE public.ncf_secuencias SET secuencia_actual = secuencia_actual + 1
    WHERE tenant_id = _tenant AND tipo = _tipo_ncf AND activo = true
    RETURNING secuencia_actual, prefijo INTO _next, _prefijo;
  IF _next IS NULL THEN RAISE EXCEPTION 'Secuencia NCF no configurada para %', _tipo_ncf; END IF;
  _ncf := _prefijo || lpad(_next::text, 8, '0');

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
END $$;


--
-- Name: current_tenant_id(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.current_tenant_id() RETURNS uuid
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  SELECT p.tenant_id
    FROM public.profiles p
   WHERE p.id = auth.uid()
     AND (
       COALESCE(auth.jwt() ->> 'aal', 'aal1') = 'aal2'
       OR NOT EXISTS (
         SELECT 1 FROM auth.mfa_factors f
          WHERE f.user_id = auth.uid() AND f.status = 'verified'
       )
     )
$$;


--
-- Name: delete_email(text, bigint); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.delete_email(queue_name text, message_id bigint) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
BEGIN
  RETURN pgmq.delete(queue_name, message_id);
EXCEPTION WHEN undefined_table THEN
  RETURN FALSE;
END;
$$;


--
-- Name: editar_cobro(uuid, numeric, date, text, uuid, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.editar_cobro(_cobro_id uuid, _monto numeric, _fecha date, _metodo text, _banco_id uuid, _nota text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE
  _cobro public.cobros%ROWTYPE;
  _fact public.facturas%ROWTYPE;
  _tenant uuid; _user uuid := auth.uid();
  _antes jsonb; _despues jsonb;
  _cuenta_caja uuid; _cuenta_cxc uuid; _nuevo_asiento uuid;
BEGIN
  SELECT * INTO _cobro FROM public.cobros WHERE id = _cobro_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Cobro no encontrado'; END IF;
  IF _cobro.estado = 'anulado' THEN RAISE EXCEPTION 'No se puede editar un cobro anulado'; END IF;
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
END; $$;


--
-- Name: email_queue_dispatch(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.email_queue_dispatch() RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pgmq.q_auth_emails)
     AND NOT EXISTS (SELECT 1 FROM pgmq.q_transactional_emails) THEN
    BEGIN
      -- Serialize disarm against email_queue_wake on a shared advisory lock, then
      -- re-read under it: an enqueue racing the unschedule either committed (we
      -- see its row and leave the cron) or waits and re-arms after we commit.
      PERFORM pg_catalog.pg_advisory_xact_lock(7700000000000001);
      IF EXISTS (SELECT 1 FROM pgmq.q_auth_emails)
         OR EXISTS (SELECT 1 FROM pgmq.q_transactional_emails) THEN
        RETURN;
      END IF;
      PERFORM cron.unschedule('process-email-queue');
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING 'email_queue_dispatch: cron unschedule failed: %', SQLERRM;
    END;
    RETURN;
  END IF;

  IF (SELECT retry_after_until FROM public.email_send_state WHERE id = 1) > now() THEN
    RETURN;
  END IF;

  -- Migración (S2): la URL del procesador se configura por entorno en el vault.
  IF NOT EXISTS (SELECT 1 FROM vault.decrypted_secrets WHERE name = 'email_queue_process_url') THEN
    RETURN;
  END IF;

  PERFORM net.http_post(
    url := (SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name = 'email_queue_process_url'),
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'Lovable-Context', 'cron',
      'Authorization', 'Bearer ' || (
        SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name = 'email_queue_service_role_key'
      )
    ),
    body := '{}'::jsonb
  );
END;
$$;


--
-- Name: email_queue_wake(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.email_queue_wake() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $_$
BEGIN
  -- Runs inside the enqueue transaction; the outer handler guarantees nothing
  -- below can roll back the customer's email. Shared advisory lock serializes
  -- arming against email_queue_dispatch's disarm.
  PERFORM pg_catalog.pg_advisory_xact_lock(7700000000000001);
  IF NOT EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'process-email-queue') THEN
    BEGIN
      PERFORM cron.schedule('process-email-queue', '5 seconds', $cron$ SELECT public.email_queue_dispatch(); $cron$);
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING 'email_queue_wake: cron schedule failed: %', SQLERRM;
    END;
  END IF;

  BEGIN
    PERFORM net.http_post(
      url := (SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name = 'email_queue_process_url'),
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'Lovable-Context', 'cron',
        'Authorization', 'Bearer ' || (
          SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name = 'email_queue_service_role_key'
        )
      ),
      body := '{}'::jsonb
    );
  EXCEPTION WHEN OTHERS THEN NULL;
  END;

  RETURN NULL;
EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'email_queue_wake failed (enqueue preserved): %', SQLERRM;
  RETURN NULL;
END;
$_$;


--
-- Name: emit_webhook(uuid, text, jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.emit_webhook(_tenant uuid, _event text, _payload jsonb) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE _ep RECORD;
BEGIN
  FOR _ep IN
    SELECT id FROM public.webhook_endpoints
    WHERE tenant_id = _tenant AND active = true AND (_event = ANY(events) OR '*' = ANY(events))
  LOOP
    INSERT INTO public.webhook_deliveries(endpoint_id, tenant_id, event_type, payload)
    VALUES (_ep.id, _tenant, _event, _payload);
  END LOOP;
END $$;


--
-- Name: enqueue_email(text, jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.enqueue_email(queue_name text, payload jsonb) RETURNS bigint
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
BEGIN
  RETURN pgmq.send(queue_name, payload);
EXCEPTION WHEN undefined_table THEN
  PERFORM pgmq.create(queue_name);
  RETURN pgmq.send(queue_name, payload);
END;
$$;


--
-- Name: facturacion_mes_actual(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.facturacion_mes_actual() RETURNS numeric
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  SELECT COALESCE(SUM(total),0)::numeric
  FROM public.facturas
  WHERE tenant_id = current_tenant_id()
    AND date_trunc('month', fecha) = date_trunc('month', CURRENT_DATE);
$$;


--
-- Name: fn_descontar_stock_factura(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.fn_descontar_stock_factura() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE _p RECORD; _nuevo numeric;
BEGIN
  IF NEW.producto_id IS NULL THEN RETURN NEW; END IF;
  SELECT * INTO _p FROM productos WHERE id = NEW.producto_id;
  IF _p IS NULL OR _p.controla_inventario = false THEN RETURN NEW; END IF;
  _nuevo := _p.stock - NEW.cantidad;
  INSERT INTO movimientos_inventario(tenant_id, producto_id, tipo, cantidad, stock_anterior, stock_nuevo, motivo, factura_id, fecha, created_by)
  VALUES (NEW.tenant_id, NEW.producto_id, 'venta', NEW.cantidad, _p.stock, _nuevo, 'Venta factura', NEW.factura_id, CURRENT_DATE, auth.uid());
  UPDATE productos SET stock = _nuevo WHERE id = NEW.producto_id;
  RETURN NEW;
END $$;


--
-- Name: fn_recalc_cuotas_por_factura(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.fn_recalc_cuotas_por_factura() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
BEGIN
  PERFORM public.recalcular_cuotas_factura(NEW.id);
  RETURN NULL;
END $$;


--
-- Name: fn_recalc_cuotas_por_insert(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.fn_recalc_cuotas_por_insert() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE _id uuid;
BEGIN
  FOR _id IN SELECT DISTINCT factura_id FROM nuevas LOOP
    PERFORM public.recalcular_cuotas_factura(_id);
  END LOOP;
  RETURN NULL;
END $$;


--
-- Name: fn_wh_cliente(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.fn_wh_cliente() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
BEGIN
  PERFORM public.emit_webhook(NEW.tenant_id,
    CASE WHEN TG_OP='INSERT' THEN 'cliente.created' ELSE 'cliente.updated' END,
    jsonb_build_object('id', NEW.id, 'razon_social', NEW.razon_social, 'documento', NEW.documento, 'tipo_documento', NEW.tipo_documento, 'email', NEW.email, 'telefono', NEW.telefono));
  RETURN NEW;
END $$;


--
-- Name: fn_wh_cobro(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.fn_wh_cobro() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
BEGIN
  PERFORM public.emit_webhook(NEW.tenant_id,
    CASE WHEN TG_OP = 'INSERT' THEN 'cobro.created' ELSE 'cobro.updated' END,
    jsonb_build_object('id', NEW.id, 'factura_id', NEW.factura_id,
      'cliente_id', (SELECT f.cliente_id FROM public.facturas f WHERE f.id = NEW.factura_id),
      'monto', NEW.monto, 'fecha', NEW.fecha, 'metodo', NEW.metodo,
      'banco_id', NEW.banco_id, 'estado', NEW.estado));
  RETURN NEW;
END $$;


--
-- Name: fn_wh_factura(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.fn_wh_factura() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    PERFORM public.emit_webhook(NEW.tenant_id, 'factura.created',
      jsonb_build_object('id', NEW.id, 'ncf', NEW.ncf, 'cliente_id', NEW.cliente_id,
        'fecha', NEW.fecha, 'total', NEW.total, 'estado', NEW.estado, 'condicion_pago', NEW.condicion_pago));
  ELSE
    PERFORM public.emit_webhook(NEW.tenant_id, 'factura.updated',
      jsonb_build_object('id', NEW.id, 'ncf', NEW.ncf, 'cliente_id', NEW.cliente_id,
        'total', NEW.total, 'estado', NEW.estado, 'monto_pagado', NEW.monto_pagado));
    IF OLD.estado <> 'pagada' AND NEW.estado = 'pagada' THEN
      PERFORM public.emit_webhook(NEW.tenant_id, 'factura.paid',
        jsonb_build_object('id', NEW.id, 'ncf', NEW.ncf, 'cliente_id', NEW.cliente_id,
          'total', NEW.total, 'monto_pagado', NEW.monto_pagado));
    END IF;
  END IF;
  RETURN NEW;
END $$;


--
-- Name: generar_facturas_recurrentes(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.generar_facturas_recurrentes() RETURNS integer
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE
  _rec RECORD; _lineas jsonb; _cuotas jsonb; _new_id uuid; _count integer := 0;
  _interval interval; _monto_cuota numeric; _i integer;
BEGIN
  FOR _rec IN
    SELECT * FROM public.facturas_recurrentes
    WHERE activo = true AND proxima_emision <= CURRENT_DATE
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
END $$;


--
-- Name: generar_ir3(integer, integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.generar_ir3(_anio integer, _mes integer) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  SELECT jsonb_build_object(
    'periodo', _anio::text || lpad(_mes::text,2,'0'),
    'total_isr', COALESCE(SUM(d.isr),0),
    'total_bruto', COALESCE(SUM(d.total_ingresos),0),
    'empleados', COALESCE(jsonb_agg(jsonb_build_object(
      'cedula', e.cedula,
      'nombre', e.apellidos || ', ' || e.nombres,
      'bruto', d.total_ingresos, 'sfs', d.sfs, 'afp', d.afp, 'isr', d.isr
    )), '[]'::jsonb)
  )
  FROM nomina_detalle d
  JOIN nominas n ON n.id = d.nomina_id
  JOIN empleados e ON e.id = d.empleado_id
  WHERE d.tenant_id = current_tenant_id()
    AND n.estado IN ('cerrada','pagada') AND n.tipo = 'regular'
    AND EXTRACT(YEAR FROM n.fecha_pago) = _anio
    AND EXTRACT(MONTH FROM n.fecha_pago) = _mes
$$;


--
-- Name: generar_regalia_pascual(integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.generar_regalia_pascual(_anio integer) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE
  _tenant uuid; _user uuid; _nom_id uuid; _emp RECORD;
  _meses numeric; _monto numeric; _total numeric := 0;
BEGIN
  _user := auth.uid();
  SELECT tenant_id INTO _tenant FROM profiles WHERE id = _user;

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
END $$;


--
-- Name: get_cuenta_id(uuid, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_cuenta_id(_tenant uuid, _codigo text) RETURNS uuid
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  SELECT id FROM cuentas_contables WHERE tenant_id = _tenant AND codigo = _codigo LIMIT 1;
$$;


--
-- Name: get_planes_catalogo(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_planes_catalogo() RETURNS TABLE(codigo public.plan_codigo, nombre text, precio numeric, precio_nomina numeric, limite_facturacion numeric, max_administradores integer, max_agentes_facturacion integer, max_contadores integer, descripcion text)
    LANGUAGE sql STABLE
    SET search_path TO 'public'
    AS $$
  SELECT 'emprendedor'::plan_codigo, 'Emprendedor'::text, 1190::numeric, 300::numeric, 500000::numeric, 1, 1, 1,
         'Ideal para emprendedores. Incluye 1 administrador y 1 agente de facturación o contador.'::text
  UNION ALL
  SELECT 'mipyme'::plan_codigo, 'Mipyme'::text, 3190::numeric, 600::numeric, 1200000::numeric, 1, 1, 1,
         'Para pequeñas empresas con equipo completo de facturación y contabilidad.'::text
  UNION ALL
  SELECT 'corporativo'::plan_codigo, 'Corporativo'::text, 5190::numeric, 900::numeric, 4500000::numeric, 1, 3, 1,
         'Para empresas en crecimiento con múltiples agentes de facturación.'::text;
$$;


--
-- Name: get_super_admin_emails(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_super_admin_emails() RETURNS TABLE(email text, nombre text)
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
BEGIN
  RETURN QUERY
  SELECT u.email::text, COALESCE(p.nombre, '')::text
    FROM public.user_roles ur
    JOIN auth.users u ON u.id = ur.user_id
    LEFT JOIN public.profiles p ON p.id = ur.user_id
   WHERE ur.role = 'super_admin'
     AND u.email IS NOT NULL;
END;
$$;


--
-- Name: handle_new_user(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.handle_new_user() RETURNS trigger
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


--
-- Name: has_role(uuid, public.app_role); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.has_role(_user_id uuid, _role public.app_role) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.user_roles
    WHERE user_id = _user_id
      AND role = _role
      AND tenant_id = public.current_tenant_id()
  )
$$;


--
-- Name: is_super_admin(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.is_super_admin(_user_id uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.user_roles
    WHERE user_id = _user_id AND role::text = 'super_admin'
  )
$$;


--
-- Name: marcar_cuotas_vencidas(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.marcar_cuotas_vencidas() RETURNS integer
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE _n integer;
BEGIN
  UPDATE public.factura_cuotas fc
     SET estado = 'vencida'::estado_cuota
    FROM public.facturas f
   WHERE f.id = fc.factura_id
     AND f.estado NOT IN ('anulada','cerrada')
     AND fc.estado IN ('pendiente','parcial')
     AND fc.monto_pagado < fc.monto - 0.01
     AND fc.fecha_vencimiento < (now() AT TIME ZONE 'America/Santo_Domingo')::date;
  GET DIAGNOSTICS _n = ROW_COUNT;
  RETURN _n;
END $$;


--
-- Name: move_to_dlq(text, text, bigint, jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.move_to_dlq(source_queue text, dlq_name text, message_id bigint, payload jsonb) RETURNS bigint
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
DECLARE new_id BIGINT;
BEGIN
  SELECT pgmq.send(dlq_name, payload) INTO new_id;
  PERFORM pgmq.delete(source_queue, message_id);
  RETURN new_id;
EXCEPTION WHEN undefined_table THEN
  BEGIN
    PERFORM pgmq.create(dlq_name);
  EXCEPTION WHEN OTHERS THEN
    NULL;
  END;
  SELECT pgmq.send(dlq_name, payload) INTO new_id;
  BEGIN
    PERFORM pgmq.delete(source_queue, message_id);
  EXCEPTION WHEN undefined_table THEN
    NULL;
  END;
  RETURN new_id;
END;
$$;


--
-- Name: procesar_nomina(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.procesar_nomina(_nomina_id uuid) RETURNS integer
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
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
  _user := auth.uid();
  SELECT tenant_id INTO _tenant FROM profiles WHERE id = _user;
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
END $$;


--
-- Name: read_email_batch(text, integer, integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.read_email_batch(queue_name text, batch_size integer, vt integer) RETURNS TABLE(msg_id bigint, read_ct integer, message jsonb)
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
BEGIN
  RETURN QUERY SELECT r.msg_id, r.read_ct, r.message FROM pgmq.read(queue_name, vt, batch_size) r;
EXCEPTION WHEN undefined_table THEN
  PERFORM pgmq.create(queue_name);
  RETURN;
END;
$$;


--
-- Name: recalcular_cuotas_factura(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.recalcular_cuotas_factura(_factura_id uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE
  _f record;
  _suma numeric;
  _disp numeric;
  _hoy date := (now() AT TIME ZONE 'America/Santo_Domingo')::date;
BEGIN
  SELECT id, total, COALESCE(monto_pagado,0) AS monto_pagado, estado
    INTO _f FROM public.facturas WHERE id = _factura_id;
  IF NOT FOUND OR _f.estado IN ('anulada','cerrada') THEN RETURN; END IF;

  IF _f.estado = 'pagada' THEN
    UPDATE public.factura_cuotas
       SET monto_pagado = monto, estado = 'pagada'::estado_cuota
     WHERE factura_id = _factura_id
       AND (monto_pagado IS DISTINCT FROM monto OR estado IS DISTINCT FROM 'pagada'::estado_cuota);
    RETURN;
  END IF;

  SELECT COALESCE(SUM(monto),0) INTO _suma FROM public.factura_cuotas WHERE factura_id = _factura_id;
  IF _suma = 0 THEN RETURN; END IF;
  _disp := GREATEST(_f.monto_pagado - GREATEST(_f.total - _suma, 0), 0);

  WITH base AS (
    SELECT id, monto, fecha_vencimiento,
           LEAST(monto, GREATEST(_disp - (SUM(monto) OVER (ORDER BY numero_cuota, id) - monto), 0)) AS pag
      FROM public.factura_cuotas
     WHERE factura_id = _factura_id
  ), calc AS (
    SELECT id, pag,
           CASE
             WHEN pag >= monto - 0.01 THEN 'pagada'
             WHEN fecha_vencimiento < _hoy THEN 'vencida'
             WHEN pag > 0 THEN 'parcial'
             ELSE 'pendiente'
           END::estado_cuota AS est
      FROM base
  )
  UPDATE public.factura_cuotas fc
     SET monto_pagado = calc.pag, estado = calc.est
    FROM calc
   WHERE fc.id = calc.id
     AND (fc.monto_pagado IS DISTINCT FROM calc.pag OR fc.estado IS DISTINCT FROM calc.est);
END $$;


--
-- Name: registrar_cobro(uuid, numeric, text, date); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.registrar_cobro(_factura_id uuid, _monto numeric, _metodo text, _fecha date) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE
  _tenant UUID; _user UUID; _cobro_id UUID; _asiento_id UUID;
  _cuenta_caja UUID; _cuenta_cxc UUID;
  _fact RECORD;
BEGIN
  _user := auth.uid();
  SELECT tenant_id INTO _tenant FROM public.profiles WHERE id = _user;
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
$$;


--
-- Name: registrar_cobro(uuid, numeric, text, date, uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.registrar_cobro(_factura_id uuid, _monto numeric, _metodo text, _fecha date, _banco_id uuid DEFAULT NULL::uuid) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE
  _tenant UUID; _user UUID; _cobro_id UUID; _asiento_id UUID;
  _cuenta_caja UUID; _cuenta_cxc UUID;
  _fact RECORD;
BEGIN
  _user := auth.uid();
  SELECT tenant_id INTO _tenant FROM public.profiles WHERE id = _user;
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
$$;


--
-- Name: registrar_cobro(uuid, numeric, text, date, uuid, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.registrar_cobro(_factura_id uuid, _monto numeric, _metodo text, _fecha date, _banco_id uuid DEFAULT NULL::uuid, _nota text DEFAULT NULL::text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE
  _tenant UUID; _user UUID; _cobro_id UUID; _asiento_id UUID;
  _cuenta_caja UUID; _cuenta_cxc UUID;
  _fact RECORD;
BEGIN
  _user := auth.uid();
  SELECT tenant_id INTO _tenant FROM public.profiles WHERE id = _user;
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
$$;


--
-- Name: registrar_cobro_api(uuid, uuid, numeric, text, date, uuid, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.registrar_cobro_api(_tenant uuid, _factura_id uuid, _monto numeric, _metodo text, _fecha date, _banco_id uuid DEFAULT NULL::uuid, _nota text DEFAULT NULL::text) RETURNS uuid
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

  INSERT INTO public.cobros (tenant_id, factura_id, fecha, monto, metodo, banco_id, asiento_id, nota)
  VALUES (_tenant, _factura_id, _fecha, _monto, _metodo, _banco_id, _asiento_id, _nota)
  RETURNING id INTO _cobro_id;

  UPDATE public.facturas
    SET monto_pagado = monto_pagado + _monto,
        estado = CASE WHEN monto_pagado + _monto >= total THEN 'pagada'::estado_factura ELSE estado END
    WHERE id = _factura_id;
  RETURN _cobro_id;
END $$;


--
-- Name: registrar_gasto(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.registrar_gasto(_gasto_id uuid) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE
  g RECORD;
  v_asiento_id uuid;
  v_cuenta_itbis_adel uuid;
  v_cuenta_itbis_ret uuid;
  v_cuenta_isr_ret uuid;
  v_cuenta_prov uuid;
  v_neto numeric;
BEGIN
  SELECT * INTO g FROM gastos WHERE id = _gasto_id;
  IF g IS NULL THEN RAISE EXCEPTION 'Gasto no encontrado'; END IF;
  IF g.asiento_id IS NOT NULL THEN RAISE EXCEPTION 'Gasto ya tiene asiento'; END IF;

  v_cuenta_itbis_adel := get_cuenta_id(g.tenant_id, '1.1.03.01');
  v_cuenta_itbis_ret  := get_cuenta_id(g.tenant_id, '2.1.02.01');
  v_cuenta_isr_ret    := get_cuenta_id(g.tenant_id, '2.1.02.02');
  v_cuenta_prov       := get_cuenta_id(g.tenant_id, '2.1.01.01');

  v_neto := g.total - g.itbis_retenido - g.isr_retenido;

  INSERT INTO asientos_contables (tenant_id, fecha, concepto, origen, origen_id, total_debito, total_credito)
  VALUES (g.tenant_id, g.fecha, 'Gasto: ' || g.concepto, 'gasto', g.id,
          g.subtotal + g.itbis, g.subtotal + g.itbis)
  RETURNING id INTO v_asiento_id;

  -- Débitos
  INSERT INTO asiento_lineas (asiento_id, tenant_id, cuenta_id, debito, credito, descripcion)
  VALUES (v_asiento_id, g.tenant_id, g.cuenta_gasto_id, g.subtotal, 0, g.concepto);

  IF g.itbis > 0 AND v_cuenta_itbis_adel IS NOT NULL THEN
    INSERT INTO asiento_lineas (asiento_id, tenant_id, cuenta_id, debito, credito, descripcion)
    VALUES (v_asiento_id, g.tenant_id, v_cuenta_itbis_adel, g.itbis, 0, 'ITBIS Adelantado');
  END IF;

  -- Créditos: retenciones
  IF g.itbis_retenido > 0 AND v_cuenta_itbis_ret IS NOT NULL THEN
    INSERT INTO asiento_lineas (asiento_id, tenant_id, cuenta_id, debito, credito, descripcion)
    VALUES (v_asiento_id, g.tenant_id, v_cuenta_itbis_ret, 0, g.itbis_retenido, 'ITBIS Retenido');
  END IF;
  IF g.isr_retenido > 0 AND v_cuenta_isr_ret IS NOT NULL THEN
    INSERT INTO asiento_lineas (asiento_id, tenant_id, cuenta_id, debito, credito, descripcion)
    VALUES (v_asiento_id, g.tenant_id, v_cuenta_isr_ret, 0, g.isr_retenido, 'ISR Retenido');
  END IF;

  -- Crédito final: contado contra cuenta de pago, crédito contra proveedores
  IF g.condicion_pago = 'contado' AND g.cuenta_pago_id IS NOT NULL THEN
    INSERT INTO asiento_lineas (asiento_id, tenant_id, cuenta_id, debito, credito, descripcion)
    VALUES (v_asiento_id, g.tenant_id, g.cuenta_pago_id, 0, v_neto, 'Pago de contado');
    UPDATE gastos SET asiento_id = v_asiento_id, estado = 'pagado', monto_pagado = g.total WHERE id = g.id;
  ELSE
    INSERT INTO asiento_lineas (asiento_id, tenant_id, cuenta_id, debito, credito, descripcion)
    VALUES (v_asiento_id, g.tenant_id, v_cuenta_prov, 0, v_neto, 'Cuenta por pagar');
    UPDATE gastos SET asiento_id = v_asiento_id WHERE id = g.id;
  END IF;

  RETURN v_asiento_id;
END; $$;


--
-- Name: registrar_movimiento_inventario(uuid, public.tipo_movimiento_inventario, numeric, text, date); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.registrar_movimiento_inventario(_producto_id uuid, _tipo public.tipo_movimiento_inventario, _cantidad numeric, _motivo text, _fecha date DEFAULT CURRENT_DATE) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE
  _tenant uuid; _user uuid; _p RECORD; _delta numeric; _nuevo numeric; _id uuid;
BEGIN
  _user := auth.uid();
  SELECT tenant_id INTO _tenant FROM profiles WHERE id = _user;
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
END $$;


--
-- Name: registrar_pago_gasto(uuid, numeric, uuid, date, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.registrar_pago_gasto(_gasto_id uuid, _monto numeric, _cuenta_pago_id uuid, _fecha date, _metodo text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE
  g RECORD;
  v_asiento_id uuid;
  v_pago_id uuid;
  v_cuenta_prov uuid;
  v_nuevo_pagado numeric;
BEGIN
  SELECT * INTO g FROM gastos WHERE id = _gasto_id;
  IF g IS NULL THEN RAISE EXCEPTION 'Gasto no encontrado'; END IF;
  IF g.estado = 'anulado' THEN RAISE EXCEPTION 'Gasto anulado'; END IF;

  v_nuevo_pagado := g.monto_pagado + _monto;
  IF v_nuevo_pagado > g.total + 0.01 THEN RAISE EXCEPTION 'Pago excede saldo'; END IF;

  v_cuenta_prov := get_cuenta_id(g.tenant_id, '2.1.01.01');

  INSERT INTO asientos_contables (tenant_id, fecha, concepto, origen, origen_id, total_debito, total_credito)
  VALUES (g.tenant_id, _fecha, 'Pago gasto: ' || g.concepto, 'pago_gasto', g.id, _monto, _monto)
  RETURNING id INTO v_asiento_id;

  INSERT INTO asiento_lineas (asiento_id, tenant_id, cuenta_id, debito, credito, descripcion)
  VALUES (v_asiento_id, g.tenant_id, v_cuenta_prov, _monto, 0, 'Pago a proveedor');
  INSERT INTO asiento_lineas (asiento_id, tenant_id, cuenta_id, debito, credito, descripcion)
  VALUES (v_asiento_id, g.tenant_id, _cuenta_pago_id, 0, _monto, COALESCE(_metodo,'Pago'));

  INSERT INTO pagos_gasto (tenant_id, gasto_id, fecha, monto, cuenta_pago_id, metodo, asiento_id, created_by)
  VALUES (g.tenant_id, g.id, _fecha, _monto, _cuenta_pago_id, _metodo, v_asiento_id, auth.uid())
  RETURNING id INTO v_pago_id;

  UPDATE gastos SET monto_pagado = v_nuevo_pagado,
    estado = CASE WHEN v_nuevo_pagado >= total - 0.01 THEN 'pagado'::estado_gasto ELSE 'pendiente'::estado_gasto END
  WHERE id = g.id;

  RETURN v_pago_id;
END; $$;


--
-- Name: registrar_pago_nomina(uuid, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.registrar_pago_nomina(_nomina_id uuid, _cuenta_codigo text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE
  _tenant uuid; _user uuid; _nom RECORD; _asiento_id uuid;
  _c_banco uuid; _c_sueldo_pag uuid;
BEGIN
  _user := auth.uid();
  SELECT tenant_id INTO _tenant FROM public.profiles WHERE id = _user;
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
END $$;


--
-- Name: registrar_terminacion(uuid, public.motivo_terminacion, date, numeric, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.registrar_terminacion(_empleado_id uuid, _motivo public.motivo_terminacion, _fecha_salida date, _otros numeric, _notas text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE
  _tenant uuid; _user uuid; _calc jsonb; _id uuid; _emp RECORD;
BEGIN
  _user := auth.uid();
  SELECT tenant_id INTO _tenant FROM profiles WHERE id = _user;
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
END $$;


--
-- Name: seed_nomina_defaults(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.seed_nomina_defaults(_tenant_id uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
BEGIN
  -- Tasas TSS por defecto
  INSERT INTO public.tss_tasas(tenant_id) VALUES (_tenant_id)
  ON CONFLICT DO NOTHING;

  -- Escala ISR vigente (anual)
  INSERT INTO public.isr_escalas(tenant_id, anio, tramo, desde, hasta, tasa, cuota_fija) VALUES
    (_tenant_id, EXTRACT(YEAR FROM CURRENT_DATE)::int, 1, 0,         416220.00, 0.0000,  0),
    (_tenant_id, EXTRACT(YEAR FROM CURRENT_DATE)::int, 2, 416220.01, 624329.00, 0.1500,  0),
    (_tenant_id, EXTRACT(YEAR FROM CURRENT_DATE)::int, 3, 624329.01, 867123.00, 0.2000,  31216.00),
    (_tenant_id, EXTRACT(YEAR FROM CURRENT_DATE)::int, 4, 867123.01, NULL,      0.2500,  79776.00)
  ON CONFLICT DO NOTHING;

  -- Cuentas contables del módulo
  INSERT INTO public.cuentas_contables(tenant_id, codigo, nombre, tipo, nivel, es_movimiento) VALUES
    (_tenant_id, '6.1.02',    'Gastos de Personal',          'gasto',  3, false),
    (_tenant_id, '6.1.02.01', 'Sueldos y Salarios',           'gasto',  4, true),
    (_tenant_id, '6.1.02.02', 'TSS Aporte Patronal',          'gasto',  4, true),
    (_tenant_id, '6.1.02.03', 'INFOTEP',                      'gasto',  4, true),
    (_tenant_id, '2.1.03',    'Nomina por Pagar',             'pasivo', 3, false),
    (_tenant_id, '2.1.03.01', 'Sueldos por Pagar',            'pasivo', 4, true),
    (_tenant_id, '2.1.03.02', 'TSS por Pagar',                'pasivo', 4, true),
    (_tenant_id, '2.1.03.03', 'ISR Asalariados por Pagar',    'pasivo', 4, true)
  ON CONFLICT DO NOTHING;
END $$;


--
-- Name: seed_tenant_defaults(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.seed_tenant_defaults(_tenant_id uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
BEGIN
  -- NCF secuencias
  INSERT INTO public.ncf_secuencias (tenant_id, tipo, prefijo, secuencia_actual, secuencia_hasta) VALUES
    (_tenant_id, 'B01', 'B01', 0, 99999999),
    (_tenant_id, 'B02', 'B02', 0, 99999999),
    (_tenant_id, 'B04', 'B04', 0, 99999999),
    (_tenant_id, 'B15', 'B15', 0, 99999999);

  INSERT INTO public.cuentas_contables (tenant_id, codigo, nombre, tipo, nivel, es_movimiento) VALUES
    (_tenant_id, '1', 'ACTIVOS', 'activo', 1, false),
    (_tenant_id, '1.1', 'Activos Corrientes', 'activo', 2, false),
    (_tenant_id, '1.1.01', 'Caja y Bancos', 'activo', 3, false),
    (_tenant_id, '1.1.01.01', 'Caja General', 'activo', 4, true),
    (_tenant_id, '1.1.01.02', 'Banco Principal', 'activo', 4, true),
    (_tenant_id, '1.1.02', 'Cuentas por Cobrar', 'activo', 3, false),
    (_tenant_id, '1.1.02.01', 'Clientes', 'activo', 4, true),
    (_tenant_id, '1.1.03', 'Impuestos Adelantados', 'activo', 3, false),
    (_tenant_id, '1.1.03.01', 'ITBIS Adelantado', 'activo', 4, true),
    (_tenant_id, '2', 'PASIVOS', 'pasivo', 1, false),
    (_tenant_id, '2.1', 'Pasivos Corrientes', 'pasivo', 2, false),
    (_tenant_id, '2.1.01', 'Cuentas por Pagar', 'pasivo', 3, false),
    (_tenant_id, '2.1.01.01', 'Proveedores', 'pasivo', 4, true),
    (_tenant_id, '2.1.02', 'Impuestos por Pagar', 'pasivo', 3, false),
    (_tenant_id, '2.1.02.01', 'ITBIS por Pagar', 'pasivo', 4, true),
    (_tenant_id, '2.1.02.02', 'ISR Retenido por Pagar', 'pasivo', 4, true),
    (_tenant_id, '3', 'CAPITAL', 'capital', 1, false),
    (_tenant_id, '3.1', 'Capital Social', 'capital', 2, true),
    (_tenant_id, '4', 'INGRESOS', 'ingreso', 1, false),
    (_tenant_id, '4.1', 'Ingresos Operacionales', 'ingreso', 2, false),
    (_tenant_id, '4.1.01', 'Ingresos por Ventas', 'ingreso', 3, true),
    (_tenant_id, '4.1.02', 'Ingresos por Servicios', 'ingreso', 3, true),
    (_tenant_id, '5', 'COSTOS', 'costo', 1, false),
    (_tenant_id, '5.1', 'Costo de Ventas', 'costo', 2, true),
    (_tenant_id, '6', 'GASTOS', 'gasto', 1, false),
    (_tenant_id, '6.1', 'Gastos Operacionales', 'gasto', 2, false),
    (_tenant_id, '6.1.01', 'Gastos Generales', 'gasto', 3, true);

  PERFORM public.seed_nomina_defaults(_tenant_id);
END $$;


--
-- Name: siguiente_ncf_libre(uuid, public.tipo_ncf); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.siguiente_ncf_libre(_tenant uuid, _tipo public.tipo_ncf) RETURNS text
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE _next bigint; _prefijo text; _ncf text; _i int := 0;
BEGIN
  LOOP
    _i := _i + 1;
    IF _i > 10000 THEN RAISE EXCEPTION 'No se pudo asignar un NCF libre'; END IF;
    UPDATE public.ncf_secuencias SET secuencia_actual = secuencia_actual + 1
      WHERE tenant_id = _tenant AND tipo = _tipo AND activo = true
      RETURNING secuencia_actual, prefijo INTO _next, _prefijo;
    IF _next IS NULL THEN RAISE EXCEPTION 'Secuencia NCF no configurada para %', _tipo; END IF;
    _ncf := _prefijo || lpad(_next::text, 8, '0');
    IF NOT EXISTS (SELECT 1 FROM public.facturas f WHERE f.tenant_id = _tenant AND f.ncf = _ncf) THEN
      RETURN _ncf;
    END IF;
  END LOOP;
END;
$$;


--
-- Name: touch_updated_at(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.touch_updated_at() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'public'
    AS $$
BEGIN NEW.updated_at = now(); RETURN NEW; END $$;


--
-- Name: verify_api_key(text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.verify_api_key(_token text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'extensions'
    AS $$
DECLARE
  _hash text;
  _tenant uuid;
BEGIN
  IF _token IS NULL OR length(_token) < 20 THEN RETURN NULL; END IF;
  _hash := encode(extensions.digest(_token, 'sha256'), 'hex');
  SELECT tenant_id INTO _tenant
    FROM public.api_keys
    WHERE key_hash = _hash AND revoked_at IS NULL
    LIMIT 1;
  IF _tenant IS NOT NULL THEN
    UPDATE public.api_keys SET last_used_at = now() WHERE key_hash = _hash;
  END IF;
  RETURN _tenant;
END $$;


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: api_keys; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.api_keys (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    name text NOT NULL,
    key_prefix text NOT NULL,
    key_hash text NOT NULL,
    last_used_at timestamp with time zone,
    revoked_at timestamp with time zone,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: asiento_lineas; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.asiento_lineas (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    asiento_id uuid NOT NULL,
    cuenta_id uuid NOT NULL,
    debito numeric(14,2) DEFAULT 0 NOT NULL,
    credito numeric(14,2) DEFAULT 0 NOT NULL,
    descripcion text
);


--
-- Name: asientos_contables; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.asientos_contables (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    numero bigint NOT NULL,
    fecha date DEFAULT CURRENT_DATE NOT NULL,
    concepto text NOT NULL,
    origen text,
    origen_id uuid,
    total_debito numeric(14,2) DEFAULT 0 NOT NULL,
    total_credito numeric(14,2) DEFAULT 0 NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: asientos_contables_numero_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.asientos_contables_numero_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: asientos_contables_numero_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.asientos_contables_numero_seq OWNED BY public.asientos_contables.numero;


--
-- Name: ausencias; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ausencias (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    empleado_id uuid NOT NULL,
    tipo public.tipo_ausencia NOT NULL,
    fecha_inicio date NOT NULL,
    fecha_fin date NOT NULL,
    dias numeric(6,2) NOT NULL,
    con_goce boolean DEFAULT true NOT NULL,
    notas text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    created_by uuid
);


--
-- Name: bancos; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.bancos (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    nombre text NOT NULL,
    activo boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: cargos; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cargos (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    nombre text NOT NULL,
    activo boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: clientes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.clientes (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    tipo_documento public.tipo_documento DEFAULT 'rnc_empresa'::public.tipo_documento NOT NULL,
    documento text NOT NULL,
    razon_social text NOT NULL,
    nombre_comercial text,
    direccion text,
    telefono text,
    email text,
    activo boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    provincia text,
    telefono_secundario text
);


--
-- Name: COLUMN clientes.telefono_secundario; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.clientes.telefono_secundario IS 'Número de contacto secundario (celular) del cliente';


--
-- Name: cobros; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cobros (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    factura_id uuid NOT NULL,
    fecha date DEFAULT CURRENT_DATE NOT NULL,
    monto numeric(14,2) NOT NULL,
    metodo text,
    asiento_id uuid,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    banco_id uuid,
    nota text,
    estado public.estado_cobro DEFAULT 'activo'::public.estado_cobro NOT NULL,
    motivo_estado text,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_by uuid
);


--
-- Name: conduce_lineas; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.conduce_lineas (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    conduce_id uuid NOT NULL,
    descripcion text NOT NULL,
    cantidad numeric(14,3) DEFAULT 1 NOT NULL,
    unidad text DEFAULT 'und'::text NOT NULL,
    producto_id uuid,
    CONSTRAINT conduce_lineas_cantidad_check CHECK ((cantidad > (0)::numeric))
);


--
-- Name: conduces; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.conduces (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    numero text NOT NULL,
    cliente_id uuid NOT NULL,
    factura_id uuid,
    fecha date DEFAULT CURRENT_DATE NOT NULL,
    direccion_entrega text,
    transportista text,
    vehiculo text,
    notas text,
    estado public.estado_conduce DEFAULT 'borrador'::public.estado_conduce NOT NULL,
    recibido_por text,
    fecha_entrega date,
    motivo_anulacion text,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: cotizacion_lineas; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cotizacion_lineas (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    cotizacion_id uuid NOT NULL,
    descripcion text NOT NULL,
    cantidad numeric DEFAULT 1 NOT NULL,
    precio numeric DEFAULT 0 NOT NULL,
    tasa_itbis numeric DEFAULT 18 NOT NULL,
    subtotal numeric(14,2) DEFAULT 0 NOT NULL,
    itbis numeric(14,2) DEFAULT 0 NOT NULL,
    total numeric(14,2) DEFAULT 0 NOT NULL,
    producto_id uuid
);


--
-- Name: cotizaciones; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cotizaciones (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    numero text NOT NULL,
    cliente_id uuid NOT NULL,
    fecha date DEFAULT CURRENT_DATE NOT NULL,
    validez_dias integer DEFAULT 30 NOT NULL,
    estado public.estado_cotizacion DEFAULT 'borrador'::public.estado_cotizacion NOT NULL,
    notas text,
    subtotal numeric(14,2) DEFAULT 0 NOT NULL,
    tipo_descuento public.tipo_descuento DEFAULT 'monto'::public.tipo_descuento NOT NULL,
    descuento_valor numeric(14,2) DEFAULT 0 NOT NULL,
    descuento numeric(14,2) DEFAULT 0 NOT NULL,
    itbis numeric(14,2) DEFAULT 0 NOT NULL,
    total numeric(14,2) DEFAULT 0 NOT NULL,
    factura_id uuid,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: cuentas_contables; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cuentas_contables (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    codigo text NOT NULL,
    nombre text NOT NULL,
    tipo public.tipo_cuenta NOT NULL,
    nivel integer DEFAULT 1 NOT NULL,
    parent_id uuid,
    activo boolean DEFAULT true NOT NULL,
    es_movimiento boolean DEFAULT false NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: departamentos; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.departamentos (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    nombre text NOT NULL,
    activo boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: email_send_log; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.email_send_log (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    message_id text,
    template_name text NOT NULL,
    recipient_email text NOT NULL,
    status text NOT NULL,
    error_message text,
    metadata jsonb,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT email_send_log_status_check CHECK ((status = ANY (ARRAY['pending'::text, 'sent'::text, 'suppressed'::text, 'failed'::text, 'bounced'::text, 'complained'::text, 'dlq'::text])))
);


--
-- Name: email_send_state; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.email_send_state (
    id integer DEFAULT 1 NOT NULL,
    retry_after_until timestamp with time zone,
    batch_size integer DEFAULT 10 NOT NULL,
    send_delay_ms integer DEFAULT 200 NOT NULL,
    auth_email_ttl_minutes integer DEFAULT 15 NOT NULL,
    transactional_email_ttl_minutes integer DEFAULT 60 NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT email_send_state_id_check CHECK ((id = 1))
);


--
-- Name: email_unsubscribe_tokens; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.email_unsubscribe_tokens (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    token text NOT NULL,
    email text NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    used_at timestamp with time zone
);


--
-- Name: empleados; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.empleados (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    codigo text,
    nombres text NOT NULL,
    apellidos text NOT NULL,
    cedula text NOT NULL,
    fecha_nacimiento date,
    sexo text,
    estado_civil text,
    direccion text,
    telefono text,
    email text,
    banco text,
    cuenta_bancaria text,
    tipo_cuenta text,
    departamento_id uuid,
    cargo_id uuid,
    tipo_contrato public.tipo_contrato DEFAULT 'indefinido'::public.tipo_contrato NOT NULL,
    forma_pago public.forma_pago_empleado DEFAULT 'mensual'::public.forma_pago_empleado NOT NULL,
    salario_base numeric(14,2) DEFAULT 0 NOT NULL,
    fecha_ingreso date DEFAULT CURRENT_DATE NOT NULL,
    fecha_salida date,
    motivo_salida public.motivo_terminacion,
    dependientes integer DEFAULT 0 NOT NULL,
    estado public.estado_empleado DEFAULT 'activo'::public.estado_empleado NOT NULL,
    notas text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: factura_cuotas; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.factura_cuotas (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    factura_id uuid NOT NULL,
    numero_cuota integer NOT NULL,
    fecha_vencimiento date NOT NULL,
    monto numeric(14,2) NOT NULL,
    monto_pagado numeric(14,2) DEFAULT 0 NOT NULL,
    estado public.estado_cuota DEFAULT 'pendiente'::public.estado_cuota NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    recordatorio_enviado_at timestamp with time zone,
    mora_notificado_at timestamp with time zone
);


--
-- Name: factura_lineas; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.factura_lineas (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    factura_id uuid NOT NULL,
    descripcion text NOT NULL,
    cantidad numeric(14,3) DEFAULT 1 NOT NULL,
    precio numeric(14,2) DEFAULT 0 NOT NULL,
    tasa_itbis numeric(5,2) DEFAULT 18 NOT NULL,
    subtotal numeric(14,2) DEFAULT 0 NOT NULL,
    itbis numeric(14,2) DEFAULT 0 NOT NULL,
    total numeric(14,2) DEFAULT 0 NOT NULL,
    producto_id uuid
);


--
-- Name: factura_recurrente_lineas; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.factura_recurrente_lineas (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    recurrente_id uuid NOT NULL,
    descripcion text NOT NULL,
    cantidad numeric DEFAULT 1 NOT NULL,
    precio numeric DEFAULT 0 NOT NULL,
    tasa_itbis numeric DEFAULT 18 NOT NULL
);


--
-- Name: facturas; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.facturas (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    cliente_id uuid NOT NULL,
    tipo_ncf public.tipo_ncf NOT NULL,
    ncf text NOT NULL,
    fecha date DEFAULT CURRENT_DATE NOT NULL,
    fecha_vencimiento date,
    condicion_pago public.condicion_pago DEFAULT 'contado'::public.condicion_pago NOT NULL,
    subtotal numeric(14,2) DEFAULT 0 NOT NULL,
    descuento numeric(14,2) DEFAULT 0 NOT NULL,
    itbis numeric(14,2) DEFAULT 0 NOT NULL,
    total numeric(14,2) DEFAULT 0 NOT NULL,
    monto_pagado numeric(14,2) DEFAULT 0 NOT NULL,
    estado public.estado_factura DEFAULT 'pendiente'::public.estado_factura NOT NULL,
    asiento_id uuid,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    tipo_descuento public.tipo_descuento DEFAULT 'monto'::public.tipo_descuento NOT NULL,
    descuento_valor numeric(14,2) DEFAULT 0 NOT NULL,
    motivo_estado text
);


--
-- Name: facturas_recurrentes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.facturas_recurrentes (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    nombre text NOT NULL,
    cliente_id uuid NOT NULL,
    tipo_ncf public.tipo_ncf DEFAULT 'B02'::public.tipo_ncf NOT NULL,
    condicion_pago public.condicion_pago DEFAULT 'contado'::public.condicion_pago NOT NULL,
    frecuencia public.frecuencia_recurrencia DEFAULT 'mensual'::public.frecuencia_recurrencia NOT NULL,
    dia_emision integer DEFAULT 1 NOT NULL,
    fecha_inicio date DEFAULT CURRENT_DATE NOT NULL,
    fecha_fin date,
    proxima_emision date DEFAULT CURRENT_DATE NOT NULL,
    tipo_descuento public.tipo_descuento DEFAULT 'monto'::public.tipo_descuento NOT NULL,
    descuento_valor numeric(14,2) DEFAULT 0 NOT NULL,
    activo boolean DEFAULT true NOT NULL,
    num_cuotas integer DEFAULT 1 NOT NULL,
    notas text,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: gastos; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.gastos (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    fecha date DEFAULT CURRENT_DATE NOT NULL,
    proveedor_id uuid NOT NULL,
    ncf text,
    tipo_ncf_compra public.tipo_ncf_compra DEFAULT 'B01'::public.tipo_ncf_compra NOT NULL,
    categoria public.categoria_gasto_606 DEFAULT '05_operacionales'::public.categoria_gasto_606 NOT NULL,
    concepto text NOT NULL,
    cuenta_gasto_id uuid NOT NULL,
    condicion_pago public.condicion_pago DEFAULT 'contado'::public.condicion_pago NOT NULL,
    fecha_vencimiento date,
    subtotal numeric DEFAULT 0 NOT NULL,
    itbis numeric DEFAULT 0 NOT NULL,
    itbis_retenido numeric DEFAULT 0 NOT NULL,
    isr_retenido numeric DEFAULT 0 NOT NULL,
    total numeric DEFAULT 0 NOT NULL,
    monto_pagado numeric DEFAULT 0 NOT NULL,
    estado public.estado_gasto DEFAULT 'pendiente'::public.estado_gasto NOT NULL,
    cuenta_pago_id uuid,
    asiento_id uuid,
    notas text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    created_by uuid
);


--
-- Name: isr_escalas; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.isr_escalas (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    anio integer NOT NULL,
    tramo integer NOT NULL,
    desde numeric(14,2) NOT NULL,
    hasta numeric(14,2),
    tasa numeric(6,4) NOT NULL,
    cuota_fija numeric(14,2) DEFAULT 0 NOT NULL
);


--
-- Name: logs_auditoria; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.logs_auditoria (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    user_id uuid,
    accion text NOT NULL,
    tabla_afectada text,
    registro_id uuid,
    detalles jsonb,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: movimientos_inventario; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.movimientos_inventario (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    producto_id uuid NOT NULL,
    tipo public.tipo_movimiento_inventario NOT NULL,
    cantidad numeric(14,3) NOT NULL,
    stock_anterior numeric(14,3) NOT NULL,
    stock_nuevo numeric(14,3) NOT NULL,
    motivo text,
    factura_id uuid,
    fecha date DEFAULT CURRENT_DATE NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    created_by uuid
);


--
-- Name: ncf_secuencias; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ncf_secuencias (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    tipo public.tipo_ncf NOT NULL,
    prefijo text NOT NULL,
    secuencia_actual bigint DEFAULT 0 NOT NULL,
    secuencia_hasta bigint DEFAULT 99999999 NOT NULL,
    activo boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    fecha_vencimiento date
);


--
-- Name: nomina_conceptos; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.nomina_conceptos (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    detalle_id uuid NOT NULL,
    tipo public.tipo_concepto_nomina NOT NULL,
    concepto text NOT NULL,
    monto numeric(14,2) DEFAULT 0 NOT NULL,
    afecta_tss boolean DEFAULT true NOT NULL,
    afecta_isr boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: nomina_detalle; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.nomina_detalle (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    nomina_id uuid NOT NULL,
    empleado_id uuid NOT NULL,
    salario_base numeric(14,2) DEFAULT 0 NOT NULL,
    total_ingresos numeric(14,2) DEFAULT 0 NOT NULL,
    sfs numeric(14,2) DEFAULT 0 NOT NULL,
    afp numeric(14,2) DEFAULT 0 NOT NULL,
    isr numeric(14,2) DEFAULT 0 NOT NULL,
    otras_deducciones numeric(14,2) DEFAULT 0 NOT NULL,
    total_deducciones numeric(14,2) DEFAULT 0 NOT NULL,
    neto_pagar numeric(14,2) DEFAULT 0 NOT NULL,
    sfs_patronal numeric(14,2) DEFAULT 0 NOT NULL,
    afp_patronal numeric(14,2) DEFAULT 0 NOT NULL,
    srl_patronal numeric(14,2) DEFAULT 0 NOT NULL,
    infotep_patronal numeric(14,2) DEFAULT 0 NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: nominas; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.nominas (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    nombre text NOT NULL,
    forma_pago public.forma_pago_empleado DEFAULT 'mensual'::public.forma_pago_empleado NOT NULL,
    periodo_inicio date NOT NULL,
    periodo_fin date NOT NULL,
    fecha_pago date DEFAULT CURRENT_DATE NOT NULL,
    estado public.estado_nomina DEFAULT 'borrador'::public.estado_nomina NOT NULL,
    total_ingresos numeric(14,2) DEFAULT 0 NOT NULL,
    total_deducciones numeric(14,2) DEFAULT 0 NOT NULL,
    total_neto numeric(14,2) DEFAULT 0 NOT NULL,
    total_aportes_patronales numeric(14,2) DEFAULT 0 NOT NULL,
    asiento_id uuid,
    asiento_pago_id uuid,
    notas text,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    tipo public.tipo_nomina DEFAULT 'regular'::public.tipo_nomina NOT NULL
);


--
-- Name: pagos_gasto; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.pagos_gasto (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    gasto_id uuid NOT NULL,
    fecha date DEFAULT CURRENT_DATE NOT NULL,
    monto numeric NOT NULL,
    cuenta_pago_id uuid NOT NULL,
    metodo text,
    asiento_id uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    created_by uuid
);


--
-- Name: prestamos_empleado; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.prestamos_empleado (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    empleado_id uuid NOT NULL,
    fecha_inicio date DEFAULT CURRENT_DATE NOT NULL,
    monto_original numeric(14,2) NOT NULL,
    saldo numeric(14,2) NOT NULL,
    cuota numeric(14,2) NOT NULL,
    descontar_en_nomina boolean DEFAULT true NOT NULL,
    estado public.estado_prestamo DEFAULT 'activo'::public.estado_prestamo NOT NULL,
    notas text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    created_by uuid
);


--
-- Name: productos; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.productos (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    codigo text,
    nombre text NOT NULL,
    descripcion text,
    precio numeric DEFAULT 0 NOT NULL,
    tasa_itbis numeric DEFAULT 18 NOT NULL,
    unidad text DEFAULT 'unidad'::text NOT NULL,
    activo boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    stock numeric(14,3) DEFAULT 0 NOT NULL,
    controla_inventario boolean DEFAULT true NOT NULL,
    stock_minimo numeric(14,3) DEFAULT 0 NOT NULL
);


--
-- Name: profiles; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.profiles (
    id uuid NOT NULL,
    tenant_id uuid NOT NULL,
    nombre text NOT NULL,
    email text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    debe_cambiar_password boolean DEFAULT false NOT NULL
);


--
-- Name: proveedores; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.proveedores (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    tipo_documento public.tipo_documento DEFAULT 'rnc_empresa'::public.tipo_documento NOT NULL,
    documento text NOT NULL,
    razon_social text NOT NULL,
    nombre_comercial text,
    direccion text,
    telefono text,
    email text,
    activo boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: suppressed_emails; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.suppressed_emails (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    email text NOT NULL,
    reason text NOT NULL,
    metadata jsonb,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT suppressed_emails_reason_check CHECK ((reason = ANY (ARRAY['unsubscribe'::text, 'bounce'::text, 'complaint'::text])))
);


--
-- Name: suscripciones; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.suscripciones (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    plan public.plan_codigo NOT NULL,
    incluye_nomina boolean DEFAULT false NOT NULL,
    estado public.estado_suscripcion DEFAULT 'pendiente'::public.estado_suscripcion NOT NULL,
    precio_plan numeric DEFAULT 0 NOT NULL,
    precio_nomina numeric DEFAULT 0 NOT NULL,
    precio_total numeric DEFAULT 0 NOT NULL,
    limite_facturacion_mensual numeric DEFAULT 0 NOT NULL,
    fecha_solicitud date DEFAULT CURRENT_DATE NOT NULL,
    fecha_inicio date,
    fecha_termino date,
    metodo_pago text DEFAULT 'transferencia_bancaria'::text NOT NULL,
    referencia_pago text,
    notas_admin text,
    activado_por uuid,
    activado_at timestamp with time zone,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    nomina_estado public.estado_modulo_nomina DEFAULT 'no_solicitado'::public.estado_modulo_nomina NOT NULL,
    nomina_fecha_inicio date,
    nomina_fecha_termino date,
    nomina_activado_at timestamp with time zone,
    nomina_activado_por uuid
);


--
-- Name: tenant_certificados_digitales; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.tenant_certificados_digitales (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    titular_nombre text NOT NULL,
    titular_documento text,
    entidad_certificadora text,
    storage_path text NOT NULL,
    passphrase_cifrada text NOT NULL,
    passphrase_iv text NOT NULL,
    valido_desde date,
    valido_hasta date NOT NULL,
    activo boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    created_by uuid
);


--
-- Name: tenants; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.tenants (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    rnc text,
    razon_social text NOT NULL,
    nombre_comercial text,
    regimen_fiscal public.regimen_fiscal DEFAULT 'ordinario'::public.regimen_fiscal NOT NULL,
    direccion text,
    telefono text,
    itbis_tasa_principal numeric(5,2) DEFAULT 18 NOT NULL,
    itbis_tasa_reducida numeric(5,2) DEFAULT 16 NOT NULL,
    retencion_isr_servicios numeric(5,2) DEFAULT 10 NOT NULL,
    retencion_isr_alquileres numeric(5,2) DEFAULT 10 NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    logo_url text,
    firma_url text,
    dias_aviso_cuota integer DEFAULT 5 NOT NULL,
    recordatorios_cuotas_activos boolean DEFAULT true NOT NULL,
    email_registro text,
    origen text
);


--
-- Name: terminaciones; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.terminaciones (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    empleado_id uuid NOT NULL,
    fecha_salida date NOT NULL,
    motivo public.motivo_terminacion NOT NULL,
    anos_servicio numeric(6,3) NOT NULL,
    salario_promedio numeric(14,2) NOT NULL,
    preaviso_dias integer DEFAULT 0 NOT NULL,
    preaviso_monto numeric(14,2) DEFAULT 0 NOT NULL,
    cesantia_dias integer DEFAULT 0 NOT NULL,
    cesantia_monto numeric(14,2) DEFAULT 0 NOT NULL,
    vacaciones_monto numeric(14,2) DEFAULT 0 NOT NULL,
    regalia_monto numeric(14,2) DEFAULT 0 NOT NULL,
    otros numeric(14,2) DEFAULT 0 NOT NULL,
    total numeric(14,2) DEFAULT 0 NOT NULL,
    notas text,
    asiento_id uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    created_by uuid
);


--
-- Name: tss_tasas; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.tss_tasas (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    vigente_desde date DEFAULT CURRENT_DATE NOT NULL,
    sfs_empleado numeric(6,4) DEFAULT 3.0400 NOT NULL,
    sfs_empleador numeric(6,4) DEFAULT 7.0900 NOT NULL,
    afp_empleado numeric(6,4) DEFAULT 2.8700 NOT NULL,
    afp_empleador numeric(6,4) DEFAULT 7.1000 NOT NULL,
    srl_empleador numeric(6,4) DEFAULT 1.1000 NOT NULL,
    infotep_empleador numeric(6,4) DEFAULT 1.0000 NOT NULL,
    salario_minimo_cotizable numeric(14,2) DEFAULT 15000.00 NOT NULL,
    tope_sfs numeric(14,2) DEFAULT 234680.00 NOT NULL,
    tope_afp numeric(14,2) DEFAULT 422424.00 NOT NULL,
    activo boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: user_roles; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.user_roles (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    tenant_id uuid NOT NULL,
    role public.app_role NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: v_cuentas_por_cobrar; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.v_cuentas_por_cobrar WITH (security_invoker='true') AS
 SELECT f.id AS factura_id,
    f.tenant_id,
    f.cliente_id,
    c.razon_social AS cliente_nombre,
    c.email AS cliente_email,
    f.ncf,
    f.fecha,
    f.total,
    f.monto_pagado,
    GREATEST((0)::numeric, (f.total - f.monto_pagado)) AS saldo_pendiente,
    f.estado AS estado_factura,
    f.condicion_pago,
    COALESCE(prox.proxima_fecha_vencimiento, f.fecha_vencimiento) AS proxima_fecha_vencimiento,
        CASE
            WHEN (f.estado = ANY (ARRAY['anulada'::public.estado_factura, 'cerrada'::public.estado_factura])) THEN 0
            WHEN (COALESCE(prox.proxima_fecha_vencimiento, f.fecha_vencimiento) IS NULL) THEN 0
            ELSE GREATEST(0, (CURRENT_DATE - COALESCE(prox.proxima_fecha_vencimiento, f.fecha_vencimiento)))
        END AS dias_mora,
        CASE
            WHEN (f.estado = ANY (ARRAY['anulada'::public.estado_factura, 'cerrada'::public.estado_factura])) THEN 'anulado'::text
            WHEN ((f.estado = 'pagada'::public.estado_factura) OR ((f.total - f.monto_pagado) <= 0.005)) THEN 'saldado'::text
            WHEN ((COALESCE(prox.proxima_fecha_vencimiento, f.fecha_vencimiento) IS NOT NULL) AND (COALESCE(prox.proxima_fecha_vencimiento, f.fecha_vencimiento) < CURRENT_DATE)) THEN 'en_mora'::text
            ELSE 'al_dia'::text
        END AS estado_cobro
   FROM ((public.facturas f
     JOIN public.clientes c ON ((c.id = f.cliente_id)))
     LEFT JOIN LATERAL ( SELECT min(fc.fecha_vencimiento) AS proxima_fecha_vencimiento
           FROM public.factura_cuotas fc
          WHERE ((fc.factura_id = f.id) AND (fc.monto_pagado < fc.monto))) prox ON (true))
  WHERE (f.condicion_pago = 'credito'::public.condicion_pago);


--
-- Name: webhook_deliveries; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.webhook_deliveries (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    endpoint_id uuid NOT NULL,
    tenant_id uuid NOT NULL,
    event_type text NOT NULL,
    payload jsonb NOT NULL,
    status_code integer,
    response_body text,
    attempt integer DEFAULT 0 NOT NULL,
    next_retry_at timestamp with time zone DEFAULT now() NOT NULL,
    delivered_at timestamp with time zone,
    last_error text,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: webhook_endpoints; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.webhook_endpoints (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    url text NOT NULL,
    secret text NOT NULL,
    events text[] DEFAULT '{}'::text[] NOT NULL,
    active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: asientos_contables numero; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asientos_contables ALTER COLUMN numero SET DEFAULT nextval('public.asientos_contables_numero_seq'::regclass);


--
-- Name: api_keys api_keys_key_hash_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.api_keys
    ADD CONSTRAINT api_keys_key_hash_key UNIQUE (key_hash);


--
-- Name: api_keys api_keys_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.api_keys
    ADD CONSTRAINT api_keys_pkey PRIMARY KEY (id);


--
-- Name: asiento_lineas asiento_lineas_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asiento_lineas
    ADD CONSTRAINT asiento_lineas_pkey PRIMARY KEY (id);


--
-- Name: asientos_contables asientos_contables_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asientos_contables
    ADD CONSTRAINT asientos_contables_pkey PRIMARY KEY (id);


--
-- Name: ausencias ausencias_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ausencias
    ADD CONSTRAINT ausencias_pkey PRIMARY KEY (id);


--
-- Name: bancos bancos_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bancos
    ADD CONSTRAINT bancos_pkey PRIMARY KEY (id);


--
-- Name: cargos cargos_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cargos
    ADD CONSTRAINT cargos_pkey PRIMARY KEY (id);


--
-- Name: clientes clientes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.clientes
    ADD CONSTRAINT clientes_pkey PRIMARY KEY (id);


--
-- Name: clientes clientes_tenant_id_documento_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.clientes
    ADD CONSTRAINT clientes_tenant_id_documento_key UNIQUE (tenant_id, documento);


--
-- Name: cobros cobros_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cobros
    ADD CONSTRAINT cobros_pkey PRIMARY KEY (id);


--
-- Name: conduce_lineas conduce_lineas_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.conduce_lineas
    ADD CONSTRAINT conduce_lineas_pkey PRIMARY KEY (id);


--
-- Name: conduces conduces_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.conduces
    ADD CONSTRAINT conduces_pkey PRIMARY KEY (id);


--
-- Name: conduces conduces_tenant_id_numero_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.conduces
    ADD CONSTRAINT conduces_tenant_id_numero_key UNIQUE (tenant_id, numero);


--
-- Name: cotizacion_lineas cotizacion_lineas_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cotizacion_lineas
    ADD CONSTRAINT cotizacion_lineas_pkey PRIMARY KEY (id);


--
-- Name: cotizaciones cotizaciones_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cotizaciones
    ADD CONSTRAINT cotizaciones_pkey PRIMARY KEY (id);


--
-- Name: cuentas_contables cuentas_contables_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cuentas_contables
    ADD CONSTRAINT cuentas_contables_pkey PRIMARY KEY (id);


--
-- Name: cuentas_contables cuentas_contables_tenant_id_codigo_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cuentas_contables
    ADD CONSTRAINT cuentas_contables_tenant_id_codigo_key UNIQUE (tenant_id, codigo);


--
-- Name: departamentos departamentos_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.departamentos
    ADD CONSTRAINT departamentos_pkey PRIMARY KEY (id);


--
-- Name: email_send_log email_send_log_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.email_send_log
    ADD CONSTRAINT email_send_log_pkey PRIMARY KEY (id);


--
-- Name: email_send_state email_send_state_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.email_send_state
    ADD CONSTRAINT email_send_state_pkey PRIMARY KEY (id);


--
-- Name: email_unsubscribe_tokens email_unsubscribe_tokens_email_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.email_unsubscribe_tokens
    ADD CONSTRAINT email_unsubscribe_tokens_email_key UNIQUE (email);


--
-- Name: email_unsubscribe_tokens email_unsubscribe_tokens_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.email_unsubscribe_tokens
    ADD CONSTRAINT email_unsubscribe_tokens_pkey PRIMARY KEY (id);


--
-- Name: email_unsubscribe_tokens email_unsubscribe_tokens_token_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.email_unsubscribe_tokens
    ADD CONSTRAINT email_unsubscribe_tokens_token_key UNIQUE (token);


--
-- Name: empleados empleados_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.empleados
    ADD CONSTRAINT empleados_pkey PRIMARY KEY (id);


--
-- Name: factura_cuotas factura_cuotas_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.factura_cuotas
    ADD CONSTRAINT factura_cuotas_pkey PRIMARY KEY (id);


--
-- Name: factura_lineas factura_lineas_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.factura_lineas
    ADD CONSTRAINT factura_lineas_pkey PRIMARY KEY (id);


--
-- Name: factura_recurrente_lineas factura_recurrente_lineas_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.factura_recurrente_lineas
    ADD CONSTRAINT factura_recurrente_lineas_pkey PRIMARY KEY (id);


--
-- Name: facturas facturas_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.facturas
    ADD CONSTRAINT facturas_pkey PRIMARY KEY (id);


--
-- Name: facturas_recurrentes facturas_recurrentes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.facturas_recurrentes
    ADD CONSTRAINT facturas_recurrentes_pkey PRIMARY KEY (id);


--
-- Name: facturas facturas_tenant_id_ncf_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.facturas
    ADD CONSTRAINT facturas_tenant_id_ncf_key UNIQUE (tenant_id, ncf);


--
-- Name: gastos gastos_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.gastos
    ADD CONSTRAINT gastos_pkey PRIMARY KEY (id);


--
-- Name: isr_escalas isr_escalas_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.isr_escalas
    ADD CONSTRAINT isr_escalas_pkey PRIMARY KEY (id);


--
-- Name: isr_escalas isr_escalas_tenant_id_anio_tramo_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.isr_escalas
    ADD CONSTRAINT isr_escalas_tenant_id_anio_tramo_key UNIQUE (tenant_id, anio, tramo);


--
-- Name: logs_auditoria logs_auditoria_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.logs_auditoria
    ADD CONSTRAINT logs_auditoria_pkey PRIMARY KEY (id);


--
-- Name: movimientos_inventario movimientos_inventario_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.movimientos_inventario
    ADD CONSTRAINT movimientos_inventario_pkey PRIMARY KEY (id);


--
-- Name: ncf_secuencias ncf_secuencias_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ncf_secuencias
    ADD CONSTRAINT ncf_secuencias_pkey PRIMARY KEY (id);


--
-- Name: ncf_secuencias ncf_secuencias_tenant_id_tipo_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ncf_secuencias
    ADD CONSTRAINT ncf_secuencias_tenant_id_tipo_key UNIQUE (tenant_id, tipo);


--
-- Name: nomina_conceptos nomina_conceptos_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.nomina_conceptos
    ADD CONSTRAINT nomina_conceptos_pkey PRIMARY KEY (id);


--
-- Name: nomina_detalle nomina_detalle_nomina_id_empleado_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.nomina_detalle
    ADD CONSTRAINT nomina_detalle_nomina_id_empleado_id_key UNIQUE (nomina_id, empleado_id);


--
-- Name: nomina_detalle nomina_detalle_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.nomina_detalle
    ADD CONSTRAINT nomina_detalle_pkey PRIMARY KEY (id);


--
-- Name: nominas nominas_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.nominas
    ADD CONSTRAINT nominas_pkey PRIMARY KEY (id);


--
-- Name: pagos_gasto pagos_gasto_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pagos_gasto
    ADD CONSTRAINT pagos_gasto_pkey PRIMARY KEY (id);


--
-- Name: prestamos_empleado prestamos_empleado_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.prestamos_empleado
    ADD CONSTRAINT prestamos_empleado_pkey PRIMARY KEY (id);


--
-- Name: productos productos_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.productos
    ADD CONSTRAINT productos_pkey PRIMARY KEY (id);


--
-- Name: profiles profiles_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.profiles
    ADD CONSTRAINT profiles_pkey PRIMARY KEY (id);


--
-- Name: proveedores proveedores_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.proveedores
    ADD CONSTRAINT proveedores_pkey PRIMARY KEY (id);


--
-- Name: proveedores proveedores_tenant_id_documento_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.proveedores
    ADD CONSTRAINT proveedores_tenant_id_documento_key UNIQUE (tenant_id, documento);


--
-- Name: suppressed_emails suppressed_emails_email_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.suppressed_emails
    ADD CONSTRAINT suppressed_emails_email_key UNIQUE (email);


--
-- Name: suppressed_emails suppressed_emails_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.suppressed_emails
    ADD CONSTRAINT suppressed_emails_pkey PRIMARY KEY (id);


--
-- Name: suscripciones suscripciones_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.suscripciones
    ADD CONSTRAINT suscripciones_pkey PRIMARY KEY (id);


--
-- Name: tenant_certificados_digitales tenant_certificados_digitales_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tenant_certificados_digitales
    ADD CONSTRAINT tenant_certificados_digitales_pkey PRIMARY KEY (id);


--
-- Name: tenants tenants_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tenants
    ADD CONSTRAINT tenants_pkey PRIMARY KEY (id);


--
-- Name: terminaciones terminaciones_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.terminaciones
    ADD CONSTRAINT terminaciones_pkey PRIMARY KEY (id);


--
-- Name: tss_tasas tss_tasas_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tss_tasas
    ADD CONSTRAINT tss_tasas_pkey PRIMARY KEY (id);


--
-- Name: user_roles user_roles_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_roles
    ADD CONSTRAINT user_roles_pkey PRIMARY KEY (id);


--
-- Name: user_roles user_roles_user_id_tenant_id_role_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_roles
    ADD CONSTRAINT user_roles_user_id_tenant_id_role_key UNIQUE (user_id, tenant_id, role);


--
-- Name: webhook_deliveries webhook_deliveries_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.webhook_deliveries
    ADD CONSTRAINT webhook_deliveries_pkey PRIMARY KEY (id);


--
-- Name: webhook_endpoints webhook_endpoints_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.webhook_endpoints
    ADD CONSTRAINT webhook_endpoints_pkey PRIMARY KEY (id);


--
-- Name: conduce_lineas_conduce_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX conduce_lineas_conduce_idx ON public.conduce_lineas USING btree (conduce_id);


--
-- Name: conduces_factura_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX conduces_factura_idx ON public.conduces USING btree (factura_id);


--
-- Name: conduces_tenant_fecha_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX conduces_tenant_fecha_idx ON public.conduces USING btree (tenant_id, fecha DESC);


--
-- Name: idx_api_keys_hash; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_api_keys_hash ON public.api_keys USING btree (key_hash) WHERE (revoked_at IS NULL);


--
-- Name: idx_api_keys_tenant; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_api_keys_tenant ON public.api_keys USING btree (tenant_id);


--
-- Name: idx_bancos_tenant; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_bancos_tenant ON public.bancos USING btree (tenant_id);


--
-- Name: idx_email_send_log_created; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_email_send_log_created ON public.email_send_log USING btree (created_at DESC);


--
-- Name: idx_email_send_log_message; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_email_send_log_message ON public.email_send_log USING btree (message_id);


--
-- Name: idx_email_send_log_message_sent_unique; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_email_send_log_message_sent_unique ON public.email_send_log USING btree (message_id) WHERE (status = 'sent'::text);


--
-- Name: idx_email_send_log_recipient; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_email_send_log_recipient ON public.email_send_log USING btree (recipient_email);


--
-- Name: idx_empleados_tenant; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_empleados_tenant ON public.empleados USING btree (tenant_id);


--
-- Name: idx_gastos_tenant_fecha; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_gastos_tenant_fecha ON public.gastos USING btree (tenant_id, fecha DESC);


--
-- Name: idx_mov_inv_producto; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_mov_inv_producto ON public.movimientos_inventario USING btree (producto_id, created_at DESC);


--
-- Name: idx_suppressed_emails_email; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_suppressed_emails_email ON public.suppressed_emails USING btree (email);


--
-- Name: idx_susc_estado; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_susc_estado ON public.suscripciones USING btree (estado);


--
-- Name: idx_susc_tenant; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_susc_tenant ON public.suscripciones USING btree (tenant_id);


--
-- Name: idx_tenant_cert_activo_unico; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_tenant_cert_activo_unico ON public.tenant_certificados_digitales USING btree (tenant_id) WHERE activo;


--
-- Name: idx_unsubscribe_tokens_token; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_unsubscribe_tokens_token ON public.email_unsubscribe_tokens USING btree (token);


--
-- Name: idx_wh_deliv_pending; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_wh_deliv_pending ON public.webhook_deliveries USING btree (next_retry_at) WHERE ((delivered_at IS NULL) AND (attempt < 5));


--
-- Name: idx_wh_deliv_tenant; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_wh_deliv_tenant ON public.webhook_deliveries USING btree (tenant_id, created_at DESC);


--
-- Name: idx_wh_endpoints_tenant; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_wh_endpoints_tenant ON public.webhook_endpoints USING btree (tenant_id);


--
-- Name: productos_tenant_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX productos_tenant_idx ON public.productos USING btree (tenant_id);


--
-- Name: uq_empleados_tenant_cedula; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_empleados_tenant_cedula ON public.empleados USING btree (tenant_id, cedula);


--
-- Name: suscripciones susc_touch; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER susc_touch BEFORE UPDATE ON public.suscripciones FOR EACH ROW EXECUTE FUNCTION public.touch_updated_at();


--
-- Name: factura_lineas trg_descontar_stock_factura; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_descontar_stock_factura AFTER INSERT ON public.factura_lineas FOR EACH ROW EXECUTE FUNCTION public.fn_descontar_stock_factura();


--
-- Name: facturas trg_recalc_cuotas_factura; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_recalc_cuotas_factura AFTER UPDATE OF monto_pagado, total, estado ON public.facturas FOR EACH ROW WHEN (((old.monto_pagado IS DISTINCT FROM new.monto_pagado) OR (old.total IS DISTINCT FROM new.total) OR (old.estado IS DISTINCT FROM new.estado))) EXECUTE FUNCTION public.fn_recalc_cuotas_por_factura();


--
-- Name: factura_cuotas trg_recalc_cuotas_insert; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_recalc_cuotas_insert AFTER INSERT ON public.factura_cuotas REFERENCING NEW TABLE AS nuevas FOR EACH STATEMENT EXECUTE FUNCTION public.fn_recalc_cuotas_por_insert();


--
-- Name: clientes trg_wh_cliente_ins; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_wh_cliente_ins AFTER INSERT ON public.clientes FOR EACH ROW EXECUTE FUNCTION public.fn_wh_cliente();


--
-- Name: clientes trg_wh_cliente_upd; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_wh_cliente_upd AFTER UPDATE ON public.clientes FOR EACH ROW EXECUTE FUNCTION public.fn_wh_cliente();


--
-- Name: cobros trg_wh_cobro_ins; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_wh_cobro_ins AFTER INSERT ON public.cobros FOR EACH ROW EXECUTE FUNCTION public.fn_wh_cobro();


--
-- Name: cobros trg_wh_cobro_upd; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_wh_cobro_upd AFTER UPDATE ON public.cobros FOR EACH ROW WHEN (((old.estado IS DISTINCT FROM new.estado) OR (old.monto IS DISTINCT FROM new.monto) OR (old.fecha IS DISTINCT FROM new.fecha))) EXECUTE FUNCTION public.fn_wh_cobro();


--
-- Name: webhook_endpoints trg_wh_endpoints_updated; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_wh_endpoints_updated BEFORE UPDATE ON public.webhook_endpoints FOR EACH ROW EXECUTE FUNCTION public.touch_updated_at();


--
-- Name: facturas trg_wh_factura_ins; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_wh_factura_ins AFTER INSERT ON public.facturas FOR EACH ROW EXECUTE FUNCTION public.fn_wh_factura();


--
-- Name: facturas trg_wh_factura_upd; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_wh_factura_upd AFTER UPDATE ON public.facturas FOR EACH ROW EXECUTE FUNCTION public.fn_wh_factura();


--
-- Name: api_keys api_keys_created_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.api_keys
    ADD CONSTRAINT api_keys_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id);


--
-- Name: api_keys api_keys_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.api_keys
    ADD CONSTRAINT api_keys_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: asiento_lineas asiento_lineas_asiento_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asiento_lineas
    ADD CONSTRAINT asiento_lineas_asiento_id_fkey FOREIGN KEY (asiento_id) REFERENCES public.asientos_contables(id) ON DELETE CASCADE;


--
-- Name: asiento_lineas asiento_lineas_cuenta_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asiento_lineas
    ADD CONSTRAINT asiento_lineas_cuenta_id_fkey FOREIGN KEY (cuenta_id) REFERENCES public.cuentas_contables(id);


--
-- Name: asiento_lineas asiento_lineas_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asiento_lineas
    ADD CONSTRAINT asiento_lineas_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: asientos_contables asientos_contables_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asientos_contables
    ADD CONSTRAINT asientos_contables_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: clientes clientes_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.clientes
    ADD CONSTRAINT clientes_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: cobros cobros_asiento_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cobros
    ADD CONSTRAINT cobros_asiento_id_fkey FOREIGN KEY (asiento_id) REFERENCES public.asientos_contables(id) ON DELETE SET NULL;


--
-- Name: cobros cobros_banco_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cobros
    ADD CONSTRAINT cobros_banco_id_fkey FOREIGN KEY (banco_id) REFERENCES public.bancos(id);


--
-- Name: cobros cobros_created_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cobros
    ADD CONSTRAINT cobros_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id);


--
-- Name: cobros cobros_factura_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cobros
    ADD CONSTRAINT cobros_factura_id_fkey FOREIGN KEY (factura_id) REFERENCES public.facturas(id) ON DELETE CASCADE;


--
-- Name: cobros cobros_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cobros
    ADD CONSTRAINT cobros_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: conduce_lineas conduce_lineas_conduce_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.conduce_lineas
    ADD CONSTRAINT conduce_lineas_conduce_id_fkey FOREIGN KEY (conduce_id) REFERENCES public.conduces(id) ON DELETE CASCADE;


--
-- Name: conduce_lineas conduce_lineas_producto_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.conduce_lineas
    ADD CONSTRAINT conduce_lineas_producto_id_fkey FOREIGN KEY (producto_id) REFERENCES public.productos(id) ON DELETE SET NULL;


--
-- Name: conduce_lineas conduce_lineas_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.conduce_lineas
    ADD CONSTRAINT conduce_lineas_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: conduces conduces_cliente_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.conduces
    ADD CONSTRAINT conduces_cliente_id_fkey FOREIGN KEY (cliente_id) REFERENCES public.clientes(id);


--
-- Name: conduces conduces_factura_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.conduces
    ADD CONSTRAINT conduces_factura_id_fkey FOREIGN KEY (factura_id) REFERENCES public.facturas(id) ON DELETE SET NULL;


--
-- Name: conduces conduces_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.conduces
    ADD CONSTRAINT conduces_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: cotizacion_lineas cotizacion_lineas_cotizacion_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cotizacion_lineas
    ADD CONSTRAINT cotizacion_lineas_cotizacion_id_fkey FOREIGN KEY (cotizacion_id) REFERENCES public.cotizaciones(id) ON DELETE CASCADE;


--
-- Name: cotizaciones cotizaciones_cliente_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cotizaciones
    ADD CONSTRAINT cotizaciones_cliente_id_fkey FOREIGN KEY (cliente_id) REFERENCES public.clientes(id);


--
-- Name: cotizaciones cotizaciones_factura_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cotizaciones
    ADD CONSTRAINT cotizaciones_factura_id_fkey FOREIGN KEY (factura_id) REFERENCES public.facturas(id) ON DELETE SET NULL;


--
-- Name: cotizaciones cotizaciones_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cotizaciones
    ADD CONSTRAINT cotizaciones_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: cuentas_contables cuentas_contables_parent_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cuentas_contables
    ADD CONSTRAINT cuentas_contables_parent_id_fkey FOREIGN KEY (parent_id) REFERENCES public.cuentas_contables(id) ON DELETE SET NULL;


--
-- Name: cuentas_contables cuentas_contables_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cuentas_contables
    ADD CONSTRAINT cuentas_contables_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: empleados empleados_cargo_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.empleados
    ADD CONSTRAINT empleados_cargo_id_fkey FOREIGN KEY (cargo_id) REFERENCES public.cargos(id) ON DELETE SET NULL;


--
-- Name: empleados empleados_departamento_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.empleados
    ADD CONSTRAINT empleados_departamento_id_fkey FOREIGN KEY (departamento_id) REFERENCES public.departamentos(id) ON DELETE SET NULL;


--
-- Name: factura_cuotas factura_cuotas_factura_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.factura_cuotas
    ADD CONSTRAINT factura_cuotas_factura_id_fkey FOREIGN KEY (factura_id) REFERENCES public.facturas(id) ON DELETE CASCADE;


--
-- Name: factura_lineas factura_lineas_factura_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.factura_lineas
    ADD CONSTRAINT factura_lineas_factura_id_fkey FOREIGN KEY (factura_id) REFERENCES public.facturas(id) ON DELETE CASCADE;


--
-- Name: factura_lineas factura_lineas_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.factura_lineas
    ADD CONSTRAINT factura_lineas_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: factura_recurrente_lineas factura_recurrente_lineas_recurrente_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.factura_recurrente_lineas
    ADD CONSTRAINT factura_recurrente_lineas_recurrente_id_fkey FOREIGN KEY (recurrente_id) REFERENCES public.facturas_recurrentes(id) ON DELETE CASCADE;


--
-- Name: facturas facturas_asiento_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.facturas
    ADD CONSTRAINT facturas_asiento_id_fkey FOREIGN KEY (asiento_id) REFERENCES public.asientos_contables(id);


--
-- Name: facturas facturas_cliente_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.facturas
    ADD CONSTRAINT facturas_cliente_id_fkey FOREIGN KEY (cliente_id) REFERENCES public.clientes(id);


--
-- Name: facturas facturas_created_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.facturas
    ADD CONSTRAINT facturas_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id);


--
-- Name: facturas facturas_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.facturas
    ADD CONSTRAINT facturas_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: gastos gastos_cuenta_gasto_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.gastos
    ADD CONSTRAINT gastos_cuenta_gasto_id_fkey FOREIGN KEY (cuenta_gasto_id) REFERENCES public.cuentas_contables(id) NOT VALID;


--
-- Name: gastos gastos_proveedor_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.gastos
    ADD CONSTRAINT gastos_proveedor_id_fkey FOREIGN KEY (proveedor_id) REFERENCES public.proveedores(id) NOT VALID;


--
-- Name: logs_auditoria logs_auditoria_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.logs_auditoria
    ADD CONSTRAINT logs_auditoria_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: logs_auditoria logs_auditoria_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.logs_auditoria
    ADD CONSTRAINT logs_auditoria_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id);


--
-- Name: ncf_secuencias ncf_secuencias_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ncf_secuencias
    ADD CONSTRAINT ncf_secuencias_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: nomina_conceptos nomina_conceptos_detalle_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.nomina_conceptos
    ADD CONSTRAINT nomina_conceptos_detalle_id_fkey FOREIGN KEY (detalle_id) REFERENCES public.nomina_detalle(id) ON DELETE CASCADE;


--
-- Name: nomina_detalle nomina_detalle_empleado_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.nomina_detalle
    ADD CONSTRAINT nomina_detalle_empleado_id_fkey FOREIGN KEY (empleado_id) REFERENCES public.empleados(id);


--
-- Name: nomina_detalle nomina_detalle_nomina_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.nomina_detalle
    ADD CONSTRAINT nomina_detalle_nomina_id_fkey FOREIGN KEY (nomina_id) REFERENCES public.nominas(id) ON DELETE CASCADE;


--
-- Name: profiles profiles_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.profiles
    ADD CONSTRAINT profiles_id_fkey FOREIGN KEY (id) REFERENCES auth.users(id) ON DELETE CASCADE;


--
-- Name: profiles profiles_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.profiles
    ADD CONSTRAINT profiles_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: proveedores proveedores_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.proveedores
    ADD CONSTRAINT proveedores_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: tenant_certificados_digitales tenant_certificados_digitales_created_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tenant_certificados_digitales
    ADD CONSTRAINT tenant_certificados_digitales_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id);


--
-- Name: tenant_certificados_digitales tenant_certificados_digitales_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tenant_certificados_digitales
    ADD CONSTRAINT tenant_certificados_digitales_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: user_roles user_roles_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_roles
    ADD CONSTRAINT user_roles_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: user_roles user_roles_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_roles
    ADD CONSTRAINT user_roles_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;


--
-- Name: webhook_deliveries webhook_deliveries_endpoint_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.webhook_deliveries
    ADD CONSTRAINT webhook_deliveries_endpoint_id_fkey FOREIGN KEY (endpoint_id) REFERENCES public.webhook_endpoints(id) ON DELETE CASCADE;


--
-- Name: webhook_endpoints webhook_endpoints_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.webhook_endpoints
    ADD CONSTRAINT webhook_endpoints_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: email_send_log Service role can insert send log; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Service role can insert send log" ON public.email_send_log FOR INSERT WITH CHECK ((auth.role() = 'service_role'::text));


--
-- Name: suppressed_emails Service role can insert suppressed emails; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Service role can insert suppressed emails" ON public.suppressed_emails FOR INSERT WITH CHECK ((auth.role() = 'service_role'::text));


--
-- Name: email_unsubscribe_tokens Service role can insert tokens; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Service role can insert tokens" ON public.email_unsubscribe_tokens FOR INSERT WITH CHECK ((auth.role() = 'service_role'::text));


--
-- Name: email_send_state Service role can manage send state; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Service role can manage send state" ON public.email_send_state USING ((auth.role() = 'service_role'::text)) WITH CHECK ((auth.role() = 'service_role'::text));


--
-- Name: email_unsubscribe_tokens Service role can mark tokens as used; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Service role can mark tokens as used" ON public.email_unsubscribe_tokens FOR UPDATE USING ((auth.role() = 'service_role'::text)) WITH CHECK ((auth.role() = 'service_role'::text));


--
-- Name: email_send_log Service role can read send log; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Service role can read send log" ON public.email_send_log FOR SELECT USING ((auth.role() = 'service_role'::text));


--
-- Name: suppressed_emails Service role can read suppressed emails; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Service role can read suppressed emails" ON public.suppressed_emails FOR SELECT USING ((auth.role() = 'service_role'::text));


--
-- Name: email_unsubscribe_tokens Service role can read tokens; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Service role can read tokens" ON public.email_unsubscribe_tokens FOR SELECT USING ((auth.role() = 'service_role'::text));


--
-- Name: email_send_log Service role can update send log; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Service role can update send log" ON public.email_send_log FOR UPDATE USING ((auth.role() = 'service_role'::text)) WITH CHECK ((auth.role() = 'service_role'::text));


--
-- Name: api_keys admin crea api keys; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "admin crea api keys" ON public.api_keys FOR INSERT TO authenticated WITH CHECK (((tenant_id = public.current_tenant_id()) AND public.has_role(auth.uid(), 'administrador'::public.app_role)));


--
-- Name: webhook_endpoints admin crea webhooks; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "admin crea webhooks" ON public.webhook_endpoints FOR INSERT TO authenticated WITH CHECK (((tenant_id = public.current_tenant_id()) AND public.has_role(auth.uid(), 'administrador'::public.app_role)));


--
-- Name: webhook_endpoints admin edita webhooks; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "admin edita webhooks" ON public.webhook_endpoints FOR UPDATE TO authenticated USING (((tenant_id = public.current_tenant_id()) AND public.has_role(auth.uid(), 'administrador'::public.app_role)));


--
-- Name: api_keys admin elimina api keys; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "admin elimina api keys" ON public.api_keys FOR DELETE TO authenticated USING (((tenant_id = public.current_tenant_id()) AND public.has_role(auth.uid(), 'administrador'::public.app_role)));


--
-- Name: webhook_endpoints admin elimina webhooks; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "admin elimina webhooks" ON public.webhook_endpoints FOR DELETE TO authenticated USING (((tenant_id = public.current_tenant_id()) AND public.has_role(auth.uid(), 'administrador'::public.app_role)));


--
-- Name: api_keys admin revoca api keys; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "admin revoca api keys" ON public.api_keys FOR UPDATE TO authenticated USING (((tenant_id = public.current_tenant_id()) AND public.has_role(auth.uid(), 'administrador'::public.app_role)));


--
-- Name: webhook_deliveries admin ve entregas de webhooks; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "admin ve entregas de webhooks" ON public.webhook_deliveries FOR SELECT TO authenticated USING (((tenant_id = public.current_tenant_id()) AND public.has_role(auth.uid(), 'administrador'::public.app_role)));


--
-- Name: api_keys admin ve sus api keys; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "admin ve sus api keys" ON public.api_keys FOR SELECT TO authenticated USING (((tenant_id = public.current_tenant_id()) AND public.has_role(auth.uid(), 'administrador'::public.app_role)));


--
-- Name: webhook_endpoints admin ve sus webhooks; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "admin ve sus webhooks" ON public.webhook_endpoints FOR SELECT TO authenticated USING (((tenant_id = public.current_tenant_id()) AND public.has_role(auth.uid(), 'administrador'::public.app_role)));


--
-- Name: asiento_lineas alineas_delete; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY alineas_delete ON public.asiento_lineas FOR DELETE TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: asiento_lineas alineas_insert; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY alineas_insert ON public.asiento_lineas FOR INSERT TO authenticated WITH CHECK (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: asiento_lineas alineas_select; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY alineas_select ON public.asiento_lineas FOR SELECT TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: api_keys; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.api_keys ENABLE ROW LEVEL SECURITY;

--
-- Name: asiento_lineas; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.asiento_lineas ENABLE ROW LEVEL SECURITY;

--
-- Name: asientos_contables; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.asientos_contables ENABLE ROW LEVEL SECURITY;

--
-- Name: asientos_contables asientos_delete; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY asientos_delete ON public.asientos_contables FOR DELETE TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: asientos_contables asientos_insert; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY asientos_insert ON public.asientos_contables FOR INSERT TO authenticated WITH CHECK (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: asientos_contables asientos_select; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY asientos_select ON public.asientos_contables FOR SELECT TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: ausencias aus_manage; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY aus_manage ON public.ausencias TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role)))) WITH CHECK (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: ausencias aus_select; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY aus_select ON public.ausencias FOR SELECT TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: ausencias; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.ausencias ENABLE ROW LEVEL SECURITY;

--
-- Name: bancos; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.bancos ENABLE ROW LEVEL SECURITY;

--
-- Name: bancos bancos_manage; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY bancos_manage ON public.bancos TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role)))) WITH CHECK (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: bancos bancos_select; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY bancos_select ON public.bancos FOR SELECT TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: cargos car_manage; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY car_manage ON public.cargos TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role)))) WITH CHECK (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: cargos car_select; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY car_select ON public.cargos FOR SELECT TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: cargos; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.cargos ENABLE ROW LEVEL SECURITY;

--
-- Name: clientes; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.clientes ENABLE ROW LEVEL SECURITY;

--
-- Name: clientes clientes_select; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY clientes_select ON public.clientes FOR SELECT TO authenticated USING ((tenant_id = public.current_tenant_id()));


--
-- Name: clientes clientes_write; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY clientes_write ON public.clientes TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role)))) WITH CHECK (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: cobros; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.cobros ENABLE ROW LEVEL SECURITY;

--
-- Name: cobros cobros_delete; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY cobros_delete ON public.cobros FOR DELETE TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: cobros cobros_insert; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY cobros_insert ON public.cobros FOR INSERT TO authenticated WITH CHECK (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role) OR public.has_role(auth.uid(), 'agente_facturacion'::public.app_role))));


--
-- Name: cobros cobros_select; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY cobros_select ON public.cobros FOR SELECT TO authenticated USING ((tenant_id = public.current_tenant_id()));


--
-- Name: cobros cobros_update; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY cobros_update ON public.cobros FOR UPDATE TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role)))) WITH CHECK (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: conduces con_delete; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY con_delete ON public.conduces FOR DELETE TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: conduces con_insert; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY con_insert ON public.conduces FOR INSERT TO authenticated WITH CHECK (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role) OR public.has_role(auth.uid(), 'agente_facturacion'::public.app_role))));


--
-- Name: conduces con_select; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY con_select ON public.conduces FOR SELECT TO authenticated USING ((tenant_id = public.current_tenant_id()));


--
-- Name: conduces con_update; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY con_update ON public.conduces FOR UPDATE TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role) OR public.has_role(auth.uid(), 'agente_facturacion'::public.app_role)))) WITH CHECK ((tenant_id = public.current_tenant_id()));


--
-- Name: conduce_lineas; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.conduce_lineas ENABLE ROW LEVEL SECURITY;

--
-- Name: conduces; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.conduces ENABLE ROW LEVEL SECURITY;

--
-- Name: conduce_lineas conl_delete; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY conl_delete ON public.conduce_lineas FOR DELETE TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: conduce_lineas conl_insert; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY conl_insert ON public.conduce_lineas FOR INSERT TO authenticated WITH CHECK (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role) OR public.has_role(auth.uid(), 'agente_facturacion'::public.app_role))));


--
-- Name: conduce_lineas conl_select; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY conl_select ON public.conduce_lineas FOR SELECT TO authenticated USING ((tenant_id = public.current_tenant_id()));


--
-- Name: conduce_lineas conl_update; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY conl_update ON public.conduce_lineas FOR UPDATE TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role) OR public.has_role(auth.uid(), 'agente_facturacion'::public.app_role)))) WITH CHECK ((tenant_id = public.current_tenant_id()));


--
-- Name: cotizaciones cot_delete; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY cot_delete ON public.cotizaciones FOR DELETE TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: cotizaciones cot_insert; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY cot_insert ON public.cotizaciones FOR INSERT TO authenticated WITH CHECK (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role) OR public.has_role(auth.uid(), 'agente_facturacion'::public.app_role))));


--
-- Name: cotizaciones cot_select; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY cot_select ON public.cotizaciones FOR SELECT TO authenticated USING ((tenant_id = public.current_tenant_id()));


--
-- Name: cotizaciones cot_update; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY cot_update ON public.cotizaciones FOR UPDATE TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role) OR public.has_role(auth.uid(), 'agente_facturacion'::public.app_role)))) WITH CHECK (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role) OR public.has_role(auth.uid(), 'agente_facturacion'::public.app_role))));


--
-- Name: cotizacion_lineas; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.cotizacion_lineas ENABLE ROW LEVEL SECURITY;

--
-- Name: cotizaciones; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.cotizaciones ENABLE ROW LEVEL SECURITY;

--
-- Name: cotizacion_lineas cotl_delete; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY cotl_delete ON public.cotizacion_lineas FOR DELETE TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: cotizacion_lineas cotl_insert; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY cotl_insert ON public.cotizacion_lineas FOR INSERT TO authenticated WITH CHECK (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role) OR public.has_role(auth.uid(), 'agente_facturacion'::public.app_role))));


--
-- Name: cotizacion_lineas cotl_select; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY cotl_select ON public.cotizacion_lineas FOR SELECT TO authenticated USING ((tenant_id = public.current_tenant_id()));


--
-- Name: cotizacion_lineas cotl_update; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY cotl_update ON public.cotizacion_lineas FOR UPDATE TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role) OR public.has_role(auth.uid(), 'agente_facturacion'::public.app_role)))) WITH CHECK (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role) OR public.has_role(auth.uid(), 'agente_facturacion'::public.app_role))));


--
-- Name: cuentas_contables; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.cuentas_contables ENABLE ROW LEVEL SECURITY;

--
-- Name: cuentas_contables cuentas_manage; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY cuentas_manage ON public.cuentas_contables TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'contador'::public.app_role) OR public.has_role(auth.uid(), 'administrador'::public.app_role)))) WITH CHECK (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'contador'::public.app_role) OR public.has_role(auth.uid(), 'administrador'::public.app_role))));


--
-- Name: cuentas_contables cuentas_select; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY cuentas_select ON public.cuentas_contables FOR SELECT TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: factura_cuotas cuotas_delete; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY cuotas_delete ON public.factura_cuotas FOR DELETE TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: factura_cuotas cuotas_insert; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY cuotas_insert ON public.factura_cuotas FOR INSERT TO authenticated WITH CHECK (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: factura_cuotas cuotas_select; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY cuotas_select ON public.factura_cuotas FOR SELECT TO authenticated USING ((tenant_id = public.current_tenant_id()));


--
-- Name: factura_cuotas cuotas_update; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY cuotas_update ON public.factura_cuotas FOR UPDATE TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role)))) WITH CHECK (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: departamentos dep_manage; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY dep_manage ON public.departamentos TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role)))) WITH CHECK (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: departamentos dep_select; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY dep_select ON public.departamentos FOR SELECT TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: departamentos; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.departamentos ENABLE ROW LEVEL SECURITY;

--
-- Name: email_send_log; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.email_send_log ENABLE ROW LEVEL SECURITY;

--
-- Name: email_send_state; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.email_send_state ENABLE ROW LEVEL SECURITY;

--
-- Name: email_unsubscribe_tokens; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.email_unsubscribe_tokens ENABLE ROW LEVEL SECURITY;

--
-- Name: empleados emp_manage; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY emp_manage ON public.empleados TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role)))) WITH CHECK (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: empleados emp_select; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY emp_select ON public.empleados FOR SELECT TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: empleados; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.empleados ENABLE ROW LEVEL SECURITY;

--
-- Name: facturas fact_insert; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY fact_insert ON public.facturas FOR INSERT TO authenticated WITH CHECK (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role) OR public.has_role(auth.uid(), 'agente_facturacion'::public.app_role))));


--
-- Name: facturas fact_select; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY fact_select ON public.facturas FOR SELECT TO authenticated USING ((tenant_id = public.current_tenant_id()));


--
-- Name: facturas fact_update; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY fact_update ON public.facturas FOR UPDATE TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role) OR public.has_role(auth.uid(), 'agente_facturacion'::public.app_role)))) WITH CHECK (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role) OR public.has_role(auth.uid(), 'agente_facturacion'::public.app_role))));


--
-- Name: factura_cuotas; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.factura_cuotas ENABLE ROW LEVEL SECURITY;

--
-- Name: factura_lineas; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.factura_lineas ENABLE ROW LEVEL SECURITY;

--
-- Name: factura_recurrente_lineas; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.factura_recurrente_lineas ENABLE ROW LEVEL SECURITY;

--
-- Name: facturas; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.facturas ENABLE ROW LEVEL SECURITY;

--
-- Name: facturas facturas_delete; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY facturas_delete ON public.facturas FOR DELETE TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: facturas_recurrentes; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.facturas_recurrentes ENABLE ROW LEVEL SECURITY;

--
-- Name: factura_lineas flineas_insert; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY flineas_insert ON public.factura_lineas FOR INSERT TO authenticated WITH CHECK (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role) OR public.has_role(auth.uid(), 'agente_facturacion'::public.app_role))));


--
-- Name: factura_lineas flineas_select; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY flineas_select ON public.factura_lineas FOR SELECT TO authenticated USING ((tenant_id = public.current_tenant_id()));


--
-- Name: gastos; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.gastos ENABLE ROW LEVEL SECURITY;

--
-- Name: gastos gastos_manage; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY gastos_manage ON public.gastos TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role)))) WITH CHECK (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: gastos gastos_select; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY gastos_select ON public.gastos FOR SELECT TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: isr_escalas; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.isr_escalas ENABLE ROW LEVEL SECURITY;

--
-- Name: isr_escalas isr_manage; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY isr_manage ON public.isr_escalas TO authenticated USING (((tenant_id = public.current_tenant_id()) AND public.has_role(auth.uid(), 'administrador'::public.app_role))) WITH CHECK (((tenant_id = public.current_tenant_id()) AND public.has_role(auth.uid(), 'administrador'::public.app_role)));


--
-- Name: isr_escalas isr_select; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY isr_select ON public.isr_escalas FOR SELECT TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: logs_auditoria logs_admin_select; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY logs_admin_select ON public.logs_auditoria FOR SELECT TO authenticated USING (((tenant_id = public.current_tenant_id()) AND public.has_role(auth.uid(), 'administrador'::public.app_role)));


--
-- Name: logs_auditoria; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.logs_auditoria ENABLE ROW LEVEL SECURITY;

--
-- Name: movimientos_inventario mov_inv_insert; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY mov_inv_insert ON public.movimientos_inventario FOR INSERT TO authenticated WITH CHECK (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: movimientos_inventario mov_inv_select; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY mov_inv_select ON public.movimientos_inventario FOR SELECT TO authenticated USING ((tenant_id = public.current_tenant_id()));


--
-- Name: movimientos_inventario; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.movimientos_inventario ENABLE ROW LEVEL SECURITY;

--
-- Name: ncf_secuencias ncf_admin_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY ncf_admin_all ON public.ncf_secuencias TO authenticated USING (((tenant_id = public.current_tenant_id()) AND public.has_role(auth.uid(), 'administrador'::public.app_role))) WITH CHECK (((tenant_id = public.current_tenant_id()) AND public.has_role(auth.uid(), 'administrador'::public.app_role)));


--
-- Name: ncf_secuencias; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.ncf_secuencias ENABLE ROW LEVEL SECURITY;

--
-- Name: ncf_secuencias ncf_select; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY ncf_select ON public.ncf_secuencias FOR SELECT TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: nominas nom_manage; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY nom_manage ON public.nominas TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role)))) WITH CHECK (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: nominas nom_select; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY nom_select ON public.nominas FOR SELECT TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: nomina_conceptos nomc_manage; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY nomc_manage ON public.nomina_conceptos TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role)))) WITH CHECK (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: nomina_conceptos nomc_select; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY nomc_select ON public.nomina_conceptos FOR SELECT TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: nomina_detalle nomd_manage; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY nomd_manage ON public.nomina_detalle TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role)))) WITH CHECK (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: nomina_detalle nomd_select; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY nomd_select ON public.nomina_detalle FOR SELECT TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: nomina_conceptos; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.nomina_conceptos ENABLE ROW LEVEL SECURITY;

--
-- Name: nomina_detalle; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.nomina_detalle ENABLE ROW LEVEL SECURITY;

--
-- Name: nominas; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.nominas ENABLE ROW LEVEL SECURITY;

--
-- Name: pagos_gasto; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.pagos_gasto ENABLE ROW LEVEL SECURITY;

--
-- Name: pagos_gasto pgasto_manage; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY pgasto_manage ON public.pagos_gasto TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role)))) WITH CHECK (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: pagos_gasto pgasto_select; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY pgasto_select ON public.pagos_gasto FOR SELECT TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: prestamos_empleado prest_manage; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY prest_manage ON public.prestamos_empleado TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role)))) WITH CHECK (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: prestamos_empleado prest_select; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY prest_select ON public.prestamos_empleado FOR SELECT TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: prestamos_empleado; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.prestamos_empleado ENABLE ROW LEVEL SECURITY;

--
-- Name: productos; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.productos ENABLE ROW LEVEL SECURITY;

--
-- Name: productos productos_delete; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY productos_delete ON public.productos FOR DELETE TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: productos productos_insert; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY productos_insert ON public.productos FOR INSERT TO authenticated WITH CHECK (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role) OR public.has_role(auth.uid(), 'agente_facturacion'::public.app_role))));


--
-- Name: productos productos_select; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY productos_select ON public.productos FOR SELECT TO authenticated USING ((tenant_id = public.current_tenant_id()));


--
-- Name: productos productos_update; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY productos_update ON public.productos FOR UPDATE TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role) OR public.has_role(auth.uid(), 'agente_facturacion'::public.app_role)))) WITH CHECK (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role) OR public.has_role(auth.uid(), 'agente_facturacion'::public.app_role))));


--
-- Name: profiles; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;

--
-- Name: profiles profiles_insert_self; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY profiles_insert_self ON public.profiles FOR INSERT TO authenticated WITH CHECK (((id = auth.uid()) AND (NOT (tenant_id IS DISTINCT FROM public.current_tenant_id()))));


--
-- Name: profiles profiles_select_same_tenant; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY profiles_select_same_tenant ON public.profiles FOR SELECT TO authenticated USING ((tenant_id = public.current_tenant_id()));


--
-- Name: profiles profiles_update_self; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY profiles_update_self ON public.profiles FOR UPDATE TO authenticated USING ((id = auth.uid())) WITH CHECK (((id = auth.uid()) AND (NOT (tenant_id IS DISTINCT FROM public.current_tenant_id()))));


--
-- Name: proveedores prov_manage; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY prov_manage ON public.proveedores TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'contador'::public.app_role) OR public.has_role(auth.uid(), 'administrador'::public.app_role)))) WITH CHECK (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'contador'::public.app_role) OR public.has_role(auth.uid(), 'administrador'::public.app_role))));


--
-- Name: proveedores prov_select; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY prov_select ON public.proveedores FOR SELECT TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: proveedores; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.proveedores ENABLE ROW LEVEL SECURITY;

--
-- Name: facturas_recurrentes rec_delete; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY rec_delete ON public.facturas_recurrentes FOR DELETE TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: facturas_recurrentes rec_insert; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY rec_insert ON public.facturas_recurrentes FOR INSERT TO authenticated WITH CHECK (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role) OR public.has_role(auth.uid(), 'agente_facturacion'::public.app_role))));


--
-- Name: facturas_recurrentes rec_select; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY rec_select ON public.facturas_recurrentes FOR SELECT TO authenticated USING ((tenant_id = public.current_tenant_id()));


--
-- Name: facturas_recurrentes rec_update; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY rec_update ON public.facturas_recurrentes FOR UPDATE TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role) OR public.has_role(auth.uid(), 'agente_facturacion'::public.app_role)))) WITH CHECK (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role) OR public.has_role(auth.uid(), 'agente_facturacion'::public.app_role))));


--
-- Name: factura_recurrente_lineas recl_delete; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY recl_delete ON public.factura_recurrente_lineas FOR DELETE TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: factura_recurrente_lineas recl_insert; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY recl_insert ON public.factura_recurrente_lineas FOR INSERT TO authenticated WITH CHECK (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role) OR public.has_role(auth.uid(), 'agente_facturacion'::public.app_role))));


--
-- Name: factura_recurrente_lineas recl_select; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY recl_select ON public.factura_recurrente_lineas FOR SELECT TO authenticated USING ((tenant_id = public.current_tenant_id()));


--
-- Name: factura_recurrente_lineas recl_update; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY recl_update ON public.factura_recurrente_lineas FOR UPDATE TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role) OR public.has_role(auth.uid(), 'agente_facturacion'::public.app_role)))) WITH CHECK (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role) OR public.has_role(auth.uid(), 'agente_facturacion'::public.app_role))));


--
-- Name: user_roles roles_admin_delete; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY roles_admin_delete ON public.user_roles FOR DELETE TO authenticated USING (((tenant_id = public.current_tenant_id()) AND public.has_role(auth.uid(), 'administrador'::public.app_role) AND (role = ANY (ARRAY['administrador'::public.app_role, 'contador'::public.app_role, 'agente_facturacion'::public.app_role])) AND (user_id <> auth.uid())));


--
-- Name: user_roles roles_admin_insert; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY roles_admin_insert ON public.user_roles FOR INSERT TO authenticated WITH CHECK (((tenant_id = public.current_tenant_id()) AND public.has_role(auth.uid(), 'administrador'::public.app_role) AND (role = ANY (ARRAY['administrador'::public.app_role, 'contador'::public.app_role, 'agente_facturacion'::public.app_role]))));


--
-- Name: user_roles roles_admin_update; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY roles_admin_update ON public.user_roles FOR UPDATE TO authenticated USING (((tenant_id = public.current_tenant_id()) AND public.has_role(auth.uid(), 'administrador'::public.app_role) AND (role = ANY (ARRAY['administrador'::public.app_role, 'contador'::public.app_role, 'agente_facturacion'::public.app_role])))) WITH CHECK (((tenant_id = public.current_tenant_id()) AND public.has_role(auth.uid(), 'administrador'::public.app_role) AND (role = ANY (ARRAY['administrador'::public.app_role, 'contador'::public.app_role, 'agente_facturacion'::public.app_role]))));


--
-- Name: user_roles roles_select_admin_same_tenant; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY roles_select_admin_same_tenant ON public.user_roles FOR SELECT TO authenticated USING (((tenant_id = public.current_tenant_id()) AND public.has_role(auth.uid(), 'administrador'::public.app_role)));


--
-- Name: user_roles roles_select_own; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY roles_select_own ON public.user_roles FOR SELECT TO authenticated USING ((user_id = auth.uid()));


--
-- Name: tenants super_admin_insert_tenants; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY super_admin_insert_tenants ON public.tenants FOR INSERT TO authenticated WITH CHECK (public.is_super_admin(auth.uid()));


--
-- Name: user_roles super_admin_manage_all_roles; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY super_admin_manage_all_roles ON public.user_roles TO authenticated USING (public.is_super_admin(auth.uid())) WITH CHECK (public.is_super_admin(auth.uid()));


--
-- Name: asiento_lineas super_admin_select_all_alineas; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY super_admin_select_all_alineas ON public.asiento_lineas FOR SELECT TO authenticated USING (public.is_super_admin(auth.uid()));


--
-- Name: asientos_contables super_admin_select_all_asientos; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY super_admin_select_all_asientos ON public.asientos_contables FOR SELECT TO authenticated USING (public.is_super_admin(auth.uid()));


--
-- Name: clientes super_admin_select_all_clientes; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY super_admin_select_all_clientes ON public.clientes FOR SELECT TO authenticated USING (public.is_super_admin(auth.uid()));


--
-- Name: cobros super_admin_select_all_cobros; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY super_admin_select_all_cobros ON public.cobros FOR SELECT TO authenticated USING (public.is_super_admin(auth.uid()));


--
-- Name: facturas super_admin_select_all_facturas; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY super_admin_select_all_facturas ON public.facturas FOR SELECT TO authenticated USING (public.is_super_admin(auth.uid()));


--
-- Name: logs_auditoria super_admin_select_all_logs; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY super_admin_select_all_logs ON public.logs_auditoria FOR SELECT TO authenticated USING (public.is_super_admin(auth.uid()));


--
-- Name: profiles super_admin_select_all_profiles; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY super_admin_select_all_profiles ON public.profiles FOR SELECT TO authenticated USING (public.is_super_admin(auth.uid()));


--
-- Name: user_roles super_admin_select_all_roles; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY super_admin_select_all_roles ON public.user_roles FOR SELECT TO authenticated USING (public.is_super_admin(auth.uid()));


--
-- Name: tenants super_admin_select_all_tenants; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY super_admin_select_all_tenants ON public.tenants FOR SELECT TO authenticated USING (public.is_super_admin(auth.uid()));


--
-- Name: tenants super_admin_update_all_tenants; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY super_admin_update_all_tenants ON public.tenants FOR UPDATE TO authenticated USING (public.is_super_admin(auth.uid()));


--
-- Name: suppressed_emails; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.suppressed_emails ENABLE ROW LEVEL SECURITY;

--
-- Name: suscripciones susc_insert_admin; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY susc_insert_admin ON public.suscripciones FOR INSERT TO authenticated WITH CHECK (((tenant_id = public.current_tenant_id()) AND public.has_role(auth.uid(), 'administrador'::public.app_role)));


--
-- Name: suscripciones susc_select_own; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY susc_select_own ON public.suscripciones FOR SELECT TO authenticated USING (((tenant_id = public.current_tenant_id()) AND public.has_role(auth.uid(), 'administrador'::public.app_role)));


--
-- Name: suscripciones susc_super_admin_all; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY susc_super_admin_all ON public.suscripciones TO authenticated USING (public.is_super_admin(auth.uid())) WITH CHECK (public.is_super_admin(auth.uid()));


--
-- Name: suscripciones; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.suscripciones ENABLE ROW LEVEL SECURITY;

--
-- Name: tenant_certificados_digitales tenant_cert_select; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_cert_select ON public.tenant_certificados_digitales FOR SELECT TO authenticated USING (((tenant_id = public.current_tenant_id()) AND public.has_role(auth.uid(), 'administrador'::public.app_role)));


--
-- Name: tenant_certificados_digitales; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.tenant_certificados_digitales ENABLE ROW LEVEL SECURITY;

--
-- Name: tenants tenant_read_own; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_read_own ON public.tenants FOR SELECT TO authenticated USING ((id = public.current_tenant_id()));


--
-- Name: tenants tenant_update_admin; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_update_admin ON public.tenants FOR UPDATE TO authenticated USING (((id = public.current_tenant_id()) AND public.has_role(auth.uid(), 'administrador'::public.app_role))) WITH CHECK (((id = public.current_tenant_id()) AND public.has_role(auth.uid(), 'administrador'::public.app_role)));


--
-- Name: tenants; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.tenants ENABLE ROW LEVEL SECURITY;

--
-- Name: terminaciones term_manage; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY term_manage ON public.terminaciones TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role)))) WITH CHECK (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: terminaciones term_select; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY term_select ON public.terminaciones FOR SELECT TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: terminaciones; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.terminaciones ENABLE ROW LEVEL SECURITY;

--
-- Name: tss_tasas tss_manage; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tss_manage ON public.tss_tasas TO authenticated USING (((tenant_id = public.current_tenant_id()) AND public.has_role(auth.uid(), 'administrador'::public.app_role))) WITH CHECK (((tenant_id = public.current_tenant_id()) AND public.has_role(auth.uid(), 'administrador'::public.app_role)));


--
-- Name: tss_tasas tss_select; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tss_select ON public.tss_tasas FOR SELECT TO authenticated USING (((tenant_id = public.current_tenant_id()) AND (public.has_role(auth.uid(), 'administrador'::public.app_role) OR public.has_role(auth.uid(), 'contador'::public.app_role))));


--
-- Name: tss_tasas; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.tss_tasas ENABLE ROW LEVEL SECURITY;

--
-- Name: user_roles; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.user_roles ENABLE ROW LEVEL SECURITY;

--
-- Name: webhook_deliveries; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.webhook_deliveries ENABLE ROW LEVEL SECURITY;

--
-- Name: webhook_endpoints; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.webhook_endpoints ENABLE ROW LEVEL SECURITY;

--
-- Name: SCHEMA public; Type: ACL; Schema: -; Owner: -
--

GRANT USAGE ON SCHEMA public TO postgres;
GRANT USAGE ON SCHEMA public TO anon;
GRANT USAGE ON SCHEMA public TO authenticated;
GRANT USAGE ON SCHEMA public TO service_role;


--
-- Name: FUNCTION actualizar_conduce(_conduce_id uuid, _cliente_id uuid, _fecha date, _direccion_entrega text, _transportista text, _vehiculo text, _notas text, _lineas jsonb); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.actualizar_conduce(_conduce_id uuid, _cliente_id uuid, _fecha date, _direccion_entrega text, _transportista text, _vehiculo text, _notas text, _lineas jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public.actualizar_conduce(_conduce_id uuid, _cliente_id uuid, _fecha date, _direccion_entrega text, _transportista text, _vehiculo text, _notas text, _lineas jsonb) TO anon;
GRANT ALL ON FUNCTION public.actualizar_conduce(_conduce_id uuid, _cliente_id uuid, _fecha date, _direccion_entrega text, _transportista text, _vehiculo text, _notas text, _lineas jsonb) TO authenticated;
GRANT ALL ON FUNCTION public.actualizar_conduce(_conduce_id uuid, _cliente_id uuid, _fecha date, _direccion_entrega text, _transportista text, _vehiculo text, _notas text, _lineas jsonb) TO service_role;


--
-- Name: FUNCTION actualizar_cotizacion(_cotizacion_id uuid, _cliente_id uuid, _fecha date, _validez_dias integer, _tipo_descuento public.tipo_descuento, _descuento_valor numeric, _notas text, _lineas jsonb); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.actualizar_cotizacion(_cotizacion_id uuid, _cliente_id uuid, _fecha date, _validez_dias integer, _tipo_descuento public.tipo_descuento, _descuento_valor numeric, _notas text, _lineas jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public.actualizar_cotizacion(_cotizacion_id uuid, _cliente_id uuid, _fecha date, _validez_dias integer, _tipo_descuento public.tipo_descuento, _descuento_valor numeric, _notas text, _lineas jsonb) TO anon;
GRANT ALL ON FUNCTION public.actualizar_cotizacion(_cotizacion_id uuid, _cliente_id uuid, _fecha date, _validez_dias integer, _tipo_descuento public.tipo_descuento, _descuento_valor numeric, _notas text, _lineas jsonb) TO authenticated;
GRANT ALL ON FUNCTION public.actualizar_cotizacion(_cotizacion_id uuid, _cliente_id uuid, _fecha date, _validez_dias integer, _tipo_descuento public.tipo_descuento, _descuento_valor numeric, _notas text, _lineas jsonb) TO service_role;


--
-- Name: FUNCTION actualizar_factura(_factura_id uuid, _cliente_id uuid, _condicion public.condicion_pago, _fecha date, _tipo_descuento public.tipo_descuento, _descuento_valor numeric, _lineas jsonb, _cuotas jsonb); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.actualizar_factura(_factura_id uuid, _cliente_id uuid, _condicion public.condicion_pago, _fecha date, _tipo_descuento public.tipo_descuento, _descuento_valor numeric, _lineas jsonb, _cuotas jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public.actualizar_factura(_factura_id uuid, _cliente_id uuid, _condicion public.condicion_pago, _fecha date, _tipo_descuento public.tipo_descuento, _descuento_valor numeric, _lineas jsonb, _cuotas jsonb) TO anon;
GRANT ALL ON FUNCTION public.actualizar_factura(_factura_id uuid, _cliente_id uuid, _condicion public.condicion_pago, _fecha date, _tipo_descuento public.tipo_descuento, _descuento_valor numeric, _lineas jsonb, _cuotas jsonb) TO authenticated;
GRANT ALL ON FUNCTION public.actualizar_factura(_factura_id uuid, _cliente_id uuid, _condicion public.condicion_pago, _fecha date, _tipo_descuento public.tipo_descuento, _descuento_valor numeric, _lineas jsonb, _cuotas jsonb) TO service_role;


--
-- Name: FUNCTION actualizar_gasto(_gasto_id uuid, _fecha date, _proveedor_id uuid, _ncf text, _tipo_ncf_compra public.tipo_ncf_compra, _categoria public.categoria_gasto_606, _concepto text, _cuenta_gasto_id uuid, _condicion_pago public.condicion_pago, _fecha_vencimiento date, _subtotal numeric, _itbis numeric, _total numeric, _itbis_retenido numeric, _isr_retenido numeric, _cuenta_pago_id uuid, _notas text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.actualizar_gasto(_gasto_id uuid, _fecha date, _proveedor_id uuid, _ncf text, _tipo_ncf_compra public.tipo_ncf_compra, _categoria public.categoria_gasto_606, _concepto text, _cuenta_gasto_id uuid, _condicion_pago public.condicion_pago, _fecha_vencimiento date, _subtotal numeric, _itbis numeric, _total numeric, _itbis_retenido numeric, _isr_retenido numeric, _cuenta_pago_id uuid, _notas text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.actualizar_gasto(_gasto_id uuid, _fecha date, _proveedor_id uuid, _ncf text, _tipo_ncf_compra public.tipo_ncf_compra, _categoria public.categoria_gasto_606, _concepto text, _cuenta_gasto_id uuid, _condicion_pago public.condicion_pago, _fecha_vencimiento date, _subtotal numeric, _itbis numeric, _total numeric, _itbis_retenido numeric, _isr_retenido numeric, _cuenta_pago_id uuid, _notas text) TO anon;
GRANT ALL ON FUNCTION public.actualizar_gasto(_gasto_id uuid, _fecha date, _proveedor_id uuid, _ncf text, _tipo_ncf_compra public.tipo_ncf_compra, _categoria public.categoria_gasto_606, _concepto text, _cuenta_gasto_id uuid, _condicion_pago public.condicion_pago, _fecha_vencimiento date, _subtotal numeric, _itbis numeric, _total numeric, _itbis_retenido numeric, _isr_retenido numeric, _cuenta_pago_id uuid, _notas text) TO authenticated;
GRANT ALL ON FUNCTION public.actualizar_gasto(_gasto_id uuid, _fecha date, _proveedor_id uuid, _ncf text, _tipo_ncf_compra public.tipo_ncf_compra, _categoria public.categoria_gasto_606, _concepto text, _cuenta_gasto_id uuid, _condicion_pago public.condicion_pago, _fecha_vencimiento date, _subtotal numeric, _itbis numeric, _total numeric, _itbis_retenido numeric, _isr_retenido numeric, _cuenta_pago_id uuid, _notas text) TO service_role;


--
-- Name: FUNCTION anular_cobro(_cobro_id uuid, _motivo text); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.anular_cobro(_cobro_id uuid, _motivo text) TO anon;
GRANT ALL ON FUNCTION public.anular_cobro(_cobro_id uuid, _motivo text) TO authenticated;
GRANT ALL ON FUNCTION public.anular_cobro(_cobro_id uuid, _motivo text) TO service_role;


--
-- Name: FUNCTION anular_factura(_factura_id uuid, _motivo text); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.anular_factura(_factura_id uuid, _motivo text) TO anon;
GRANT ALL ON FUNCTION public.anular_factura(_factura_id uuid, _motivo text) TO authenticated;
GRANT ALL ON FUNCTION public.anular_factura(_factura_id uuid, _motivo text) TO service_role;


--
-- Name: FUNCTION aplicar_pago_prestamos_nomina(_nomina_id uuid); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.aplicar_pago_prestamos_nomina(_nomina_id uuid) TO anon;
GRANT ALL ON FUNCTION public.aplicar_pago_prestamos_nomina(_nomina_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.aplicar_pago_prestamos_nomina(_nomina_id uuid) TO service_role;


--
-- Name: FUNCTION calcular_descuento_abs(_subtotal numeric, _tipo public.tipo_descuento, _valor numeric); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.calcular_descuento_abs(_subtotal numeric, _tipo public.tipo_descuento, _valor numeric) TO anon;
GRANT ALL ON FUNCTION public.calcular_descuento_abs(_subtotal numeric, _tipo public.tipo_descuento, _valor numeric) TO authenticated;
GRANT ALL ON FUNCTION public.calcular_descuento_abs(_subtotal numeric, _tipo public.tipo_descuento, _valor numeric) TO service_role;


--
-- Name: FUNCTION calcular_isr_mensual(_tenant uuid, _gravable_mensual numeric); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.calcular_isr_mensual(_tenant uuid, _gravable_mensual numeric) TO anon;
GRANT ALL ON FUNCTION public.calcular_isr_mensual(_tenant uuid, _gravable_mensual numeric) TO authenticated;
GRANT ALL ON FUNCTION public.calcular_isr_mensual(_tenant uuid, _gravable_mensual numeric) TO service_role;


--
-- Name: FUNCTION calcular_prestaciones(_empleado_id uuid, _motivo public.motivo_terminacion, _fecha_salida date); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.calcular_prestaciones(_empleado_id uuid, _motivo public.motivo_terminacion, _fecha_salida date) TO anon;
GRANT ALL ON FUNCTION public.calcular_prestaciones(_empleado_id uuid, _motivo public.motivo_terminacion, _fecha_salida date) TO authenticated;
GRANT ALL ON FUNCTION public.calcular_prestaciones(_empleado_id uuid, _motivo public.motivo_terminacion, _fecha_salida date) TO service_role;


--
-- Name: FUNCTION cambiar_estado_conduce(_conduce_id uuid, _estado public.estado_conduce, _recibido_por text, _fecha_entrega date, _motivo text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.cambiar_estado_conduce(_conduce_id uuid, _estado public.estado_conduce, _recibido_por text, _fecha_entrega date, _motivo text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.cambiar_estado_conduce(_conduce_id uuid, _estado public.estado_conduce, _recibido_por text, _fecha_entrega date, _motivo text) TO anon;
GRANT ALL ON FUNCTION public.cambiar_estado_conduce(_conduce_id uuid, _estado public.estado_conduce, _recibido_por text, _fecha_entrega date, _motivo text) TO authenticated;
GRANT ALL ON FUNCTION public.cambiar_estado_conduce(_conduce_id uuid, _estado public.estado_conduce, _recibido_por text, _fecha_entrega date, _motivo text) TO service_role;


--
-- Name: FUNCTION cerrar_factura(_factura_id uuid, _motivo text); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.cerrar_factura(_factura_id uuid, _motivo text) TO anon;
GRANT ALL ON FUNCTION public.cerrar_factura(_factura_id uuid, _motivo text) TO authenticated;
GRANT ALL ON FUNCTION public.cerrar_factura(_factura_id uuid, _motivo text) TO service_role;


--
-- Name: FUNCTION cerrar_nomina(_nomina_id uuid); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.cerrar_nomina(_nomina_id uuid) TO anon;
GRANT ALL ON FUNCTION public.cerrar_nomina(_nomina_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.cerrar_nomina(_nomina_id uuid) TO service_role;


--
-- Name: FUNCTION convertir_cotizacion_a_factura(_cotizacion_id uuid, _tipo_ncf public.tipo_ncf, _condicion public.condicion_pago, _cuotas jsonb); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.convertir_cotizacion_a_factura(_cotizacion_id uuid, _tipo_ncf public.tipo_ncf, _condicion public.condicion_pago, _cuotas jsonb) TO anon;
GRANT ALL ON FUNCTION public.convertir_cotizacion_a_factura(_cotizacion_id uuid, _tipo_ncf public.tipo_ncf, _condicion public.condicion_pago, _cuotas jsonb) TO authenticated;
GRANT ALL ON FUNCTION public.convertir_cotizacion_a_factura(_cotizacion_id uuid, _tipo_ncf public.tipo_ncf, _condicion public.condicion_pago, _cuotas jsonb) TO service_role;


--
-- Name: FUNCTION crear_conduce(_cliente_id uuid, _fecha date, _direccion_entrega text, _transportista text, _vehiculo text, _notas text, _lineas jsonb, _factura_id uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.crear_conduce(_cliente_id uuid, _fecha date, _direccion_entrega text, _transportista text, _vehiculo text, _notas text, _lineas jsonb, _factura_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.crear_conduce(_cliente_id uuid, _fecha date, _direccion_entrega text, _transportista text, _vehiculo text, _notas text, _lineas jsonb, _factura_id uuid) TO anon;
GRANT ALL ON FUNCTION public.crear_conduce(_cliente_id uuid, _fecha date, _direccion_entrega text, _transportista text, _vehiculo text, _notas text, _lineas jsonb, _factura_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.crear_conduce(_cliente_id uuid, _fecha date, _direccion_entrega text, _transportista text, _vehiculo text, _notas text, _lineas jsonb, _factura_id uuid) TO service_role;


--
-- Name: FUNCTION crear_conduce_desde_factura(_factura_id uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.crear_conduce_desde_factura(_factura_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.crear_conduce_desde_factura(_factura_id uuid) TO anon;
GRANT ALL ON FUNCTION public.crear_conduce_desde_factura(_factura_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.crear_conduce_desde_factura(_factura_id uuid) TO service_role;


--
-- Name: FUNCTION crear_cotizacion(_cliente_id uuid, _fecha date, _validez_dias integer, _tipo_descuento public.tipo_descuento, _descuento_valor numeric, _notas text, _lineas jsonb); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.crear_cotizacion(_cliente_id uuid, _fecha date, _validez_dias integer, _tipo_descuento public.tipo_descuento, _descuento_valor numeric, _notas text, _lineas jsonb) TO anon;
GRANT ALL ON FUNCTION public.crear_cotizacion(_cliente_id uuid, _fecha date, _validez_dias integer, _tipo_descuento public.tipo_descuento, _descuento_valor numeric, _notas text, _lineas jsonb) TO authenticated;
GRANT ALL ON FUNCTION public.crear_cotizacion(_cliente_id uuid, _fecha date, _validez_dias integer, _tipo_descuento public.tipo_descuento, _descuento_valor numeric, _notas text, _lineas jsonb) TO service_role;


--
-- Name: FUNCTION crear_factura(_cliente_id uuid, _tipo_ncf public.tipo_ncf, _condicion public.condicion_pago, _fecha date, _tipo_descuento public.tipo_descuento, _descuento_valor numeric, _lineas jsonb, _cuotas jsonb); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.crear_factura(_cliente_id uuid, _tipo_ncf public.tipo_ncf, _condicion public.condicion_pago, _fecha date, _tipo_descuento public.tipo_descuento, _descuento_valor numeric, _lineas jsonb, _cuotas jsonb) TO anon;
GRANT ALL ON FUNCTION public.crear_factura(_cliente_id uuid, _tipo_ncf public.tipo_ncf, _condicion public.condicion_pago, _fecha date, _tipo_descuento public.tipo_descuento, _descuento_valor numeric, _lineas jsonb, _cuotas jsonb) TO authenticated;
GRANT ALL ON FUNCTION public.crear_factura(_cliente_id uuid, _tipo_ncf public.tipo_ncf, _condicion public.condicion_pago, _fecha date, _tipo_descuento public.tipo_descuento, _descuento_valor numeric, _lineas jsonb, _cuotas jsonb) TO service_role;


--
-- Name: FUNCTION crear_factura_api(_tenant uuid, _cliente_id uuid, _tipo_ncf public.tipo_ncf, _condicion public.condicion_pago, _fecha date, _tipo_descuento public.tipo_descuento, _descuento_valor numeric, _lineas jsonb, _cuotas jsonb); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.crear_factura_api(_tenant uuid, _cliente_id uuid, _tipo_ncf public.tipo_ncf, _condicion public.condicion_pago, _fecha date, _tipo_descuento public.tipo_descuento, _descuento_valor numeric, _lineas jsonb, _cuotas jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public.crear_factura_api(_tenant uuid, _cliente_id uuid, _tipo_ncf public.tipo_ncf, _condicion public.condicion_pago, _fecha date, _tipo_descuento public.tipo_descuento, _descuento_valor numeric, _lineas jsonb, _cuotas jsonb) TO anon;
GRANT ALL ON FUNCTION public.crear_factura_api(_tenant uuid, _cliente_id uuid, _tipo_ncf public.tipo_ncf, _condicion public.condicion_pago, _fecha date, _tipo_descuento public.tipo_descuento, _descuento_valor numeric, _lineas jsonb, _cuotas jsonb) TO authenticated;
GRANT ALL ON FUNCTION public.crear_factura_api(_tenant uuid, _cliente_id uuid, _tipo_ncf public.tipo_ncf, _condicion public.condicion_pago, _fecha date, _tipo_descuento public.tipo_descuento, _descuento_valor numeric, _lineas jsonb, _cuotas jsonb) TO service_role;


--
-- Name: FUNCTION current_tenant_id(); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.current_tenant_id() TO anon;
GRANT ALL ON FUNCTION public.current_tenant_id() TO authenticated;
GRANT ALL ON FUNCTION public.current_tenant_id() TO service_role;


--
-- Name: FUNCTION delete_email(queue_name text, message_id bigint); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.delete_email(queue_name text, message_id bigint) FROM PUBLIC;
GRANT ALL ON FUNCTION public.delete_email(queue_name text, message_id bigint) TO anon;
GRANT ALL ON FUNCTION public.delete_email(queue_name text, message_id bigint) TO authenticated;
GRANT ALL ON FUNCTION public.delete_email(queue_name text, message_id bigint) TO service_role;


--
-- Name: FUNCTION editar_cobro(_cobro_id uuid, _monto numeric, _fecha date, _metodo text, _banco_id uuid, _nota text); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.editar_cobro(_cobro_id uuid, _monto numeric, _fecha date, _metodo text, _banco_id uuid, _nota text) TO anon;
GRANT ALL ON FUNCTION public.editar_cobro(_cobro_id uuid, _monto numeric, _fecha date, _metodo text, _banco_id uuid, _nota text) TO authenticated;
GRANT ALL ON FUNCTION public.editar_cobro(_cobro_id uuid, _monto numeric, _fecha date, _metodo text, _banco_id uuid, _nota text) TO service_role;


--
-- Name: FUNCTION email_queue_dispatch(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.email_queue_dispatch() FROM PUBLIC;
GRANT ALL ON FUNCTION public.email_queue_dispatch() TO anon;
GRANT ALL ON FUNCTION public.email_queue_dispatch() TO authenticated;
GRANT ALL ON FUNCTION public.email_queue_dispatch() TO service_role;


--
-- Name: FUNCTION email_queue_wake(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.email_queue_wake() FROM PUBLIC;
GRANT ALL ON FUNCTION public.email_queue_wake() TO anon;
GRANT ALL ON FUNCTION public.email_queue_wake() TO authenticated;
GRANT ALL ON FUNCTION public.email_queue_wake() TO service_role;


--
-- Name: FUNCTION emit_webhook(_tenant uuid, _event text, _payload jsonb); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.emit_webhook(_tenant uuid, _event text, _payload jsonb) TO anon;
GRANT ALL ON FUNCTION public.emit_webhook(_tenant uuid, _event text, _payload jsonb) TO authenticated;
GRANT ALL ON FUNCTION public.emit_webhook(_tenant uuid, _event text, _payload jsonb) TO service_role;


--
-- Name: FUNCTION enqueue_email(queue_name text, payload jsonb); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.enqueue_email(queue_name text, payload jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public.enqueue_email(queue_name text, payload jsonb) TO anon;
GRANT ALL ON FUNCTION public.enqueue_email(queue_name text, payload jsonb) TO authenticated;
GRANT ALL ON FUNCTION public.enqueue_email(queue_name text, payload jsonb) TO service_role;


--
-- Name: FUNCTION facturacion_mes_actual(); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.facturacion_mes_actual() TO anon;
GRANT ALL ON FUNCTION public.facturacion_mes_actual() TO authenticated;
GRANT ALL ON FUNCTION public.facturacion_mes_actual() TO service_role;


--
-- Name: FUNCTION fn_descontar_stock_factura(); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.fn_descontar_stock_factura() TO anon;
GRANT ALL ON FUNCTION public.fn_descontar_stock_factura() TO authenticated;
GRANT ALL ON FUNCTION public.fn_descontar_stock_factura() TO service_role;


--
-- Name: FUNCTION fn_recalc_cuotas_por_factura(); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.fn_recalc_cuotas_por_factura() TO anon;
GRANT ALL ON FUNCTION public.fn_recalc_cuotas_por_factura() TO authenticated;
GRANT ALL ON FUNCTION public.fn_recalc_cuotas_por_factura() TO service_role;


--
-- Name: FUNCTION fn_recalc_cuotas_por_insert(); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.fn_recalc_cuotas_por_insert() TO anon;
GRANT ALL ON FUNCTION public.fn_recalc_cuotas_por_insert() TO authenticated;
GRANT ALL ON FUNCTION public.fn_recalc_cuotas_por_insert() TO service_role;


--
-- Name: FUNCTION fn_wh_cliente(); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.fn_wh_cliente() TO anon;
GRANT ALL ON FUNCTION public.fn_wh_cliente() TO authenticated;
GRANT ALL ON FUNCTION public.fn_wh_cliente() TO service_role;


--
-- Name: FUNCTION fn_wh_cobro(); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.fn_wh_cobro() TO anon;
GRANT ALL ON FUNCTION public.fn_wh_cobro() TO authenticated;
GRANT ALL ON FUNCTION public.fn_wh_cobro() TO service_role;


--
-- Name: FUNCTION fn_wh_factura(); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.fn_wh_factura() TO anon;
GRANT ALL ON FUNCTION public.fn_wh_factura() TO authenticated;
GRANT ALL ON FUNCTION public.fn_wh_factura() TO service_role;


--
-- Name: FUNCTION generar_facturas_recurrentes(); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.generar_facturas_recurrentes() TO anon;
GRANT ALL ON FUNCTION public.generar_facturas_recurrentes() TO authenticated;
GRANT ALL ON FUNCTION public.generar_facturas_recurrentes() TO service_role;


--
-- Name: FUNCTION generar_ir3(_anio integer, _mes integer); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.generar_ir3(_anio integer, _mes integer) TO anon;
GRANT ALL ON FUNCTION public.generar_ir3(_anio integer, _mes integer) TO authenticated;
GRANT ALL ON FUNCTION public.generar_ir3(_anio integer, _mes integer) TO service_role;


--
-- Name: FUNCTION generar_regalia_pascual(_anio integer); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.generar_regalia_pascual(_anio integer) TO anon;
GRANT ALL ON FUNCTION public.generar_regalia_pascual(_anio integer) TO authenticated;
GRANT ALL ON FUNCTION public.generar_regalia_pascual(_anio integer) TO service_role;


--
-- Name: FUNCTION get_cuenta_id(_tenant uuid, _codigo text); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.get_cuenta_id(_tenant uuid, _codigo text) TO anon;
GRANT ALL ON FUNCTION public.get_cuenta_id(_tenant uuid, _codigo text) TO authenticated;
GRANT ALL ON FUNCTION public.get_cuenta_id(_tenant uuid, _codigo text) TO service_role;


--
-- Name: FUNCTION get_planes_catalogo(); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.get_planes_catalogo() TO anon;
GRANT ALL ON FUNCTION public.get_planes_catalogo() TO authenticated;
GRANT ALL ON FUNCTION public.get_planes_catalogo() TO service_role;


--
-- Name: FUNCTION get_super_admin_emails(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.get_super_admin_emails() FROM PUBLIC;
GRANT ALL ON FUNCTION public.get_super_admin_emails() TO anon;
GRANT ALL ON FUNCTION public.get_super_admin_emails() TO authenticated;
GRANT ALL ON FUNCTION public.get_super_admin_emails() TO service_role;


--
-- Name: FUNCTION handle_new_user(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.handle_new_user() FROM PUBLIC;
GRANT ALL ON FUNCTION public.handle_new_user() TO anon;
GRANT ALL ON FUNCTION public.handle_new_user() TO authenticated;
GRANT ALL ON FUNCTION public.handle_new_user() TO service_role;


--
-- Name: FUNCTION has_role(_user_id uuid, _role public.app_role); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.has_role(_user_id uuid, _role public.app_role) TO anon;
GRANT ALL ON FUNCTION public.has_role(_user_id uuid, _role public.app_role) TO authenticated;
GRANT ALL ON FUNCTION public.has_role(_user_id uuid, _role public.app_role) TO service_role;


--
-- Name: FUNCTION is_super_admin(_user_id uuid); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.is_super_admin(_user_id uuid) TO anon;
GRANT ALL ON FUNCTION public.is_super_admin(_user_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.is_super_admin(_user_id uuid) TO service_role;


--
-- Name: FUNCTION marcar_cuotas_vencidas(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.marcar_cuotas_vencidas() FROM PUBLIC;
GRANT ALL ON FUNCTION public.marcar_cuotas_vencidas() TO anon;
GRANT ALL ON FUNCTION public.marcar_cuotas_vencidas() TO authenticated;
GRANT ALL ON FUNCTION public.marcar_cuotas_vencidas() TO service_role;


--
-- Name: FUNCTION move_to_dlq(source_queue text, dlq_name text, message_id bigint, payload jsonb); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.move_to_dlq(source_queue text, dlq_name text, message_id bigint, payload jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public.move_to_dlq(source_queue text, dlq_name text, message_id bigint, payload jsonb) TO anon;
GRANT ALL ON FUNCTION public.move_to_dlq(source_queue text, dlq_name text, message_id bigint, payload jsonb) TO authenticated;
GRANT ALL ON FUNCTION public.move_to_dlq(source_queue text, dlq_name text, message_id bigint, payload jsonb) TO service_role;


--
-- Name: FUNCTION procesar_nomina(_nomina_id uuid); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.procesar_nomina(_nomina_id uuid) TO anon;
GRANT ALL ON FUNCTION public.procesar_nomina(_nomina_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.procesar_nomina(_nomina_id uuid) TO service_role;


--
-- Name: FUNCTION read_email_batch(queue_name text, batch_size integer, vt integer); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.read_email_batch(queue_name text, batch_size integer, vt integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.read_email_batch(queue_name text, batch_size integer, vt integer) TO anon;
GRANT ALL ON FUNCTION public.read_email_batch(queue_name text, batch_size integer, vt integer) TO authenticated;
GRANT ALL ON FUNCTION public.read_email_batch(queue_name text, batch_size integer, vt integer) TO service_role;


--
-- Name: FUNCTION recalcular_cuotas_factura(_factura_id uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.recalcular_cuotas_factura(_factura_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.recalcular_cuotas_factura(_factura_id uuid) TO anon;
GRANT ALL ON FUNCTION public.recalcular_cuotas_factura(_factura_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.recalcular_cuotas_factura(_factura_id uuid) TO service_role;


--
-- Name: FUNCTION registrar_cobro(_factura_id uuid, _monto numeric, _metodo text, _fecha date); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.registrar_cobro(_factura_id uuid, _monto numeric, _metodo text, _fecha date) FROM PUBLIC;
GRANT ALL ON FUNCTION public.registrar_cobro(_factura_id uuid, _monto numeric, _metodo text, _fecha date) TO anon;
GRANT ALL ON FUNCTION public.registrar_cobro(_factura_id uuid, _monto numeric, _metodo text, _fecha date) TO authenticated;
GRANT ALL ON FUNCTION public.registrar_cobro(_factura_id uuid, _monto numeric, _metodo text, _fecha date) TO service_role;


--
-- Name: FUNCTION registrar_cobro(_factura_id uuid, _monto numeric, _metodo text, _fecha date, _banco_id uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.registrar_cobro(_factura_id uuid, _monto numeric, _metodo text, _fecha date, _banco_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.registrar_cobro(_factura_id uuid, _monto numeric, _metodo text, _fecha date, _banco_id uuid) TO anon;
GRANT ALL ON FUNCTION public.registrar_cobro(_factura_id uuid, _monto numeric, _metodo text, _fecha date, _banco_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.registrar_cobro(_factura_id uuid, _monto numeric, _metodo text, _fecha date, _banco_id uuid) TO service_role;


--
-- Name: FUNCTION registrar_cobro(_factura_id uuid, _monto numeric, _metodo text, _fecha date, _banco_id uuid, _nota text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.registrar_cobro(_factura_id uuid, _monto numeric, _metodo text, _fecha date, _banco_id uuid, _nota text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.registrar_cobro(_factura_id uuid, _monto numeric, _metodo text, _fecha date, _banco_id uuid, _nota text) TO anon;
GRANT ALL ON FUNCTION public.registrar_cobro(_factura_id uuid, _monto numeric, _metodo text, _fecha date, _banco_id uuid, _nota text) TO authenticated;
GRANT ALL ON FUNCTION public.registrar_cobro(_factura_id uuid, _monto numeric, _metodo text, _fecha date, _banco_id uuid, _nota text) TO service_role;


--
-- Name: FUNCTION registrar_cobro_api(_tenant uuid, _factura_id uuid, _monto numeric, _metodo text, _fecha date, _banco_id uuid, _nota text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.registrar_cobro_api(_tenant uuid, _factura_id uuid, _monto numeric, _metodo text, _fecha date, _banco_id uuid, _nota text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.registrar_cobro_api(_tenant uuid, _factura_id uuid, _monto numeric, _metodo text, _fecha date, _banco_id uuid, _nota text) TO anon;
GRANT ALL ON FUNCTION public.registrar_cobro_api(_tenant uuid, _factura_id uuid, _monto numeric, _metodo text, _fecha date, _banco_id uuid, _nota text) TO authenticated;
GRANT ALL ON FUNCTION public.registrar_cobro_api(_tenant uuid, _factura_id uuid, _monto numeric, _metodo text, _fecha date, _banco_id uuid, _nota text) TO service_role;


--
-- Name: FUNCTION registrar_gasto(_gasto_id uuid); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.registrar_gasto(_gasto_id uuid) TO anon;
GRANT ALL ON FUNCTION public.registrar_gasto(_gasto_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.registrar_gasto(_gasto_id uuid) TO service_role;


--
-- Name: FUNCTION registrar_movimiento_inventario(_producto_id uuid, _tipo public.tipo_movimiento_inventario, _cantidad numeric, _motivo text, _fecha date); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.registrar_movimiento_inventario(_producto_id uuid, _tipo public.tipo_movimiento_inventario, _cantidad numeric, _motivo text, _fecha date) TO anon;
GRANT ALL ON FUNCTION public.registrar_movimiento_inventario(_producto_id uuid, _tipo public.tipo_movimiento_inventario, _cantidad numeric, _motivo text, _fecha date) TO authenticated;
GRANT ALL ON FUNCTION public.registrar_movimiento_inventario(_producto_id uuid, _tipo public.tipo_movimiento_inventario, _cantidad numeric, _motivo text, _fecha date) TO service_role;


--
-- Name: FUNCTION registrar_pago_gasto(_gasto_id uuid, _monto numeric, _cuenta_pago_id uuid, _fecha date, _metodo text); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.registrar_pago_gasto(_gasto_id uuid, _monto numeric, _cuenta_pago_id uuid, _fecha date, _metodo text) TO anon;
GRANT ALL ON FUNCTION public.registrar_pago_gasto(_gasto_id uuid, _monto numeric, _cuenta_pago_id uuid, _fecha date, _metodo text) TO authenticated;
GRANT ALL ON FUNCTION public.registrar_pago_gasto(_gasto_id uuid, _monto numeric, _cuenta_pago_id uuid, _fecha date, _metodo text) TO service_role;


--
-- Name: FUNCTION registrar_pago_nomina(_nomina_id uuid, _cuenta_codigo text); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.registrar_pago_nomina(_nomina_id uuid, _cuenta_codigo text) TO anon;
GRANT ALL ON FUNCTION public.registrar_pago_nomina(_nomina_id uuid, _cuenta_codigo text) TO authenticated;
GRANT ALL ON FUNCTION public.registrar_pago_nomina(_nomina_id uuid, _cuenta_codigo text) TO service_role;


--
-- Name: FUNCTION registrar_terminacion(_empleado_id uuid, _motivo public.motivo_terminacion, _fecha_salida date, _otros numeric, _notas text); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.registrar_terminacion(_empleado_id uuid, _motivo public.motivo_terminacion, _fecha_salida date, _otros numeric, _notas text) TO anon;
GRANT ALL ON FUNCTION public.registrar_terminacion(_empleado_id uuid, _motivo public.motivo_terminacion, _fecha_salida date, _otros numeric, _notas text) TO authenticated;
GRANT ALL ON FUNCTION public.registrar_terminacion(_empleado_id uuid, _motivo public.motivo_terminacion, _fecha_salida date, _otros numeric, _notas text) TO service_role;



--
-- Name: FUNCTION seed_nomina_defaults(_tenant_id uuid); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.seed_nomina_defaults(_tenant_id uuid) TO anon;
GRANT ALL ON FUNCTION public.seed_nomina_defaults(_tenant_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.seed_nomina_defaults(_tenant_id uuid) TO service_role;


--
-- Name: FUNCTION seed_tenant_defaults(_tenant_id uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.seed_tenant_defaults(_tenant_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.seed_tenant_defaults(_tenant_id uuid) TO anon;
GRANT ALL ON FUNCTION public.seed_tenant_defaults(_tenant_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.seed_tenant_defaults(_tenant_id uuid) TO service_role;


--
-- Name: FUNCTION siguiente_ncf_libre(_tenant uuid, _tipo public.tipo_ncf); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.siguiente_ncf_libre(_tenant uuid, _tipo public.tipo_ncf) FROM PUBLIC;
GRANT ALL ON FUNCTION public.siguiente_ncf_libre(_tenant uuid, _tipo public.tipo_ncf) TO anon;
GRANT ALL ON FUNCTION public.siguiente_ncf_libre(_tenant uuid, _tipo public.tipo_ncf) TO authenticated;
GRANT ALL ON FUNCTION public.siguiente_ncf_libre(_tenant uuid, _tipo public.tipo_ncf) TO service_role;


--
-- Name: FUNCTION touch_updated_at(); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.touch_updated_at() TO anon;
GRANT ALL ON FUNCTION public.touch_updated_at() TO authenticated;
GRANT ALL ON FUNCTION public.touch_updated_at() TO service_role;


--
-- Name: FUNCTION verify_api_key(_token text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.verify_api_key(_token text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.verify_api_key(_token text) TO anon;
GRANT ALL ON FUNCTION public.verify_api_key(_token text) TO authenticated;
GRANT ALL ON FUNCTION public.verify_api_key(_token text) TO service_role;


--
-- Name: TABLE api_keys; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.api_keys TO anon;
GRANT ALL ON TABLE public.api_keys TO authenticated;
GRANT ALL ON TABLE public.api_keys TO service_role;


--
-- Name: TABLE asiento_lineas; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.asiento_lineas TO anon;
GRANT ALL ON TABLE public.asiento_lineas TO authenticated;
GRANT ALL ON TABLE public.asiento_lineas TO service_role;


--
-- Name: TABLE asientos_contables; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.asientos_contables TO anon;
GRANT ALL ON TABLE public.asientos_contables TO authenticated;
GRANT ALL ON TABLE public.asientos_contables TO service_role;


--
-- Name: SEQUENCE asientos_contables_numero_seq; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON SEQUENCE public.asientos_contables_numero_seq TO anon;
GRANT ALL ON SEQUENCE public.asientos_contables_numero_seq TO authenticated;
GRANT ALL ON SEQUENCE public.asientos_contables_numero_seq TO service_role;


--
-- Name: TABLE ausencias; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.ausencias TO anon;
GRANT ALL ON TABLE public.ausencias TO authenticated;
GRANT ALL ON TABLE public.ausencias TO service_role;


--
-- Name: TABLE bancos; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.bancos TO anon;
GRANT ALL ON TABLE public.bancos TO authenticated;
GRANT ALL ON TABLE public.bancos TO service_role;


--
-- Name: TABLE cargos; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.cargos TO anon;
GRANT ALL ON TABLE public.cargos TO authenticated;
GRANT ALL ON TABLE public.cargos TO service_role;


--
-- Name: TABLE clientes; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.clientes TO anon;
GRANT ALL ON TABLE public.clientes TO authenticated;
GRANT ALL ON TABLE public.clientes TO service_role;


--
-- Name: TABLE cobros; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.cobros TO anon;
GRANT ALL ON TABLE public.cobros TO authenticated;
GRANT ALL ON TABLE public.cobros TO service_role;


--
-- Name: TABLE conduce_lineas; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.conduce_lineas TO anon;
GRANT ALL ON TABLE public.conduce_lineas TO authenticated;
GRANT ALL ON TABLE public.conduce_lineas TO service_role;


--
-- Name: TABLE conduces; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.conduces TO anon;
GRANT ALL ON TABLE public.conduces TO authenticated;
GRANT ALL ON TABLE public.conduces TO service_role;


--
-- Name: TABLE cotizacion_lineas; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.cotizacion_lineas TO anon;
GRANT ALL ON TABLE public.cotizacion_lineas TO authenticated;
GRANT ALL ON TABLE public.cotizacion_lineas TO service_role;


--
-- Name: TABLE cotizaciones; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.cotizaciones TO anon;
GRANT ALL ON TABLE public.cotizaciones TO authenticated;
GRANT ALL ON TABLE public.cotizaciones TO service_role;


--
-- Name: TABLE cuentas_contables; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.cuentas_contables TO anon;
GRANT ALL ON TABLE public.cuentas_contables TO authenticated;
GRANT ALL ON TABLE public.cuentas_contables TO service_role;


--
-- Name: TABLE departamentos; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.departamentos TO anon;
GRANT ALL ON TABLE public.departamentos TO authenticated;
GRANT ALL ON TABLE public.departamentos TO service_role;


--
-- Name: TABLE email_send_log; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.email_send_log TO anon;
GRANT ALL ON TABLE public.email_send_log TO authenticated;
GRANT ALL ON TABLE public.email_send_log TO service_role;


--
-- Name: TABLE email_send_state; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.email_send_state TO anon;
GRANT ALL ON TABLE public.email_send_state TO authenticated;
GRANT ALL ON TABLE public.email_send_state TO service_role;


--
-- Name: TABLE email_unsubscribe_tokens; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.email_unsubscribe_tokens TO anon;
GRANT ALL ON TABLE public.email_unsubscribe_tokens TO authenticated;
GRANT ALL ON TABLE public.email_unsubscribe_tokens TO service_role;


--
-- Name: TABLE empleados; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.empleados TO anon;
GRANT ALL ON TABLE public.empleados TO authenticated;
GRANT ALL ON TABLE public.empleados TO service_role;


--
-- Name: TABLE factura_cuotas; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.factura_cuotas TO anon;
GRANT ALL ON TABLE public.factura_cuotas TO authenticated;
GRANT ALL ON TABLE public.factura_cuotas TO service_role;


--
-- Name: TABLE factura_lineas; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.factura_lineas TO anon;
GRANT ALL ON TABLE public.factura_lineas TO authenticated;
GRANT ALL ON TABLE public.factura_lineas TO service_role;


--
-- Name: TABLE factura_recurrente_lineas; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.factura_recurrente_lineas TO anon;
GRANT ALL ON TABLE public.factura_recurrente_lineas TO authenticated;
GRANT ALL ON TABLE public.factura_recurrente_lineas TO service_role;


--
-- Name: TABLE facturas; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.facturas TO anon;
GRANT ALL ON TABLE public.facturas TO authenticated;
GRANT ALL ON TABLE public.facturas TO service_role;


--
-- Name: TABLE facturas_recurrentes; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.facturas_recurrentes TO anon;
GRANT ALL ON TABLE public.facturas_recurrentes TO authenticated;
GRANT ALL ON TABLE public.facturas_recurrentes TO service_role;


--
-- Name: TABLE gastos; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.gastos TO anon;
GRANT ALL ON TABLE public.gastos TO authenticated;
GRANT ALL ON TABLE public.gastos TO service_role;


--
-- Name: TABLE isr_escalas; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.isr_escalas TO anon;
GRANT ALL ON TABLE public.isr_escalas TO authenticated;
GRANT ALL ON TABLE public.isr_escalas TO service_role;


--
-- Name: TABLE logs_auditoria; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.logs_auditoria TO anon;
GRANT ALL ON TABLE public.logs_auditoria TO authenticated;
GRANT ALL ON TABLE public.logs_auditoria TO service_role;


--
-- Name: TABLE movimientos_inventario; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.movimientos_inventario TO anon;
GRANT ALL ON TABLE public.movimientos_inventario TO authenticated;
GRANT ALL ON TABLE public.movimientos_inventario TO service_role;


--
-- Name: TABLE ncf_secuencias; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.ncf_secuencias TO anon;
GRANT ALL ON TABLE public.ncf_secuencias TO authenticated;
GRANT ALL ON TABLE public.ncf_secuencias TO service_role;


--
-- Name: TABLE nomina_conceptos; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.nomina_conceptos TO anon;
GRANT ALL ON TABLE public.nomina_conceptos TO authenticated;
GRANT ALL ON TABLE public.nomina_conceptos TO service_role;


--
-- Name: TABLE nomina_detalle; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.nomina_detalle TO anon;
GRANT ALL ON TABLE public.nomina_detalle TO authenticated;
GRANT ALL ON TABLE public.nomina_detalle TO service_role;


--
-- Name: TABLE nominas; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.nominas TO anon;
GRANT ALL ON TABLE public.nominas TO authenticated;
GRANT ALL ON TABLE public.nominas TO service_role;


--
-- Name: TABLE pagos_gasto; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.pagos_gasto TO anon;
GRANT ALL ON TABLE public.pagos_gasto TO authenticated;
GRANT ALL ON TABLE public.pagos_gasto TO service_role;


--
-- Name: TABLE prestamos_empleado; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.prestamos_empleado TO anon;
GRANT ALL ON TABLE public.prestamos_empleado TO authenticated;
GRANT ALL ON TABLE public.prestamos_empleado TO service_role;


--
-- Name: TABLE productos; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.productos TO anon;
GRANT ALL ON TABLE public.productos TO authenticated;
GRANT ALL ON TABLE public.productos TO service_role;


--
-- Name: TABLE profiles; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.profiles TO anon;
GRANT ALL ON TABLE public.profiles TO authenticated;
GRANT ALL ON TABLE public.profiles TO service_role;


--
-- Name: TABLE proveedores; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.proveedores TO anon;
GRANT ALL ON TABLE public.proveedores TO authenticated;
GRANT ALL ON TABLE public.proveedores TO service_role;


--
-- Name: TABLE suppressed_emails; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.suppressed_emails TO anon;
GRANT ALL ON TABLE public.suppressed_emails TO authenticated;
GRANT ALL ON TABLE public.suppressed_emails TO service_role;


--
-- Name: TABLE suscripciones; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.suscripciones TO anon;
GRANT ALL ON TABLE public.suscripciones TO authenticated;
GRANT ALL ON TABLE public.suscripciones TO service_role;


--
-- Name: TABLE tenant_certificados_digitales; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.tenant_certificados_digitales TO anon;
GRANT ALL ON TABLE public.tenant_certificados_digitales TO authenticated;
GRANT ALL ON TABLE public.tenant_certificados_digitales TO service_role;


--
-- Name: COLUMN tenant_certificados_digitales.id; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT(id) ON TABLE public.tenant_certificados_digitales TO authenticated;


--
-- Name: COLUMN tenant_certificados_digitales.tenant_id; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT(tenant_id) ON TABLE public.tenant_certificados_digitales TO authenticated;


--
-- Name: COLUMN tenant_certificados_digitales.titular_nombre; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT(titular_nombre) ON TABLE public.tenant_certificados_digitales TO authenticated;


--
-- Name: COLUMN tenant_certificados_digitales.titular_documento; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT(titular_documento) ON TABLE public.tenant_certificados_digitales TO authenticated;


--
-- Name: COLUMN tenant_certificados_digitales.entidad_certificadora; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT(entidad_certificadora) ON TABLE public.tenant_certificados_digitales TO authenticated;


--
-- Name: COLUMN tenant_certificados_digitales.storage_path; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT(storage_path) ON TABLE public.tenant_certificados_digitales TO authenticated;


--
-- Name: COLUMN tenant_certificados_digitales.valido_desde; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT(valido_desde) ON TABLE public.tenant_certificados_digitales TO authenticated;


--
-- Name: COLUMN tenant_certificados_digitales.valido_hasta; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT(valido_hasta) ON TABLE public.tenant_certificados_digitales TO authenticated;


--
-- Name: COLUMN tenant_certificados_digitales.activo; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT(activo) ON TABLE public.tenant_certificados_digitales TO authenticated;


--
-- Name: COLUMN tenant_certificados_digitales.created_at; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT(created_at) ON TABLE public.tenant_certificados_digitales TO authenticated;


--
-- Name: TABLE tenants; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.tenants TO anon;
GRANT ALL ON TABLE public.tenants TO authenticated;
GRANT ALL ON TABLE public.tenants TO service_role;


--
-- Name: TABLE terminaciones; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.terminaciones TO anon;
GRANT ALL ON TABLE public.terminaciones TO authenticated;
GRANT ALL ON TABLE public.terminaciones TO service_role;


--
-- Name: TABLE tss_tasas; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.tss_tasas TO anon;
GRANT ALL ON TABLE public.tss_tasas TO authenticated;
GRANT ALL ON TABLE public.tss_tasas TO service_role;


--
-- Name: TABLE user_roles; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.user_roles TO anon;
GRANT ALL ON TABLE public.user_roles TO authenticated;
GRANT ALL ON TABLE public.user_roles TO service_role;


--
-- Name: TABLE v_cuentas_por_cobrar; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.v_cuentas_por_cobrar TO anon;
GRANT ALL ON TABLE public.v_cuentas_por_cobrar TO authenticated;
GRANT ALL ON TABLE public.v_cuentas_por_cobrar TO service_role;


--
-- Name: TABLE webhook_deliveries; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.webhook_deliveries TO anon;
GRANT ALL ON TABLE public.webhook_deliveries TO authenticated;
GRANT ALL ON TABLE public.webhook_deliveries TO service_role;


--
-- Name: TABLE webhook_endpoints; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.webhook_endpoints TO anon;
GRANT ALL ON TABLE public.webhook_endpoints TO authenticated;
GRANT ALL ON TABLE public.webhook_endpoints TO service_role;


--
-- Name: DEFAULT PRIVILEGES FOR SEQUENCES; Type: DEFAULT ACL; Schema: public; Owner: -
--

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON SEQUENCES TO postgres;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON SEQUENCES TO anon;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON SEQUENCES TO authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON SEQUENCES TO service_role;


--
-- Name: DEFAULT PRIVILEGES FOR SEQUENCES; Type: DEFAULT ACL; Schema: public; Owner: -
--



--
-- Name: DEFAULT PRIVILEGES FOR FUNCTIONS; Type: DEFAULT ACL; Schema: public; Owner: -
--

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON FUNCTIONS TO postgres;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON FUNCTIONS TO anon;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON FUNCTIONS TO authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON FUNCTIONS TO service_role;


--
-- Name: DEFAULT PRIVILEGES FOR FUNCTIONS; Type: DEFAULT ACL; Schema: public; Owner: -
--



--
-- Name: DEFAULT PRIVILEGES FOR TABLES; Type: DEFAULT ACL; Schema: public; Owner: -
--

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON TABLES TO postgres;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON TABLES TO anon;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON TABLES TO authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON TABLES TO service_role;


--
-- Name: DEFAULT PRIVILEGES FOR TABLES; Type: DEFAULT ACL; Schema: public; Owner: -
--



--
-- PostgreSQL database dump complete
--

-- ===================== Añadidos (no están en el volcado de public) =====================

-- Colas de correo (migraciones *_email_infra.sql)
SELECT pgmq.create(q) FROM unnest(ARRAY['auth_emails', 'auth_emails_dlq', 'transactional_emails', 'transactional_emails_dlq']) AS q
WHERE NOT EXISTS (SELECT 1 FROM pgmq.list_queues() l WHERE l.queue_name = q);

-- Alta de usuario (exportado del esquema auth de producción)
CREATE TRIGGER on_auth_user_created AFTER INSERT ON auth.users FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- Storage (migraciones 20260519194913 y 20260925090000; confirmar con producción, U-028)
INSERT INTO storage.buckets (id, name, public) VALUES ('tenant-assets', 'tenant-assets', false) ON CONFLICT (id) DO NOTHING;
INSERT INTO storage.buckets (id, name, public) VALUES ('certificados-digitales', 'certificados-digitales', false) ON CONFLICT (id) DO NOTHING;

CREATE POLICY "tenant_assets_select" ON storage.objects
FOR SELECT TO authenticated
USING (
  bucket_id = 'tenant-assets'
  AND (storage.foldername(name))[1] = public.current_tenant_id()::text
);

CREATE POLICY "tenant_assets_insert_admin" ON storage.objects
FOR INSERT TO authenticated
WITH CHECK (
  bucket_id = 'tenant-assets'
  AND (storage.foldername(name))[1] = public.current_tenant_id()::text
  AND public.has_role(auth.uid(), 'administrador'::public.app_role)
);

CREATE POLICY "tenant_assets_update_admin" ON storage.objects
FOR UPDATE TO authenticated
USING (
  bucket_id = 'tenant-assets'
  AND (storage.foldername(name))[1] = public.current_tenant_id()::text
  AND public.has_role(auth.uid(), 'administrador'::public.app_role)
);

CREATE POLICY "tenant_assets_delete_admin" ON storage.objects
FOR DELETE TO authenticated
USING (
  bucket_id = 'tenant-assets'
  AND (storage.foldername(name))[1] = public.current_tenant_id()::text
  AND public.has_role(auth.uid(), 'administrador'::public.app_role)
);
-- certificados-digitales: sin políticas para authenticated a propósito (solo service_role desde el servidor).

-- pg_cron (migración 20261006120000; confirmar la lista viva, U-005). 00:05 hora RD = 04:05 UTC.
SELECT cron.schedule('marcar-cuotas-vencidas', '5 4 * * *', 'SELECT public.marcar_cuotas_vencidas()');
