-- B-015 (crítico): registrar_pago_gasto no comprobaba ni la sesión, ni la empresa, ni el rol.
--
-- Antes: cualquier llamada (incluso con el rol anon, sin cuenta) podía registrar un pago sobre
-- un gasto de cualquier empresa conociendo su UUID, y con una cuenta de pago de otra empresa.
-- La función es SECURITY DEFINER, así que la RLS de gastos/pagos_gasto no la protegía.
--
-- Ahora la función aplica las mismas reglas que la RLS de gastos y pagos_gasto
-- (gastos_manage / pgasto_manage):
--   - sesión obligatoria (auth.uid()),
--   - el gasto debe ser de la empresa actual (current_tenant_id(), que además respeta la 2FA),
--   - rol administrador o contador en esa empresa,
--   - la cuenta de pago debe pertenecer a la misma empresa,
--   - monto mayor que cero (la UI ya lo exige).
-- La lógica contable (asiento, pagos_gasto, estado del gasto) no cambia.
-- Un gasto de otra empresa devuelve el mismo error que uno inexistente, para no revelar que existe.

CREATE OR REPLACE FUNCTION public.registrar_pago_gasto(_gasto_id uuid, _monto numeric, _cuenta_pago_id uuid, _fecha date, _metodo text)
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
  g RECORD;
  v_asiento_id uuid;
  v_pago_id uuid;
  v_cuenta_prov uuid;
  v_nuevo_pagado numeric;
  v_user uuid;
  v_tenant uuid;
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
  VALUES (g.tenant_id, g.id, _fecha, _monto, _cuenta_pago_id, _metodo, v_asiento_id, v_user)
  RETURNING id INTO v_pago_id;

  UPDATE gastos SET monto_pagado = v_nuevo_pagado,
    estado = CASE WHEN v_nuevo_pagado >= total - 0.01 THEN 'pagado'::estado_gasto ELSE 'pendiente'::estado_gasto END
  WHERE id = g.id;

  RETURN v_pago_id;
END; $$;

-- Sin ejecución para usuarios no autenticados. Quedan authenticated (la app) y service_role.
REVOKE ALL ON FUNCTION public.registrar_pago_gasto(uuid, numeric, uuid, date, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.registrar_pago_gasto(uuid, numeric, uuid, date, text) TO authenticated, service_role;
