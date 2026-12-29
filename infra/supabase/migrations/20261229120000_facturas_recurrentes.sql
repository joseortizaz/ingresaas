-- C2d: las facturas recurrentes se emiten de verdad (B-031). Antes el generador solo adelantaba la fecha.
-- Decisiones del usuario (2026-12-29): emisión automática cada día a las 6:00 de RD (10:00 UTC) más el botón
-- "Ejecutar pendientes"; una plantilla atrasada emite UNA factura con fecha de hoy y salta al siguiente periodo
-- futuro; sin correo automático. Cada plantilla se procesa por separado: si falla (NCF agotado, cliente, líneas),
-- se guarda el error, no avanza y se reintenta al día siguiente.

ALTER TABLE public.facturas_recurrentes
  ADD COLUMN IF NOT EXISTS ultima_emision date,
  ADD COLUMN IF NOT EXISTS ultima_factura_id uuid REFERENCES public.facturas(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS ultimo_error text;

CREATE OR REPLACE FUNCTION public.generar_facturas_recurrentes()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  _rec RECORD; _lineas jsonb; _cuotas jsonb; _factura_id uuid; _count integer := 0;
  _interval interval; _proxima date; _i integer;
  _subtotal numeric; _itbis numeric; _total numeric; _cuota numeric; _venc date;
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
      _total := _subtotal - public.calcular_descuento_abs(_subtotal, _rec.tipo_descuento, _rec.descuento_valor) + _itbis;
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
END $function$;

REVOKE ALL ON FUNCTION public.generar_facturas_recurrentes() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.generar_facturas_recurrentes() TO authenticated, service_role;

-- Emisión automática diaria, 6:00 de RD (UTC−4)
SELECT cron.unschedule(jobid) FROM cron.job WHERE jobname = 'emitir-facturas-recurrentes';
SELECT cron.schedule('emitir-facturas-recurrentes', '0 10 * * *', 'SELECT public.generar_facturas_recurrentes()');
