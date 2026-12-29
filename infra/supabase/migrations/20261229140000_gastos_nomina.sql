-- C3: gastos, contabilidad y nómina (B-048, B-012, B-013, B-060). Generada de las definiciones vigentes.
-- Decisiones del usuario (2026-12-29): cuenta 1.1.02.02 Préstamos a Empleados con asiento al conceder el préstamo;
-- preaviso y cesantía según los arts. 76 y 80 del Código de Trabajo. Recuento en producción: sin asientos de nómina
-- descuadrados, préstamos, terminaciones ni gastos pagados de más (no hay datos que reparar).

-- B-013: cuenta de préstamos en todas las empresas y en las nuevas
INSERT INTO public.cuentas_contables (tenant_id, codigo, nombre, tipo, nivel, es_movimiento, parent_id)
SELECT t.id, '1.1.02.02', 'Préstamos a Empleados', 'activo', 4, true,
       (SELECT p.id FROM public.cuentas_contables p WHERE p.tenant_id = t.id AND p.codigo = '1.1.02')
FROM public.tenants t
WHERE EXISTS (SELECT 1 FROM public.cuentas_contables c WHERE c.tenant_id = t.id)
  AND NOT EXISTS (SELECT 1 FROM public.cuentas_contables c WHERE c.tenant_id = t.id AND c.codigo = '1.1.02.02');

CREATE OR REPLACE FUNCTION public.seed_tenant_defaults(_tenant_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
    (_tenant_id, '1.1.02.02', 'Préstamos a Empleados', 'activo', 4, true),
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
END $function$
;

ALTER TABLE public.prestamos_empleado ADD COLUMN IF NOT EXISTS asiento_id uuid REFERENCES public.asientos_contables(id) ON DELETE SET NULL;
ALTER TABLE public.nominas ADD COLUMN IF NOT EXISTS aviso_isr text;

CREATE OR REPLACE FUNCTION public.registrar_prestamo_empleado(_empleado_id uuid, _monto numeric, _cuota numeric, _fecha date, _cuenta_pago_id uuid, _descontar_en_nomina boolean DEFAULT true, _notas text DEFAULT NULL)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE _tenant uuid; _user uuid; _emp RECORD; _c_prest uuid; _asiento uuid; _id uuid;
BEGIN
  -- C3 (B-013): el préstamo sale de caja o banco y queda como cuenta por cobrar al empleado
  IF NOT (public.has_role(auth.uid(), 'administrador') OR public.has_role(auth.uid(), 'contador')) THEN RAISE EXCEPTION 'Sin permiso'; END IF;
  _user := auth.uid();
  _tenant := public.current_tenant_id();
  IF _tenant IS NULL THEN RAISE EXCEPTION 'Sin tenant'; END IF;
  SELECT * INTO _emp FROM public.empleados WHERE id = _empleado_id AND tenant_id = _tenant;
  IF _emp IS NULL THEN RAISE EXCEPTION 'Empleado no encontrado'; END IF;
  IF _emp.estado <> 'activo' THEN RAISE EXCEPTION 'El empleado no está activo'; END IF;
  IF _monto IS NULL OR _monto <= 0 THEN RAISE EXCEPTION 'El monto debe ser mayor que cero'; END IF;
  IF _cuota IS NULL OR _cuota <= 0 OR _cuota > _monto THEN RAISE EXCEPTION 'La cuota debe ser mayor que cero y no superar el monto'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.cuentas_contables WHERE id = _cuenta_pago_id AND tenant_id = _tenant AND codigo LIKE '1.1.01.%' AND es_movimiento) THEN
    RAISE EXCEPTION 'Elige la cuenta de caja o banco de la que sale el dinero';
  END IF;
  SELECT id INTO _c_prest FROM public.cuentas_contables WHERE tenant_id = _tenant AND codigo = '1.1.02.02';
  IF _c_prest IS NULL THEN RAISE EXCEPTION 'Falta la cuenta 1.1.02.02 Préstamos a Empleados'; END IF;

  INSERT INTO public.asientos_contables (tenant_id, fecha, concepto, origen, total_debito, total_credito)
  VALUES (_tenant, COALESCE(_fecha, CURRENT_DATE), 'Préstamo a ' || _emp.nombres || ' ' || _emp.apellidos, 'prestamo', round(_monto, 2), round(_monto, 2))
  RETURNING id INTO _asiento;
  INSERT INTO public.asiento_lineas (tenant_id, asiento_id, cuenta_id, debito, credito, descripcion) VALUES
    (_tenant, _asiento, _c_prest, round(_monto, 2), 0, 'Préstamo a empleado'),
    (_tenant, _asiento, _cuenta_pago_id, 0, round(_monto, 2), 'Entrega del préstamo');

  INSERT INTO public.prestamos_empleado (tenant_id, empleado_id, fecha_inicio, monto_original, saldo, cuota, descontar_en_nomina, notas, created_by, asiento_id)
  VALUES (_tenant, _empleado_id, COALESCE(_fecha, CURRENT_DATE), round(_monto, 2), round(_monto, 2), round(_cuota, 2), COALESCE(_descontar_en_nomina, true), _notas, _user, _asiento)
  RETURNING id INTO _id;
  UPDATE public.asientos_contables SET origen_id = _id WHERE id = _asiento;

  INSERT INTO public.logs_auditoria (tenant_id, user_id, accion, tabla_afectada, registro_id, detalles)
  VALUES (_tenant, _user, 'registrar_prestamo', 'prestamos_empleado', _id, jsonb_build_object('monto', _monto, 'cuota', _cuota));
  RETURN _id;
END $function$
;
REVOKE ALL ON FUNCTION public.registrar_prestamo_empleado(uuid, numeric, numeric, date, uuid, boolean, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.registrar_prestamo_empleado(uuid, numeric, numeric, date, uuid, boolean, text) TO authenticated;
-- los préstamos se crean solo con la función (con su asiento)
REVOKE INSERT ON public.prestamos_empleado FROM authenticated, anon;

-- B-060: año de escala disponible (el pedido o, si falta, el más reciente anterior; si no, el más reciente)
CREATE OR REPLACE FUNCTION public.anio_escala_isr(_tenant uuid, _anio int)
 RETURNS int
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  SELECT COALESCE(
    (SELECT max(anio) FROM public.isr_escalas WHERE tenant_id = _tenant AND anio <= _anio),
    (SELECT max(anio) FROM public.isr_escalas WHERE tenant_id = _tenant));
$function$
;
REVOKE ALL ON FUNCTION public.anio_escala_isr(uuid, int) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.anio_escala_isr(uuid, int) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.calcular_isr_mensual(_tenant uuid, _gravable_mensual numeric, _anio int)
 RETURNS numeric
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE _gravable_anual numeric; _tramo RECORD; _escala int;
BEGIN
  _escala := public.anio_escala_isr(_tenant, _anio);
  IF _escala IS NULL THEN RETURN 0; END IF;
  _gravable_anual := _gravable_mensual * 12;
  SELECT * INTO _tramo FROM public.isr_escalas
    WHERE tenant_id = _tenant AND anio = _escala
      AND _gravable_anual >= desde AND (hasta IS NULL OR _gravable_anual <= hasta)
    ORDER BY tramo DESC LIMIT 1;
  IF _tramo IS NULL THEN RETURN 0; END IF;
  RETURN ROUND((_tramo.cuota_fija + ((_gravable_anual - _tramo.desde) * _tramo.tasa)) / 12.0, 2);
END $function$
;
REVOKE ALL ON FUNCTION public.calcular_isr_mensual(uuid, numeric, int) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.calcular_isr_mensual(uuid, numeric, int) TO service_role;

-- la versión de dos parámetros (año en curso) se mantiene y ahora también usa la escala más reciente si falta la del año
CREATE OR REPLACE FUNCTION public.calcular_isr_mensual(_tenant uuid, _gravable_mensual numeric)
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  SELECT public.calcular_isr_mensual(_tenant, _gravable_mensual, EXTRACT(YEAR FROM CURRENT_DATE)::int);
$function$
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
  _count integer := 0; _anio int; _anio_escala int;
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

  -- C3 (B-060): la escala es la del año del período (no la de hoy); si falta, la más reciente y se avisa
  _anio := EXTRACT(YEAR FROM _nom.periodo_fin)::int;
  _anio_escala := public.anio_escala_isr(_tenant, _anio);
  IF _anio_escala IS NULL THEN RAISE EXCEPTION 'No hay escala de ISR configurada'; END IF;
  UPDATE nominas SET aviso_isr = CASE WHEN _anio_escala <> _anio
    THEN format('No hay escala de ISR de %s: se usó la de %s. Cárgala cuando la publique la DGII y vuelve a procesar.', _anio, _anio_escala) END
    WHERE id = _nomina_id;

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
    _isr := ROUND(public.calcular_isr_mensual(_tenant, _base_isr, _anio_escala) * _factor, 2);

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
  _tot_tss_total numeric; _tot_prest numeric; _c_prest uuid;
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
    COALESCE(SUM(isr),0), COALESCE(SUM(neto_pagar),0), COALESCE(SUM(otras_deducciones),0)
  INTO _tot_bruto, _tot_tss_pat, _tot_infotep, _tot_sfs_e, _tot_afp_e, _tot_isr, _tot_neto, _tot_prest
  FROM nomina_detalle WHERE nomina_id = _nomina_id;

  IF _tot_bruto = 0 THEN RAISE EXCEPTION 'La nómina no tiene empleados procesados'; END IF;
  _tot_tss_total := _tot_tss_pat + _tot_sfs_e + _tot_afp_e;

  SELECT id INTO _c_sueldo FROM cuentas_contables WHERE tenant_id=_tenant AND codigo='6.1.02.01';
  SELECT id INTO _c_tss_gasto FROM cuentas_contables WHERE tenant_id=_tenant AND codigo='6.1.02.02';
  SELECT id INTO _c_infotep_gasto FROM cuentas_contables WHERE tenant_id=_tenant AND codigo='6.1.02.03';
  SELECT id INTO _c_sueldo_pag FROM cuentas_contables WHERE tenant_id=_tenant AND codigo='2.1.03.01';
  SELECT id INTO _c_tss_pag FROM cuentas_contables WHERE tenant_id=_tenant AND codigo='2.1.03.02';
  SELECT id INTO _c_isr_pag FROM cuentas_contables WHERE tenant_id=_tenant AND codigo='2.1.03.03';
  SELECT id INTO _c_prest FROM cuentas_contables WHERE tenant_id=_tenant AND codigo='1.1.02.02';
  IF _tot_prest > 0 AND _c_prest IS NULL THEN RAISE EXCEPTION 'Falta la cuenta 1.1.02.02 Préstamos a Empleados'; END IF;

  INSERT INTO asientos_contables(tenant_id, fecha, concepto, origen, origen_id, total_debito, total_credito)
  VALUES (_tenant, _nom.fecha_pago, 'Nomina ' || _nom.nombre, 'nomina', _nomina_id,
          _tot_bruto + _tot_tss_pat + _tot_infotep, _tot_neto + _tot_tss_total + _tot_isr + _tot_infotep + _tot_prest)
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
  -- C3 (B-013): la cuota del préstamo descontada reduce lo que el empleado debe (antes el asiento quedaba descuadrado)
  IF _tot_prest > 0 THEN INSERT INTO asiento_lineas(tenant_id, asiento_id, cuenta_id, debito, credito, descripcion)
    VALUES (_tenant, _asiento_id, _c_prest, 0, _tot_prest, 'Cuotas de préstamos a empleados'); END IF;

  UPDATE nominas SET estado='cerrada', asiento_id=_asiento_id WHERE id=_nomina_id;
  PERFORM public.aplicar_pago_prestamos_nomina(_nomina_id);

  INSERT INTO logs_auditoria(tenant_id, user_id, accion, tabla_afectada, registro_id, detalles)
  VALUES (_tenant, _user, 'Cierre de Nomina', 'nominas', _nomina_id,
          jsonb_build_object('nombre', _nom.nombre, 'neto', _tot_neto));
  RETURN _asiento_id;
END $function$
;

CREATE OR REPLACE FUNCTION public.calcular_prestaciones(_empleado_id uuid, _motivo motivo_terminacion, _fecha_salida date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  _tenant uuid; _emp RECORD; _anios numeric; _dia numeric;
  _preaviso_d int := 0; _cesantia_d int := 0;
  _preaviso_m numeric := 0; _cesantia_m numeric := 0;
  _vac_dias numeric := 0; _vac_m numeric := 0;
  _reg_m numeric := 0; _meses_trab numeric;
BEGIN
  IF NOT (public.has_role(auth.uid(), 'administrador') OR public.has_role(auth.uid(), 'contador')) THEN RAISE EXCEPTION 'Sin permiso'; END IF;
  _tenant := public.current_tenant_id();  -- C3: con la comprobación de 2FA, como las demás
  SELECT * INTO _emp FROM empleados WHERE id = _empleado_id AND tenant_id = _tenant;
  IF _emp IS NULL THEN RAISE EXCEPTION 'Empleado no encontrado'; END IF;
  IF _fecha_salida IS NULL OR _fecha_salida < _emp.fecha_ingreso THEN RAISE EXCEPTION 'La fecha de salida no puede ser anterior al ingreso'; END IF;

  -- C3 (B-012): date - date es integer (días); antes fallaba siempre con EXTRACT(EPOCH ...)
  _anios := (_fecha_salida - _emp.fecha_ingreso)::numeric / 365.25;
  _dia := _emp.salario_base / 23.83;

  IF _motivo IN ('desahucio','despido_justificado','mutuo_acuerdo') THEN
    -- C3 (B-012, decisión del usuario): Código de Trabajo art. 76 (preaviso) y art. 80 (cesantía);
    -- con menos de 3 meses no corresponde ninguno de los dos
    IF _motivo = 'desahucio' THEN
      IF _anios < 0.25 THEN _preaviso_d := 0;
      ELSIF _anios < 0.5 THEN _preaviso_d := 7;
      ELSIF _anios < 1 THEN _preaviso_d := 14;
      ELSE _preaviso_d := 28; END IF;
    END IF;
    IF _motivo = 'desahucio' OR _motivo = 'mutuo_acuerdo' THEN
      IF _anios < 0.25 THEN _cesantia_d := 0;
      ELSIF _anios < 0.5 THEN _cesantia_d := 6;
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
  SELECT * INTO _emp FROM empleados WHERE id = _empleado_id AND tenant_id = _tenant;
  IF _emp.estado = 'terminado' THEN RAISE EXCEPTION 'El empleado ya tiene una terminación registrada'; END IF;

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

CREATE OR REPLACE FUNCTION public.registrar_pago_gasto(_gasto_id uuid, _monto numeric, _cuenta_pago_id uuid, _fecha date, _metodo text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  g RECORD;
  v_asiento_id uuid;
  v_pago_id uuid;
  v_cuenta_prov uuid;
  v_nuevo_pagado numeric;
  v_user uuid;
  v_tenant uuid;
  v_neto numeric;
BEGIN
  v_user := auth.uid();
  IF v_user IS NULL THEN RAISE EXCEPTION 'No autenticado'; END IF;

  v_tenant := public.current_tenant_id();
  IF v_tenant IS NULL THEN RAISE EXCEPTION 'Sin tenant'; END IF;

  IF NOT (public.has_role(v_user, 'administrador') OR public.has_role(v_user, 'contador')) THEN
    RAISE EXCEPTION 'Sin permiso para registrar pagos de gastos';
  END IF;

  IF _monto IS NULL OR _monto <= 0 THEN RAISE EXCEPTION 'Monto inválido'; END IF;

  SELECT * INTO g FROM gastos WHERE id = _gasto_id AND tenant_id = v_tenant;
  IF g IS NULL THEN RAISE EXCEPTION 'Gasto no encontrado'; END IF;
  IF g.estado = 'anulado' THEN RAISE EXCEPTION 'Gasto anulado'; END IF;

  IF NOT EXISTS (SELECT 1 FROM cuentas_contables WHERE id = _cuenta_pago_id AND tenant_id = v_tenant) THEN
    RAISE EXCEPTION 'Cuenta de pago no encontrada';
  END IF;

  -- C3 (B-048): al proveedor se le debe el neto; las retenciones se pagan a la DGII
  v_neto := g.total - COALESCE(g.itbis_retenido, 0) - COALESCE(g.isr_retenido, 0);
  v_nuevo_pagado := g.monto_pagado + _monto;
  IF v_nuevo_pagado > v_neto + 0.01 THEN
    RAISE EXCEPTION 'El pago excede el saldo neto del proveedor (%)', round(greatest(v_neto - g.monto_pagado, 0), 2);
  END IF;

  v_cuenta_prov := get_cuenta_id(g.tenant_id, '2.1.01.01');

  INSERT INTO asientos_contables (tenant_id, fecha, concepto, origen, origen_id, total_debito, total_credito)
  VALUES (g.tenant_id, _fecha, 'Pago gasto: ' || g.concepto, 'pago_gasto', g.id, _monto, _monto)
  RETURNING id INTO v_asiento_id;

  INSERT INTO asiento_lineas (asiento_id, tenant_id, cuenta_id, debito, credito, descripcion)
  VALUES (v_asiento_id, g.tenant_id, v_cuenta_prov, _monto, 0, 'Pago a proveedor');
  INSERT INTO asiento_lineas (asiento_id, tenant_id, cuenta_id, debito, credito, descripcion)
  VALUES (v_asiento_id, g.tenant_id, _cuenta_pago_id, 0, _monto, COALESCE(_metodo,'Pago'));

  INSERT INTO pagos_gasto (tenant_id, gasto_id, fecha, monto, cuenta_pago_id, metodo, asiento_id, created_by)
  VALUES (g.tenant_id, g.id, _fecha, _monto, _cuenta_pago_id, _metodo, v_asiento_id, v_user)
  RETURNING id INTO v_pago_id;

  UPDATE gastos SET monto_pagado = v_nuevo_pagado,
    estado = CASE WHEN v_nuevo_pagado >= v_neto - 0.01 THEN 'pagado'::estado_gasto ELSE 'pendiente'::estado_gasto END
  WHERE id = g.id;

  RETURN v_pago_id;
END; $function$
;

CREATE OR REPLACE FUNCTION public.registrar_gasto(_gasto_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  g RECORD;
  v_asiento_id uuid;
  v_cuenta_itbis_adel uuid;
  v_cuenta_itbis_ret uuid;
  v_cuenta_isr_ret uuid;
  v_cuenta_prov uuid;
  v_neto numeric;
  v_user uuid;
  v_tenant uuid;
BEGIN
  v_user := auth.uid();
  IF v_user IS NULL THEN RAISE EXCEPTION 'No autenticado'; END IF;
  v_tenant := public.current_tenant_id();
  IF v_tenant IS NULL THEN RAISE EXCEPTION 'Sin tenant'; END IF;
  IF NOT (public.has_role(v_user, 'administrador') OR public.has_role(v_user, 'contador')) THEN
    RAISE EXCEPTION 'Sin permiso para registrar gastos';
  END IF;

  SELECT * INTO g FROM gastos WHERE id = _gasto_id AND tenant_id = v_tenant;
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
    UPDATE gastos SET asiento_id = v_asiento_id, estado = 'pagado', monto_pagado = v_neto WHERE id = g.id;  -- C3 (B-048): mismo criterio que los pagos
  ELSE
    INSERT INTO asiento_lineas (asiento_id, tenant_id, cuenta_id, debito, credito, descripcion)
    VALUES (v_asiento_id, g.tenant_id, v_cuenta_prov, 0, v_neto, 'Cuenta por pagar');
    UPDATE gastos SET asiento_id = v_asiento_id WHERE id = g.id;
  END IF;

  RETURN v_asiento_id;
END; $function$
;

NOTIFY pgrst, 'reload schema';
