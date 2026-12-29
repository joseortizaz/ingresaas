-- C2b: claves foráneas nuevas (B-016) y sus reglas de borrado. Todo se deshace (ROLLBACK).
\set ON_ERROR_STOP 1
BEGIN;
SELECT count(*) AS claves_foraneas_en_public FROM pg_constraint c WHERE c.contype = 'f' AND c.connamespace = 'public'::regnamespace;  -- 52 antes de C2b + 38 (C2b) + 1 (C2d: ultima_factura_id)
SELECT count(*) AS tablas_sin_clave_a_tenants FROM information_schema.columns col
 WHERE col.table_schema = 'public' AND col.column_name = 'tenant_id'
   AND col.table_name IN (SELECT table_name FROM information_schema.tables WHERE table_schema = 'public' AND table_type = 'BASE TABLE')
   AND NOT EXISTS (SELECT 1 FROM pg_constraint k JOIN pg_attribute a ON a.attrelid = k.conrelid AND a.attnum = ANY (k.conkey)
                    WHERE k.contype = 'f' AND k.conrelid = ('public.' || col.table_name)::regclass AND a.attname = 'tenant_id');

CREATE TEMP TABLE _r (n int, caso text, resultado text);
DO $$
DECLARE
  t uuid := (SELECT tenant_id FROM public.profiles WHERE id = 'a0000000-0000-4000-8000-000000000001');
  prod uuid; emp uuid; nuevo uuid; res text; n1 int; n2 int;
BEGIN
  -- 1. empresa nueva con su configuración: al borrarla se borran sus tramos de ISR y tasas TSS (antes quedaban huérfanas)
  INSERT INTO public.tenants (razon_social, nombre_comercial) VALUES ('[SINT] C2b', '[SINT] C2b') RETURNING id INTO nuevo;
  PERFORM public.seed_tenant_defaults(nuevo);
  SELECT count(*) INTO n1 FROM public.isr_escalas WHERE tenant_id = nuevo;
  DELETE FROM public.tenants WHERE id = nuevo;
  SELECT count(*) INTO n2 FROM public.isr_escalas WHERE tenant_id = nuevo;
  INSERT INTO _r VALUES (1, 'borrar empresa → su ISR y TSS se borran', format('ISR %s → %s, TSS restantes %s', n1, n2, (SELECT count(*) FROM public.tss_tasas WHERE tenant_id = nuevo)));

  -- 2. borrar un producto con movimientos y líneas: movimientos en cascada, líneas sin producto
  SELECT ml.producto_id INTO prod FROM public.movimientos_inventario ml JOIN public.factura_lineas fl ON fl.producto_id = ml.producto_id
   WHERE ml.tenant_id = t LIMIT 1;
  BEGIN
    DELETE FROM public.productos WHERE id = prod;
    res := format('movimientos restantes %s, líneas con ese producto %s',
      (SELECT count(*) FROM public.movimientos_inventario WHERE producto_id = prod), (SELECT count(*) FROM public.factura_lineas WHERE producto_id = prod));
    RAISE EXCEPTION 'deshacer' USING ERRCODE = 'P0099';
  EXCEPTION WHEN SQLSTATE 'P0099' THEN NULL; WHEN OTHERS THEN res := 'error: ' || left(SQLERRM, 60); END;
  INSERT INTO _r VALUES (2, 'borrar producto → movimientos en cascada, líneas sin producto', res);

  -- 3. borrar un empleado con ausencias: se impide (protege el historial de nómina)
  SELECT empleado_id INTO emp FROM public.ausencias WHERE tenant_id = t LIMIT 1;
  BEGIN
    DELETE FROM public.empleados WHERE id = emp; res := 'PERMITIDO';
    RAISE EXCEPTION 'deshacer' USING ERRCODE = 'P0099';
  EXCEPTION WHEN SQLSTATE 'P0099' THEN NULL; WHEN foreign_key_violation THEN res := 'impedido (clave foránea)'; WHEN OTHERS THEN res := 'error: ' || left(SQLERRM, 60); END;
  INSERT INTO _r VALUES (3, 'borrar empleado con ausencias → se impide', res);

  -- 4. una ausencia con un empleado inexistente ya no se puede crear
  BEGIN
    INSERT INTO public.ausencias (tenant_id, empleado_id, tipo, fecha_inicio, fecha_fin, dias)
    VALUES (t, gen_random_uuid(), (SELECT tipo FROM public.ausencias LIMIT 1), current_date, current_date, 1); res := 'PERMITIDO';
    RAISE EXCEPTION 'deshacer' USING ERRCODE = 'P0099';
  EXCEPTION WHEN SQLSTATE 'P0099' THEN NULL; WHEN foreign_key_violation THEN res := 'rechazada (clave foránea)'; WHEN OTHERS THEN res := 'error: ' || left(SQLERRM, 60); END;
  INSERT INTO _r VALUES (4, 'ausencia de un empleado inexistente', res);
END $$;
SELECT * FROM _r ORDER BY n;
ROLLBACK;
