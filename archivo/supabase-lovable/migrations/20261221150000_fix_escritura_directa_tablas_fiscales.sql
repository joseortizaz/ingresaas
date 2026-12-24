-- B-061 (alta): escritura directa en tablas fiscales y contables sin pasar por las RPC.
-- Las políticas RLS permitían INSERT/UPDATE/DELETE por PostgREST con la sesión del usuario:
-- un agente podía cambiar total, estado y NCF de una factura emitida o insertar cobros sin
-- asiento; un contador podía borrar facturas emitidas (cascada a cobros) y líneas de asiento.
--
-- Corrección: se retiran a anon y authenticated los privilegios de escritura en estas tablas.
-- La lectura (SELECT) y las políticas no cambian. Las RPC (SECURITY DEFINER, dueño postgres),
-- sus disparadores y el servidor (service_role) siguen escribiendo con normalidad.
-- Única escritura directa que usa la UI: facturas.nueva.tsx guarda fecha_vencimiento después
-- de crear_factura / actualizar_factura; se conserva solo esa columna.

DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY[
    'public.facturas',
    'public.factura_lineas',
    'public.factura_cuotas',
    'public.cobros',
    'public.asientos_contables',
    'public.asiento_lineas',
    'public.movimientos_inventario'
  ] LOOP
    IF to_regclass(t) IS NULL THEN
      RAISE NOTICE 'Se omite % (no existe en esta base)', t;
      CONTINUE;
    END IF;
    EXECUTE format('REVOKE INSERT, UPDATE, DELETE, TRUNCATE ON TABLE %s FROM anon, authenticated', t);
  END LOOP;
END $$;

-- facturas.nueva.tsx: UPDATE facturas SET fecha_vencimiento = ... (la política de UPDATE sigue aplicando).
GRANT UPDATE (fecha_vencimiento) ON TABLE public.facturas TO authenticated;
