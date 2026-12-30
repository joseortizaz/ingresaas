-- C5d (B-062): índices de las consultas frecuentes.
\set ON_ERROR_STOP 1
CREATE TEMP TABLE _r (n int, caso text, esperado text, resultado text);
INSERT INTO _r VALUES
  (1, 'índices nuevos de C5d', '37',
   (SELECT count(*)::text FROM pg_indexes WHERE schemaname = 'public' AND indexname IN (
     'idx_facturas_tenant_fecha','idx_cobros_tenant_fecha','idx_asientos_tenant_fecha','idx_cotizaciones_tenant_creada',
     'idx_nominas_tenant_periodo','idx_logs_auditoria_tenant_creado','idx_factura_cuotas_tenant_vence',
     'idx_factura_lineas_factura','idx_factura_cuotas_factura','idx_cobros_factura','idx_cobros_asiento',
     'idx_asiento_lineas_asiento','idx_asiento_lineas_cuenta','idx_facturas_cliente','idx_facturas_asiento',
     'idx_cotizaciones_cliente','idx_cotizaciones_factura','idx_cotizacion_lineas_cotizacion','idx_conduces_cliente',
     'idx_factura_recurrente_lineas_recurrente','idx_gastos_proveedor','idx_gastos_cuenta_gasto',
     'idx_nomina_detalle_empleado','idx_nomina_conceptos_detalle','idx_webhook_deliveries_endpoint',
     'idx_profiles_tenant','idx_user_roles_tenant','idx_facturas_recurrentes_tenant','idx_movimientos_inventario_tenant',
     'idx_pagos_gasto_tenant','idx_prestamos_empleado_tenant','idx_ausencias_tenant','idx_terminaciones_tenant',
     'idx_invitaciones_miembro_tenant','idx_logs_auditoria_user','idx_facturas_created_by','idx_cobros_created_by'))),
  -- tablas grandes o muy consultadas: ninguna sin índice por tenant_id
  (2, 'tablas principales con tenant_id indexado', '0',
   (SELECT count(*)::text FROM unnest(ARRAY['facturas','cobros','asientos_contables','cotizaciones','nominas',
       'logs_auditoria','factura_cuotas','profiles','user_roles','gastos','clientes','productos','empleados']) t(tabla)
    WHERE NOT EXISTS (SELECT 1 FROM pg_index i JOIN pg_attribute a ON a.attrelid = i.indrelid AND a.attnum = i.indkey[0]
                      WHERE i.indrelid = ('public.' || t.tabla)::regclass AND a.attname = 'tenant_id'))),
  -- claves foráneas de las uniones frecuentes: todas con índice
  (3, 'claves de líneas, cuotas y cobros indexadas', '0',
   (SELECT count(*)::text FROM (VALUES ('factura_lineas','factura_id'),('factura_cuotas','factura_id'),('cobros','factura_id'),
       ('asiento_lineas','asiento_id'),('asiento_lineas','cuenta_id'),('cotizacion_lineas','cotizacion_id'),
       ('conduce_lineas','conduce_id'),('nomina_detalle','nomina_id')) v(tabla, col)
    WHERE NOT EXISTS (SELECT 1 FROM pg_index i JOIN pg_attribute a ON a.attrelid = i.indrelid AND a.attnum = i.indkey[0]
                      WHERE i.indrelid = ('public.' || v.tabla)::regclass AND a.attname = v.col)));
SELECT n, caso, esperado, resultado,
  CASE WHEN resultado = esperado THEN 'OK' ELSE 'FALLA' END AS veredicto
FROM _r ORDER BY n;
