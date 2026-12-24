-- Conteos por tabla para S5 (solo números; ninguna fila). Ordenado por nombre.
select tabla, filas from (
  select 'public.api_keys' as tabla, count(*) as filas from public.api_keys
  union all select 'public.asiento_lineas' as tabla, count(*) as filas from public.asiento_lineas
  union all select 'public.asientos_contables' as tabla, count(*) as filas from public.asientos_contables
  union all select 'public.ausencias' as tabla, count(*) as filas from public.ausencias
  union all select 'public.bancos' as tabla, count(*) as filas from public.bancos
  union all select 'public.cargos' as tabla, count(*) as filas from public.cargos
  union all select 'public.clientes' as tabla, count(*) as filas from public.clientes
  union all select 'public.cobros' as tabla, count(*) as filas from public.cobros
  union all select 'public.conduce_lineas' as tabla, count(*) as filas from public.conduce_lineas
  union all select 'public.conduces' as tabla, count(*) as filas from public.conduces
  union all select 'public.cotizacion_lineas' as tabla, count(*) as filas from public.cotizacion_lineas
  union all select 'public.cotizaciones' as tabla, count(*) as filas from public.cotizaciones
  union all select 'public.cuentas_contables' as tabla, count(*) as filas from public.cuentas_contables
  union all select 'public.departamentos' as tabla, count(*) as filas from public.departamentos
  union all select 'public.email_send_log' as tabla, count(*) as filas from public.email_send_log
  union all select 'public.email_send_state' as tabla, count(*) as filas from public.email_send_state
  union all select 'public.email_unsubscribe_tokens' as tabla, count(*) as filas from public.email_unsubscribe_tokens
  union all select 'public.empleados' as tabla, count(*) as filas from public.empleados
  union all select 'public.factura_cuotas' as tabla, count(*) as filas from public.factura_cuotas
  union all select 'public.factura_lineas' as tabla, count(*) as filas from public.factura_lineas
  union all select 'public.factura_recurrente_lineas' as tabla, count(*) as filas from public.factura_recurrente_lineas
  union all select 'public.facturas' as tabla, count(*) as filas from public.facturas
  union all select 'public.facturas_recurrentes' as tabla, count(*) as filas from public.facturas_recurrentes
  union all select 'public.gastos' as tabla, count(*) as filas from public.gastos
  union all select 'public.isr_escalas' as tabla, count(*) as filas from public.isr_escalas
  union all select 'public.logs_auditoria' as tabla, count(*) as filas from public.logs_auditoria
  union all select 'public.movimientos_inventario' as tabla, count(*) as filas from public.movimientos_inventario
  union all select 'public.ncf_secuencias' as tabla, count(*) as filas from public.ncf_secuencias
  union all select 'public.nomina_conceptos' as tabla, count(*) as filas from public.nomina_conceptos
  union all select 'public.nomina_detalle' as tabla, count(*) as filas from public.nomina_detalle
  union all select 'public.nominas' as tabla, count(*) as filas from public.nominas
  union all select 'public.pagos_gasto' as tabla, count(*) as filas from public.pagos_gasto
  union all select 'public.prestamos_empleado' as tabla, count(*) as filas from public.prestamos_empleado
  union all select 'public.productos' as tabla, count(*) as filas from public.productos
  union all select 'public.profiles' as tabla, count(*) as filas from public.profiles
  union all select 'public.proveedores' as tabla, count(*) as filas from public.proveedores
  union all select 'public.suppressed_emails' as tabla, count(*) as filas from public.suppressed_emails
  union all select 'public.suscripciones' as tabla, count(*) as filas from public.suscripciones
  union all select 'public.tenant_certificados_digitales' as tabla, count(*) as filas from public.tenant_certificados_digitales
  union all select 'public.tenants' as tabla, count(*) as filas from public.tenants
  union all select 'public.terminaciones' as tabla, count(*) as filas from public.terminaciones
  union all select 'public.tss_tasas' as tabla, count(*) as filas from public.tss_tasas
  union all select 'public.user_roles' as tabla, count(*) as filas from public.user_roles
  union all select 'public.webhook_deliveries' as tabla, count(*) as filas from public.webhook_deliveries
  union all select 'public.webhook_endpoints' as tabla, count(*) as filas from public.webhook_endpoints
  union all select 'auth.users', count(*) from auth.users
  union all select 'auth.identities', count(*) from auth.identities
  union all select 'auth.mfa_factors (verificados)', count(*) from auth.mfa_factors where status = 'verified'
  union all select 'storage.objects ' || b.id, (select count(*) from storage.objects o where o.bucket_id = b.id) from storage.buckets b
) c order by tabla;
