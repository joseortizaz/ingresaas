-- C5d (B-062): índices para las consultas frecuentes.
--
-- Criterio (esquema + consultas de la app; ver 06-database.md §3):
--   1. Listados por empresa ordenados por fecha: (tenant_id, fecha DESC). Las políticas RLS filtran por tenant_id
--      y la pantalla ordena por la fecha.
--   2. Claves foráneas usadas en uniones y búsquedas de hijos (líneas, cuotas, cobros, asientos, documentos).
--   3. tenant_id en tablas que se listan por empresa y aún no lo tenían.
--   4. Autores (created_by / user_id): al borrar una cuenta, ON DELETE SET NULL (C4b) los busca en cada tabla.
-- Fuera: catálogos diminutos (cargos, departamentos, tss_tasas) y claves de tablas con pocas filas por empresa.
-- Sin CONCURRENTLY: la migración va en una transacción y las tablas son pequeñas (el bloqueo dura milisegundos).

-- 1. Listados por empresa y fecha
CREATE INDEX IF NOT EXISTS idx_facturas_tenant_fecha ON public.facturas (tenant_id, fecha DESC);
CREATE INDEX IF NOT EXISTS idx_cobros_tenant_fecha ON public.cobros (tenant_id, fecha DESC);
CREATE INDEX IF NOT EXISTS idx_asientos_tenant_fecha ON public.asientos_contables (tenant_id, fecha DESC);
CREATE INDEX IF NOT EXISTS idx_cotizaciones_tenant_creada ON public.cotizaciones (tenant_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_nominas_tenant_periodo ON public.nominas (tenant_id, periodo_fin DESC);
CREATE INDEX IF NOT EXISTS idx_logs_auditoria_tenant_creado ON public.logs_auditoria (tenant_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_factura_cuotas_tenant_vence ON public.factura_cuotas (tenant_id, fecha_vencimiento);

-- 2. Claves foráneas
CREATE INDEX IF NOT EXISTS idx_factura_lineas_factura ON public.factura_lineas (factura_id);
CREATE INDEX IF NOT EXISTS idx_factura_cuotas_factura ON public.factura_cuotas (factura_id);
CREATE INDEX IF NOT EXISTS idx_cobros_factura ON public.cobros (factura_id);
CREATE INDEX IF NOT EXISTS idx_cobros_asiento ON public.cobros (asiento_id);
CREATE INDEX IF NOT EXISTS idx_asiento_lineas_asiento ON public.asiento_lineas (asiento_id);
CREATE INDEX IF NOT EXISTS idx_asiento_lineas_cuenta ON public.asiento_lineas (cuenta_id);
CREATE INDEX IF NOT EXISTS idx_facturas_cliente ON public.facturas (cliente_id);
CREATE INDEX IF NOT EXISTS idx_facturas_asiento ON public.facturas (asiento_id);
CREATE INDEX IF NOT EXISTS idx_cotizaciones_cliente ON public.cotizaciones (cliente_id);
CREATE INDEX IF NOT EXISTS idx_cotizaciones_factura ON public.cotizaciones (factura_id);
CREATE INDEX IF NOT EXISTS idx_cotizacion_lineas_cotizacion ON public.cotizacion_lineas (cotizacion_id);
CREATE INDEX IF NOT EXISTS idx_conduces_cliente ON public.conduces (cliente_id);
CREATE INDEX IF NOT EXISTS idx_factura_recurrente_lineas_recurrente ON public.factura_recurrente_lineas (recurrente_id);
CREATE INDEX IF NOT EXISTS idx_gastos_proveedor ON public.gastos (proveedor_id);
CREATE INDEX IF NOT EXISTS idx_gastos_cuenta_gasto ON public.gastos (cuenta_gasto_id);
CREATE INDEX IF NOT EXISTS idx_nomina_detalle_empleado ON public.nomina_detalle (empleado_id);
CREATE INDEX IF NOT EXISTS idx_nomina_conceptos_detalle ON public.nomina_conceptos (detalle_id);
CREATE INDEX IF NOT EXISTS idx_webhook_deliveries_endpoint ON public.webhook_deliveries (endpoint_id);

-- 3. tenant_id en tablas que se listan por empresa
CREATE INDEX IF NOT EXISTS idx_profiles_tenant ON public.profiles (tenant_id);
CREATE INDEX IF NOT EXISTS idx_user_roles_tenant ON public.user_roles (tenant_id);
CREATE INDEX IF NOT EXISTS idx_facturas_recurrentes_tenant ON public.facturas_recurrentes (tenant_id);
CREATE INDEX IF NOT EXISTS idx_movimientos_inventario_tenant ON public.movimientos_inventario (tenant_id);
CREATE INDEX IF NOT EXISTS idx_pagos_gasto_tenant ON public.pagos_gasto (tenant_id);
CREATE INDEX IF NOT EXISTS idx_prestamos_empleado_tenant ON public.prestamos_empleado (tenant_id);
CREATE INDEX IF NOT EXISTS idx_ausencias_tenant ON public.ausencias (tenant_id);
CREATE INDEX IF NOT EXISTS idx_terminaciones_tenant ON public.terminaciones (tenant_id);
CREATE INDEX IF NOT EXISTS idx_invitaciones_miembro_tenant ON public.invitaciones_miembro (tenant_id);

-- 4. Autores (borrado de cuentas, C4b)
CREATE INDEX IF NOT EXISTS idx_logs_auditoria_user ON public.logs_auditoria (user_id);
CREATE INDEX IF NOT EXISTS idx_facturas_created_by ON public.facturas (created_by);
CREATE INDEX IF NOT EXISTS idx_cobros_created_by ON public.cobros (created_by);
