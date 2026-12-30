-- C4b: cuentas de usuario (B-064) y cancelación de préstamos (B-077).
--
-- 1. B-064: las 5 claves a auth.users sin ON DELETE impedían borrar la cuenta de quien figurase como autor
--    (auditoría, facturas, cobros, claves de API, certificados). Pasan a ON DELETE SET NULL: los registros se
--    conservan con el autor en blanco. La auditoría guarda además el correo del autor (usuario_email), que se
--    rellena al insertar y no depende de que la cuenta siga existiendo.
-- 2. B-077: cancelar un préstamo con saldo registra el asiento: devuelto (debe Caja o Banco) o condonado (debe
--    6.1.02.01 Sueldos y Salarios), con crédito a 1.1.02.02. Los préstamos ya no se editan ni borran a mano.

-- 1. B-064 ---------------------------------------------------------------------------------------------
ALTER TABLE public.logs_auditoria DROP CONSTRAINT IF EXISTS logs_auditoria_user_id_fkey;
ALTER TABLE public.logs_auditoria ADD CONSTRAINT logs_auditoria_user_id_fkey
  FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE SET NULL;
ALTER TABLE public.facturas DROP CONSTRAINT IF EXISTS facturas_created_by_fkey;
ALTER TABLE public.facturas ADD CONSTRAINT facturas_created_by_fkey
  FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL;
ALTER TABLE public.cobros DROP CONSTRAINT IF EXISTS cobros_created_by_fkey;
ALTER TABLE public.cobros ADD CONSTRAINT cobros_created_by_fkey
  FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL;
ALTER TABLE public.api_keys DROP CONSTRAINT IF EXISTS api_keys_created_by_fkey;
ALTER TABLE public.api_keys ADD CONSTRAINT api_keys_created_by_fkey
  FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL;
ALTER TABLE public.tenant_certificados_digitales DROP CONSTRAINT IF EXISTS tenant_certificados_digitales_created_by_fkey;
ALTER TABLE public.tenant_certificados_digitales ADD CONSTRAINT tenant_certificados_digitales_created_by_fkey
  FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL;

ALTER TABLE public.logs_auditoria ADD COLUMN IF NOT EXISTS usuario_email text;

CREATE OR REPLACE FUNCTION public.fn_auditoria_email()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
BEGIN
  IF NEW.user_id IS NOT NULL AND NEW.usuario_email IS NULL THEN
    SELECT u.email INTO NEW.usuario_email FROM auth.users u WHERE u.id = NEW.user_id;
  END IF;
  RETURN NEW;
END $function$;
REVOKE ALL ON FUNCTION public.fn_auditoria_email() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_auditoria_email ON public.logs_auditoria;
CREATE TRIGGER trg_auditoria_email BEFORE INSERT ON public.logs_auditoria
  FOR EACH ROW EXECUTE FUNCTION public.fn_auditoria_email();

UPDATE public.logs_auditoria l SET usuario_email = u.email
  FROM auth.users u WHERE u.id = l.user_id AND l.usuario_email IS NULL;

-- 2. B-077 ---------------------------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.cancelar_prestamo_empleado(_prestamo_id uuid, _forma text, _cuenta_pago_id uuid DEFAULT NULL, _fecha date DEFAULT NULL)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE _tenant uuid; _user uuid; _p RECORD; _emp RECORD; _c_prest uuid; _c_debe uuid; _asiento uuid; _saldo numeric(14,2);
BEGIN
  IF NOT (public.has_role(auth.uid(), 'administrador') OR public.has_role(auth.uid(), 'contador')) THEN RAISE EXCEPTION 'Sin permiso'; END IF;
  _user := auth.uid();
  _tenant := public.current_tenant_id();
  IF _tenant IS NULL THEN RAISE EXCEPTION 'Sin tenant'; END IF;
  SELECT * INTO _p FROM public.prestamos_empleado WHERE id = _prestamo_id AND tenant_id = _tenant FOR UPDATE;
  IF _p IS NULL THEN RAISE EXCEPTION 'Préstamo no encontrado'; END IF;
  IF _p.estado <> 'activo' THEN RAISE EXCEPTION 'El préstamo no está activo'; END IF;
  _saldo := round(coalesce(_p.saldo, 0), 2);

  IF _saldo > 0 THEN
    IF _forma = 'devuelto' THEN
      SELECT id INTO _c_debe FROM public.cuentas_contables
        WHERE id = _cuenta_pago_id AND tenant_id = _tenant AND codigo LIKE '1.1.01.%' AND es_movimiento;
      IF _c_debe IS NULL THEN RAISE EXCEPTION 'Elige la cuenta de caja o banco donde entra el dinero'; END IF;
    ELSIF _forma = 'condonado' THEN
      SELECT id INTO _c_debe FROM public.cuentas_contables WHERE tenant_id = _tenant AND codigo = '6.1.02.01';
      IF _c_debe IS NULL THEN RAISE EXCEPTION 'Falta la cuenta 6.1.02.01 Sueldos y Salarios'; END IF;
    ELSE
      RAISE EXCEPTION 'Indica si el saldo se devolvió o se condona';
    END IF;
    SELECT id INTO _c_prest FROM public.cuentas_contables WHERE tenant_id = _tenant AND codigo = '1.1.02.02';
    IF _c_prest IS NULL THEN RAISE EXCEPTION 'Falta la cuenta 1.1.02.02 Préstamos a Empleados'; END IF;
    SELECT nombres, apellidos INTO _emp FROM public.empleados WHERE id = _p.empleado_id;

    INSERT INTO public.asientos_contables (tenant_id, fecha, concepto, origen, origen_id, total_debito, total_credito)
    VALUES (_tenant, COALESCE(_fecha, CURRENT_DATE),
      CASE WHEN _forma = 'devuelto' THEN 'Devolución de préstamo de ' ELSE 'Condonación de préstamo de ' END || _emp.nombres || ' ' || _emp.apellidos,
      'prestamo', _p.id, _saldo, _saldo)
    RETURNING id INTO _asiento;
    INSERT INTO public.asiento_lineas (tenant_id, asiento_id, cuenta_id, debito, credito, descripcion) VALUES
      (_tenant, _asiento, _c_debe, _saldo, 0, CASE WHEN _forma = 'devuelto' THEN 'Saldo devuelto por el empleado' ELSE 'Saldo condonado' END),
      (_tenant, _asiento, _c_prest, 0, _saldo, 'Cancelación del préstamo');
  END IF;

  UPDATE public.prestamos_empleado SET estado = 'cancelado', saldo = 0 WHERE id = _p.id;

  INSERT INTO public.logs_auditoria (tenant_id, user_id, accion, tabla_afectada, registro_id, detalles)
  VALUES (_tenant, _user, 'cancelar_prestamo', 'prestamos_empleado', _p.id,
    jsonb_build_object('saldo', _saldo, 'forma', CASE WHEN _saldo > 0 THEN _forma END, 'asiento_id', _asiento));
  RETURN _asiento;
END $function$;
REVOKE ALL ON FUNCTION public.cancelar_prestamo_empleado(uuid, text, uuid, date) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.cancelar_prestamo_empleado(uuid, text, uuid, date) TO authenticated;

-- los préstamos solo cambian con las funciones (alta, nómina y cancelación)
REVOKE UPDATE, DELETE ON public.prestamos_empleado FROM authenticated, anon;

NOTIFY pgrst, 'reload schema';
