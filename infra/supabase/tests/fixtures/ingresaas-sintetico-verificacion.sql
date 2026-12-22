-- =============================================================================
-- Verificación de los fixtures sintéticos de IngreSaaS (solo devuelve conteos)
--   psql -v ON_ERROR_STOP=1 -f ingresaas-sintetico-verificacion.sql
-- Se ejecuta en una transacción que se deshace al final: no cambia nada.
-- =============================================================================
\set ON_ERROR_STOP 1
BEGIN;

\echo '== 1. Estados representativos (como postgres, sin RLS)'
SELECT 'usuarios' AS que, count(*) FROM auth.users WHERE email LIKE '%@ingresaas-sintetico.test'
UNION ALL SELECT 'empresas', count(*) FROM public.tenants
UNION ALL SELECT 'roles ' || role::text, count(*) FROM public.user_roles GROUP BY role
UNION ALL SELECT 'factura ' || tipo_ncf::text || '/' || condicion_pago::text || '/' || estado::text, count(*) FROM public.facturas GROUP BY tipo_ncf, condicion_pago, estado
UNION ALL SELECT 'cuota ' || estado::text, count(*) FROM public.factura_cuotas GROUP BY estado
UNION ALL SELECT 'cobro ' || estado::text, count(*) FROM public.cobros GROUP BY estado
UNION ALL SELECT 'cotizacion ' || estado::text, count(*) FROM public.cotizaciones GROUP BY estado
UNION ALL SELECT 'conduce ' || estado::text, count(*) FROM public.conduces GROUP BY estado
UNION ALL SELECT 'gasto ' || condicion_pago::text || '/' || estado::text, count(*) FROM public.gastos GROUP BY condicion_pago, estado
UNION ALL SELECT 'empleado ' || estado::text, count(*) FROM public.empleados GROUP BY estado
UNION ALL SELECT 'nomina ' || estado::text, count(*) FROM public.nominas GROUP BY estado
UNION ALL SELECT 'nomina_detalle', count(*) FROM public.nomina_detalle
UNION ALL SELECT 'prestamo ' || estado::text, count(*) FROM public.prestamos_empleado GROUP BY estado
UNION ALL SELECT 'terminaciones', count(*) FROM public.terminaciones
UNION ALL SELECT 'suscripcion ' || estado::text || '/nomina:' || nomina_estado::text, count(*) FROM public.suscripciones GROUP BY estado, nomina_estado
UNION ALL SELECT 'asientos', count(*) FROM public.asientos_contables
UNION ALL SELECT 'asientos descuadrados', count(*) FROM public.asientos_contables a
  WHERE (SELECT coalesce(sum(debito),0) - coalesce(sum(credito),0) FROM public.asiento_lineas l WHERE l.asiento_id = a.id) <> 0
UNION ALL SELECT 'movimientos_inventario', count(*) FROM public.movimientos_inventario
UNION ALL SELECT 'productos bajo minimo', count(*) FROM public.productos WHERE controla_inventario AND stock < stock_minimo
UNION ALL SELECT 'webhook_deliveries', count(*) FROM public.webhook_deliveries
UNION ALL SELECT 'vista cxc ' || estado_cobro, count(*) FROM public.v_cuentas_por_cobrar GROUP BY estado_cobro
ORDER BY 1;

\echo '== 2. Visibilidad por usuario (RLS): filas visibles en cada tabla'
CREATE TEMP TABLE _vis (usuario text, tabla text, filas bigint);
GRANT ALL ON _vis TO authenticated;

DO $$
DECLARE
  u record; t text;
  tablas text[] := ARRAY['tenants','clientes','facturas','cobros','cotizaciones','conduces','productos','proveedores',
                         'gastos','cuentas_contables','asientos_contables','empleados','nominas','nomina_detalle',
                         'prestamos_empleado','terminaciones','logs_auditoria','suscripciones','user_roles','profiles',
                         'api_keys','webhook_endpoints','tenant_certificados_digitales'];
  n bigint;
BEGIN
  FOR u IN SELECT * FROM (VALUES
      ('admin.alfa',    'a0000000-0000-4000-8000-000000000001'),
      ('contador.alfa', 'a0000000-0000-4000-8000-000000000002'),
      ('agente.alfa',   'a0000000-0000-4000-8000-000000000003'),
      ('admin.beta',    'b0000000-0000-4000-8000-000000000001'),
      ('super.admin',   'c0000000-0000-4000-8000-000000000001')) v(nombre, id)
  LOOP
    PERFORM set_config('request.jwt.claims', json_build_object('sub', u.id, 'role', 'authenticated', 'aal', 'aal1')::text, true);
    EXECUTE 'SET LOCAL ROLE authenticated';
    FOREACH t IN ARRAY tablas LOOP
      BEGIN
        EXECUTE format('SELECT count(*) FROM public.%I', t) INTO n;
      EXCEPTION WHEN insufficient_privilege THEN n := -1;
      END;
      INSERT INTO _vis VALUES (u.nombre, t, n);
    END LOOP;
    EXECUTE 'RESET ROLE';
  END LOOP;
END $$;

SELECT tabla,
  max(filas) FILTER (WHERE usuario = 'admin.alfa')    AS admin_alfa,
  max(filas) FILTER (WHERE usuario = 'contador.alfa') AS contador_alfa,
  max(filas) FILTER (WHERE usuario = 'agente.alfa')   AS agente_alfa,
  max(filas) FILTER (WHERE usuario = 'admin.beta')    AS admin_beta,
  max(filas) FILTER (WHERE usuario = 'super.admin')   AS super_admin
FROM _vis GROUP BY tabla ORDER BY tabla;

\echo '== 3. Aislamiento: filas de Alfa visibles para Beta (debe ser 0)'
SELECT id AS t_beta FROM public.tenants WHERE email_registro = 'admin.beta@ingresaas-sintetico.test' \gset
SELECT set_config('request.jwt.claims', '{"sub":"b0000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal1"}', true) AS _claims \gset
SET LOCAL ROLE authenticated;
SELECT 'facturas de otra empresa vistas por Beta' AS prueba, count(*) AS filas FROM public.facturas WHERE tenant_id <> :'t_beta'
UNION ALL SELECT 'clientes de otra empresa vistos por Beta', count(*) FROM public.clientes WHERE tenant_id <> :'t_beta'
UNION ALL SELECT 'empleados de otra empresa vistos por Beta', count(*) FROM public.empleados WHERE tenant_id <> :'t_beta';
RESET ROLE;

ROLLBACK;
