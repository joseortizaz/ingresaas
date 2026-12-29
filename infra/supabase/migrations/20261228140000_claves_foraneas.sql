-- C2b: claves foráneas que faltaban en el esquema vivo (B-016). 38 claves: 22 tenant_id → tenants y 16 relaciones.
-- Sin ellas PostgREST no resolvía los joins y las listas de facturas recurrentes, ausencias, préstamos y terminaciones
-- salían vacías (400 PGRST200). Reglas de borrado según las claves existentes (ver 09-migration-log, C2b):
--   tenant → CASCADE · asientos → SET NULL · cuentas, clientes y empleados → NO ACTION (protege el historial)
--   producto en líneas y factura de un movimiento → SET NULL · producto de un movimiento y gasto de un pago → CASCADE.
-- Recuento del usuario en producción: 0 huérfanos salvo 25 filas de isr_escalas/tss_tasas de empresas eliminadas (se borran abajo).
-- Las columnas polimórficas (asientos_contables.origen_id, logs_auditoria.registro_id) y created_by/updated_by no llevan clave.

-- Limpieza previa (decisión del usuario, 2026-12-28): configuración de ISR y TSS de empresas que ya no existen. Al eliminar
-- empresas no se borraba porque no había clave foránea (en producción: 20 filas de isr_escalas y 5 de tss_tasas, de 5
-- empresas). Solo filas con empresa asignada e inexistente; nunca filas sin empresa.
DO $$
DECLARE n_isr integer; n_tss integer;
BEGIN
  DELETE FROM public.isr_escalas x WHERE x.tenant_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.tenants t WHERE t.id = x.tenant_id);
  GET DIAGNOSTICS n_isr = ROW_COUNT;
  DELETE FROM public.tss_tasas x WHERE x.tenant_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.tenants t WHERE t.id = x.tenant_id);
  GET DIAGNOSTICS n_tss = ROW_COUNT;
  RAISE NOTICE 'C2b: filas huérfanas borradas: isr_escalas %, tss_tasas %', n_isr, n_tss;
END $$;

ALTER TABLE public.ausencias ADD CONSTRAINT ausencias_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;
ALTER TABLE public.bancos ADD CONSTRAINT bancos_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;
ALTER TABLE public.cargos ADD CONSTRAINT cargos_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;
ALTER TABLE public.cotizacion_lineas ADD CONSTRAINT cotizacion_lineas_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;
ALTER TABLE public.departamentos ADD CONSTRAINT departamentos_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;
ALTER TABLE public.empleados ADD CONSTRAINT empleados_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;
ALTER TABLE public.factura_cuotas ADD CONSTRAINT factura_cuotas_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;
ALTER TABLE public.factura_recurrente_lineas ADD CONSTRAINT factura_recurrente_lineas_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;
ALTER TABLE public.facturas_recurrentes ADD CONSTRAINT facturas_recurrentes_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;
ALTER TABLE public.gastos ADD CONSTRAINT gastos_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;
ALTER TABLE public.isr_escalas ADD CONSTRAINT isr_escalas_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;
ALTER TABLE public.movimientos_inventario ADD CONSTRAINT movimientos_inventario_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;
ALTER TABLE public.nomina_conceptos ADD CONSTRAINT nomina_conceptos_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;
ALTER TABLE public.nomina_detalle ADD CONSTRAINT nomina_detalle_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;
ALTER TABLE public.nominas ADD CONSTRAINT nominas_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;
ALTER TABLE public.pagos_gasto ADD CONSTRAINT pagos_gasto_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;
ALTER TABLE public.prestamos_empleado ADD CONSTRAINT prestamos_empleado_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;
ALTER TABLE public.productos ADD CONSTRAINT productos_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;
ALTER TABLE public.suscripciones ADD CONSTRAINT suscripciones_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;
ALTER TABLE public.terminaciones ADD CONSTRAINT terminaciones_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;
ALTER TABLE public.tss_tasas ADD CONSTRAINT tss_tasas_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;
ALTER TABLE public.webhook_deliveries ADD CONSTRAINT webhook_deliveries_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;
ALTER TABLE public.ausencias ADD CONSTRAINT ausencias_empleado_id_fkey FOREIGN KEY (empleado_id) REFERENCES public.empleados(id) ON DELETE NO ACTION;
ALTER TABLE public.prestamos_empleado ADD CONSTRAINT prestamos_empleado_empleado_id_fkey FOREIGN KEY (empleado_id) REFERENCES public.empleados(id) ON DELETE NO ACTION;
ALTER TABLE public.terminaciones ADD CONSTRAINT terminaciones_empleado_id_fkey FOREIGN KEY (empleado_id) REFERENCES public.empleados(id) ON DELETE NO ACTION;
ALTER TABLE public.facturas_recurrentes ADD CONSTRAINT facturas_recurrentes_cliente_id_fkey FOREIGN KEY (cliente_id) REFERENCES public.clientes(id) ON DELETE NO ACTION;
ALTER TABLE public.gastos ADD CONSTRAINT gastos_cuenta_pago_id_fkey FOREIGN KEY (cuenta_pago_id) REFERENCES public.cuentas_contables(id) ON DELETE NO ACTION;
ALTER TABLE public.pagos_gasto ADD CONSTRAINT pagos_gasto_cuenta_pago_id_fkey FOREIGN KEY (cuenta_pago_id) REFERENCES public.cuentas_contables(id) ON DELETE NO ACTION;
ALTER TABLE public.gastos ADD CONSTRAINT gastos_asiento_id_fkey FOREIGN KEY (asiento_id) REFERENCES public.asientos_contables(id) ON DELETE SET NULL;
ALTER TABLE public.nominas ADD CONSTRAINT nominas_asiento_id_fkey FOREIGN KEY (asiento_id) REFERENCES public.asientos_contables(id) ON DELETE SET NULL;
ALTER TABLE public.nominas ADD CONSTRAINT nominas_asiento_pago_id_fkey FOREIGN KEY (asiento_pago_id) REFERENCES public.asientos_contables(id) ON DELETE SET NULL;
ALTER TABLE public.pagos_gasto ADD CONSTRAINT pagos_gasto_asiento_id_fkey FOREIGN KEY (asiento_id) REFERENCES public.asientos_contables(id) ON DELETE SET NULL;
ALTER TABLE public.terminaciones ADD CONSTRAINT terminaciones_asiento_id_fkey FOREIGN KEY (asiento_id) REFERENCES public.asientos_contables(id) ON DELETE SET NULL;
ALTER TABLE public.cotizacion_lineas ADD CONSTRAINT cotizacion_lineas_producto_id_fkey FOREIGN KEY (producto_id) REFERENCES public.productos(id) ON DELETE SET NULL;
ALTER TABLE public.factura_lineas ADD CONSTRAINT factura_lineas_producto_id_fkey FOREIGN KEY (producto_id) REFERENCES public.productos(id) ON DELETE SET NULL;
ALTER TABLE public.movimientos_inventario ADD CONSTRAINT movimientos_inventario_factura_id_fkey FOREIGN KEY (factura_id) REFERENCES public.facturas(id) ON DELETE SET NULL;
ALTER TABLE public.movimientos_inventario ADD CONSTRAINT movimientos_inventario_producto_id_fkey FOREIGN KEY (producto_id) REFERENCES public.productos(id) ON DELETE CASCADE;
ALTER TABLE public.pagos_gasto ADD CONSTRAINT pagos_gasto_gasto_id_fkey FOREIGN KEY (gasto_id) REFERENCES public.gastos(id) ON DELETE CASCADE;

-- Índices de las columnas de relación nuevas (los joins y el borrado los necesitan)
CREATE INDEX IF NOT EXISTS idx_ausencias_empleado_id ON public.ausencias (empleado_id);
CREATE INDEX IF NOT EXISTS idx_prestamos_empleado_empleado_id ON public.prestamos_empleado (empleado_id);
CREATE INDEX IF NOT EXISTS idx_terminaciones_empleado_id ON public.terminaciones (empleado_id);
CREATE INDEX IF NOT EXISTS idx_facturas_recurrentes_cliente_id ON public.facturas_recurrentes (cliente_id);
CREATE INDEX IF NOT EXISTS idx_gastos_cuenta_pago_id ON public.gastos (cuenta_pago_id);
CREATE INDEX IF NOT EXISTS idx_pagos_gasto_cuenta_pago_id ON public.pagos_gasto (cuenta_pago_id);
CREATE INDEX IF NOT EXISTS idx_gastos_asiento_id ON public.gastos (asiento_id);
CREATE INDEX IF NOT EXISTS idx_nominas_asiento_id ON public.nominas (asiento_id);
CREATE INDEX IF NOT EXISTS idx_nominas_asiento_pago_id ON public.nominas (asiento_pago_id);
CREATE INDEX IF NOT EXISTS idx_pagos_gasto_asiento_id ON public.pagos_gasto (asiento_id);
CREATE INDEX IF NOT EXISTS idx_terminaciones_asiento_id ON public.terminaciones (asiento_id);
CREATE INDEX IF NOT EXISTS idx_cotizacion_lineas_producto_id ON public.cotizacion_lineas (producto_id);
CREATE INDEX IF NOT EXISTS idx_factura_lineas_producto_id ON public.factura_lineas (producto_id);
CREATE INDEX IF NOT EXISTS idx_movimientos_inventario_factura_id ON public.movimientos_inventario (factura_id);
CREATE INDEX IF NOT EXISTS idx_movimientos_inventario_producto_id ON public.movimientos_inventario (producto_id);
CREATE INDEX IF NOT EXISTS idx_pagos_gasto_gasto_id ON public.pagos_gasto (gasto_id);

-- PostgREST recarga el esquema para ver las relaciones nuevas
NOTIFY pgrst, 'reload schema';
