-- B-018 (crítico): funciones internas SECURITY DEFINER ejecutables por cualquiera (anon).
-- B-019 (crítico): editar_cobro / anular_cobro no comprobaban la empresa.
--
-- B-018. Supabase concede EXECUTE a anon y authenticated en toda función de public, y PostgREST
-- las publica en /rest/v1/rpc/<función> con la clave pública de la app. Las funciones siguientes
-- solo las llama el servidor con service_role, otras funciones SQL, disparadores o pg_cron
-- (que se ejecutan con los privilegios del dueño de la función), así que se cierra la ejecución
-- a PUBLIC, anon y authenticated. service_role conserva el permiso.
-- Sin cuenta ya no se puede leer ni encolar correo, crear facturas o cobros en otra empresa,
-- emitir webhooks, consumir NCF ni leer los correos de los super admin.
--
-- No se tocan las funciones que usan las políticas RLS (current_tenant_id, has_role,
-- is_super_admin) ni las RPC que llama la UI con la sesión del usuario.

DO $$
DECLARE f text;
BEGIN
  FOREACH f IN ARRAY ARRAY[
    -- correo (cola pgmq): solo servidor (service_role) y pg_cron
    'public.enqueue_email(text, jsonb)',
    'public.read_email_batch(text, integer, integer)',
    'public.delete_email(text, bigint)',
    'public.move_to_dlq(text, text, bigint, jsonb)',
    'public.email_queue_dispatch()',
    -- API pública v1: solo servidor con supabaseAdmin (service_role)
    'public.crear_factura_api(uuid, uuid, public.tipo_ncf, public.condicion_pago, date, public.tipo_descuento, numeric, jsonb, jsonb)',
    'public.registrar_cobro_api(uuid, uuid, numeric, text, date, uuid, text)',
    'public.verify_api_key(text)',
    -- uso interno desde SQL, disparadores o pg_cron
    'public.emit_webhook(uuid, text, jsonb)',
    'public.siguiente_ncf_libre(uuid, public.tipo_ncf)',
    'public.get_cuenta_id(uuid, text)',
    'public.recalcular_cuotas_factura(uuid)',
    'public.seed_tenant_defaults(uuid)',
    'public.seed_nomina_defaults(uuid)',
    'public.marcar_cuotas_vencidas()',
    'public.calcular_isr_mensual(uuid, numeric)',
    -- sin llamador en el código ni en SQL
    'public.get_super_admin_emails()'
  ] LOOP
    IF to_regprocedure(f) IS NULL THEN
      RAISE NOTICE 'Se omite % (no existe en esta base)', f;
      CONTINUE;
    END IF;
    EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC, anon, authenticated', f);
    EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO service_role', f);
  END LOOP;
END $$;

-- La UI la llama con sesión ("Ejecutar pendientes"): solo se cierra a anon.
-- Su alcance entre empresas se trata en B-020.
REVOKE ALL ON FUNCTION public.generar_facturas_recurrentes() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.generar_facturas_recurrentes() TO authenticated, service_role;

-- B-019. La misma lógica que en producción, más: sesión obligatoria, cobro de la empresa actual
-- (current_tenant_id(), respeta la 2FA) y banco de la misma empresa. Un cobro de otra empresa
-- responde "Cobro no encontrado", igual que uno inexistente.
-- NO se añade chequeo de rol: el menú da Cobros a administrador y agente_facturacion, y añadirlo
-- cambiaría el comportamiento (se trata en B-014).
-- El asiento sigue buscando las cuentas '1101'/'1102', que no existen: es un fallo previo (B-021)
-- que se conserva aquí a propósito, porque este arreglo es solo de seguridad.

CREATE OR REPLACE FUNCTION public.editar_cobro(_cobro_id uuid, _monto numeric, _fecha date, _metodo text, _banco_id uuid, _nota text)
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
  _cobro public.cobros%ROWTYPE;
  _fact public.facturas%ROWTYPE;
  _tenant uuid; _user uuid := auth.uid();
  _antes jsonb; _despues jsonb;
  _cuenta_caja uuid; _cuenta_cxc uuid; _nuevo_asiento uuid;
  _tenant_actual uuid;
BEGIN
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
END; $$;

CREATE OR REPLACE FUNCTION public.anular_cobro(_cobro_id uuid, _motivo text)
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
  _cobro public.cobros%ROWTYPE;
  _user uuid := auth.uid();
  _antes jsonb; _asiento_old uuid;
  _tenant_actual uuid;
BEGIN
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
END; $$;

-- Las dos funciones de cobro las usa la UI con sesión: sin anon.
REVOKE ALL ON FUNCTION public.editar_cobro(uuid, numeric, date, text, uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.editar_cobro(uuid, numeric, date, text, uuid, text) TO authenticated, service_role;
REVOKE ALL ON FUNCTION public.anular_cobro(uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.anular_cobro(uuid, text) TO authenticated, service_role;

-- registrar_gasto: no comprobaba ni la sesión ni la empresa (anon u otra empresa podían crear el
-- asiento de un gasto ajeno sin asiento). Misma lógica, más las reglas de la RLS de gastos
-- (gastos_manage): sesión, empresa actual y rol administrador o contador. Su único llamador es
-- la pantalla Gastos, visible solo para esos dos roles, así que el uso legítimo no cambia.
CREATE OR REPLACE FUNCTION public.registrar_gasto(_gasto_id uuid)
RETURNS uuid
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
    UPDATE gastos SET asiento_id = v_asiento_id, estado = 'pagado', monto_pagado = g.total WHERE id = g.id;
  ELSE
    INSERT INTO asiento_lineas (asiento_id, tenant_id, cuenta_id, debito, credito, descripcion)
    VALUES (v_asiento_id, g.tenant_id, v_cuenta_prov, 0, v_neto, 'Cuenta por pagar');
    UPDATE gastos SET asiento_id = v_asiento_id WHERE id = g.id;
  END IF;

  RETURN v_asiento_id;
END; $$;

-- Defensa en profundidad: ninguna función SECURITY DEFINER de la app necesita ser ejecutable
-- sin sesión. Se cierra a anon el resto. Todas exigen sesión o son disparadores: un disparador
-- no comprueba EXECUTE al dispararse, así que el cambio no los afecta. Se dejan abiertas
-- current_tenant_id, has_role e is_super_admin, que usan las políticas RLS.
DO $$
DECLARE f text;
BEGIN
  FOREACH f IN ARRAY ARRAY[
    'public.actualizar_conduce(uuid, uuid, date, text, text, text, text, jsonb)',
    'public.actualizar_cotizacion(uuid, uuid, date, integer, public.tipo_descuento, numeric, text, jsonb)',
    'public.actualizar_factura(uuid, uuid, public.condicion_pago, date, public.tipo_descuento, numeric, jsonb, jsonb)',
    'public.actualizar_gasto(uuid, date, uuid, text, public.tipo_ncf_compra, public.categoria_gasto_606, text, uuid, public.condicion_pago, date, numeric, numeric, numeric, numeric, numeric, uuid, text)',
    'public.anular_factura(uuid, text)',
    'public.aplicar_pago_prestamos_nomina(uuid)',
    'public.calcular_prestaciones(uuid, public.motivo_terminacion, date)',
    'public.cambiar_estado_conduce(uuid, public.estado_conduce, text, date, text)',
    'public.cerrar_factura(uuid, text)',
    'public.cerrar_nomina(uuid)',
    'public.convertir_cotizacion_a_factura(uuid, public.tipo_ncf, public.condicion_pago, jsonb)',
    'public.crear_conduce(uuid, date, text, text, text, text, jsonb, uuid)',
    'public.crear_conduce_desde_factura(uuid)',
    'public.crear_cotizacion(uuid, date, integer, public.tipo_descuento, numeric, text, jsonb)',
    'public.crear_factura(uuid, public.tipo_ncf, public.condicion_pago, date, public.tipo_descuento, numeric, jsonb, jsonb)',
    'public.facturacion_mes_actual()',
    'public.generar_ir3(integer, integer)',
    'public.generar_regalia_pascual(integer)',
    'public.procesar_nomina(uuid)',
    'public.registrar_cobro(uuid, numeric, text, date)',
    'public.registrar_cobro(uuid, numeric, text, date, uuid)',
    'public.registrar_cobro(uuid, numeric, text, date, uuid, text)',
    'public.registrar_gasto(uuid)',
    'public.registrar_movimiento_inventario(uuid, public.tipo_movimiento_inventario, numeric, text, date)',
    'public.registrar_pago_nomina(uuid, text)',
    'public.registrar_terminacion(uuid, public.motivo_terminacion, date, numeric, text)',
    -- disparadores y funciones de sistema
    'public.email_queue_wake()',
    'public.fn_descontar_stock_factura()',
    'public.fn_recalc_cuotas_por_factura()',
    'public.fn_recalc_cuotas_por_insert()',
    'public.fn_wh_cliente()',
    'public.fn_wh_cobro()',
    'public.fn_wh_factura()',
    'public.handle_new_user()',
    'public.rls_auto_enable()'
  ] LOOP
    IF to_regprocedure(f) IS NULL THEN
      RAISE NOTICE 'Se omite % (no existe en esta base)', f;
      CONTINUE;
    END IF;
    EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC, anon', f);
    EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO authenticated, service_role', f);
  END LOOP;
END $$;
