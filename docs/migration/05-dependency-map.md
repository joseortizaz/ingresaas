# 05 — Mapa de dependencias (Capa 2)

Estado: **borrador para revisión** (2026-12-21). Fuentes: código de `main` (`86b9500`), esquema vivo (`.corpus/schema/schema.sql`, 20-dic) y los 54 contratos. Extracción automática con un script local (fuera del repo) que recorre los imports de cada ruta y busca `.from()`, `.rpc()`, `storage.from()`, `auth.*` y los paquetes; las funciones SQL se resuelven de forma transitiva (lo que escribe una RPC y las funciones que llama). Las relaciones entre funcionalidades están escritas a mano a partir de los contratos.

**Límites:** granularidad por archivo de ruta (F-013/F-014, F-015/F-016 y F-021/F-022 comparten archivo y salen con los mismos datos); `profiles` y `user_roles` los lee el hook de rol de casi todas las páginas y se omiten en las tablas por funcionalidad; los trabajos de pg_cron salvo `process-email-queue` no están en el volcado (U-005); no se leyó `supabase/manual/`.

## 1. Funcionalidad → funcionalidad
Tipos: **requiere** (sin la otra no funciona o no tiene datos), **dispara** (la provoca como efecto), **comparte** (mismos datos o código).

| Desde | Hacia | Tipo | Cómo |
|---|---|---|---|
| todas las privadas | F-006 | requiere | layout `_authenticated` + `AppShell` (guardas solo en el cliente, B-011) |
| F-006 | F-005 | requiere | `current_tenant_id()` exige aal2 si el usuario tiene 2FA |
| F-001 | F-050 | dispara | correo de confirmación de alta (webhook de auth de Lovable) |
| F-001 | F-009, F-028, F-032 | dispara | `handle_new_user` → `seed_tenant_defaults` / `seed_nomina_defaults` (NCF, catálogo de cuentas, TSS, ISR) |
| F-003 | F-050 | requiere | correo de recuperación |
| F-008 | F-004 | dispara | alta de miembro con `debe_cambiar_password` |
| F-008 | F-050 | dispara | correo de invitación / restablecimiento |
| F-013, F-014 | F-011, F-012 | requiere | cliente y productos de la factura |
| F-013 | F-009 | requiere | secuencias NCF (`ncf_secuencias`) y tasas ITBIS de `tenants` |
| F-013 | F-028 | requiere | cuentas `4.1.01.01`, CxC, ITBIS vía `get_cuenta_id` (asiento) |
| F-013 | F-012 | dispara | disparador `fn_descontar_stock_factura` (stock y movimiento) |
| F-013 | F-021 | dispara | cobro inicial (roto, PGRST203; B-032) |
| F-013, F-016, F-021, F-022 | F-049 | dispara | disparadores `fn_wh_factura` / `fn_wh_cobro` → `emit_webhook` |
| F-011 | F-049 | dispara | disparador `fn_wh_cliente` |
| F-013 | F-025 | comparte | `factura_cuotas` creadas al emitir a crédito |
| F-014 | F-013 | comparte | misma pantalla y estructura; roto por la cuenta 4.1.01.01 inexistente (B-024) |
| F-015 | F-019 | dispara | `crear_conduce_desde_factura` |
| F-015 | F-050 | requiere | envío de la factura por correo |
| F-016 | F-029 | dispara | reverso / borrado de asiento |
| F-018 | F-013 | requiere | `convertir_cotizacion_a_factura` emite como `crear_factura` (sin descontar stock, doble factura; B-029) |
| F-018 | F-017 | requiere | cotización aprobada |
| F-020 | F-013 | requiere | `generar_facturas_recurrentes` (no emite y avanza plantillas de todas las empresas; B-031, B-020) |
| F-021, F-022 | F-013 | requiere | factura pendiente; actualiza `monto_pagado` y estado |
| F-021, F-022 | F-009 | requiere | bancos |
| F-021, F-022 | F-029 | dispara | asiento de cobro (cuentas `1101`/`1102`) |
| F-023 | F-021 | requiere | recibo de un cobro |
| F-024 | F-013, F-021 | requiere | vista `v_cuentas_por_cobrar` |
| F-025 | F-013, F-009 | requiere | cuotas vencidas; días de aviso y recordatorios en `tenants` |
| F-025 | F-050, F-051 | requiere | cola de correo y lista de bajas |
| F-027 | F-026, F-028 | requiere | proveedor y cuentas de gasto / pago |
| F-027 | F-029 | dispara | asiento de gasto y de pago |
| F-029 | F-013, F-016, F-021, F-022, F-027, F-033 | requiere | solo lee asientos que generan otras |
| F-033 | F-031, F-032 | requiere | empleados, TSS e ISR (`calcular_isr_mensual`; B-041) |
| F-033 | F-034, F-035 | requiere | descuento de préstamos y ausencias |
| F-033 | F-029 | dispara | asiento de nómina al cerrar (descuadrado con préstamos, B-013) |
| F-030 | F-031, F-033 | requiere | resumen |
| F-036, F-037 | F-031 | requiere | empleados |
| F-038, F-040 | F-033 | requiere | `nominas` / `nomina_detalle` |
| F-040, F-041 | F-013, F-027 | requiere | facturas y gastos del período |
| F-039 | F-013, F-043 | requiere | indicadores de ventas y aviso de suscripción |
| F-043 | F-042, F-045 | requiere | suscripción solicitada y aprobada |
| F-043 | F-013 | comparte | límite de facturación del mes (`facturacion_mes_actual`) |
| F-044 | F-008 | comparte | gestión de cuentas de acceso (server fns propias) |
| F-046 | F-008, F-013, F-021, F-022, F-027, F-044 | requiere | lee `logs_auditoria` escrito por esas |
| F-047 | F-048, F-049 | requiere | claves de API y endpoints configurados |
| F-048 | F-013, F-021, F-011 | comparte | `crear_factura_api` y `registrar_cobro_api` duplican la lógica de las RPC de la UI |
| F-049 | F-050 | comparte | pg_net / pg_cron, misma infraestructura de cola |
| F-050 | F-051 | requiere | tokens de baja y supresiones |
| F-010 | F-009 | comparte | misma página `/configuracion` (fuera de la réplica) |

## 2. Funcionalidad → componentes y módulos
Componentes propios (sin `components/ui`), módulos de servidor y paquetes no básicos.

| ID | Funcionalidad | Archivos de entrada | Componentes | Módulos de servidor | Paquetes |
|---|---|---|---|---|---|
| F-001 | Registro de empresa (autorregistro) | `routes/signup.tsx` | `Turnstile.tsx` | — | — |
| F-002 | Inicio de sesión (+ captcha Turnstile + reto 2FA) | `routes/login.tsx`, `routes/_authenticated/mfa-challenge.tsx`, `components/Turnstile.tsx` | `Turnstile.tsx` | — | — |
| F-003 | Recuperar contraseña | `routes/reset-password.tsx` | — | — | — |
| F-004 | Cambio obligatorio de contraseña | `routes/cambiar-password.tsx` | — | — | — |
| F-005 | Verificación en dos pasos (TOTP) | `routes/_authenticated/mfa.tsx`, `components/TwoFactorCard.tsx` | `TwoFactorCard.tsx` | — | — |
| F-006 | Sesión y guardas del área privada | `routes/_authenticated.tsx`, `components/AppShell.tsx` | `AppShell.tsx` | — | — |
| F-007 | Perfil de empresa (datos, logo, firma) | `routes/_authenticated/perfil-empresa.tsx` | `PageHeader.tsx`, `TwoFactorCard.tsx` | `client.server.ts`, `team.functions.ts` | — |
| F-008 | Gestión del equipo | `lib/team.functions.ts` | — | `client.server.ts` | — |
| F-009 | Configuración fiscal (NCF, ITBIS, bancos, recordatorios) | `routes/_authenticated/configuracion.tsx` | `PageHeader.tsx` | — | — |
| F-010 | Facturación electrónica e-CF (estado, certificado, secuencias e-NCF) | `lib/ecf/build-xml.ts`, `lib/ecf/crypto.server.ts`, `lib/ecf/dgii-client.ts` (+3) | — | `api-auth.server.ts`, `client.server.ts`, `crypto.server.ts`, `internal-auth.server.ts` | `crypto` |
| F-011 | Clientes | `routes/_authenticated/clientes.tsx` | `PageHeader.tsx` | — | — |
| F-012 | Productos e inventario | `routes/_authenticated/productos.tsx` | `PageHeader.tsx` | — | — |
| F-013 | Emitir factura (contado/crédito, cuotas, descuento, cobro inicial) | `routes/_authenticated/facturas.nueva.tsx` | `PageHeader.tsx` | — | — |
| F-014 | Editar factura | `routes/_authenticated/facturas.nueva.tsx` | `PageHeader.tsx` | — | — |
| F-015 | Consultar facturas (lista, detalle, PDF, envío por correo) | `routes/_authenticated/facturas.index.tsx`, `routes/_authenticated/facturas.$id.tsx` | `FacturaPreview.tsx`, `PageHeader.tsx` | — | `jspdf` |
| F-016 | Anular / cerrar factura | `routes/_authenticated/facturas.index.tsx`, `routes/_authenticated/facturas.$id.tsx` | `FacturaPreview.tsx`, `PageHeader.tsx` | — | `jspdf` |
| F-017 | Cotizaciones (crear, editar, estados, PDF) | `routes/_authenticated/cotizaciones.index.tsx`, `routes/_authenticated/cotizaciones.nueva.tsx` | `PageHeader.tsx` | — | `jspdf` |
| F-018 | Convertir cotización en factura | `routes/_authenticated/cotizaciones.index.tsx` | `PageHeader.tsx` | — | `jspdf` |
| F-019 | Conduces (crear, editar, estados, desde factura, PDF) | `routes/_authenticated/conduces.index.tsx`, `routes/_authenticated/conduces.nueva.tsx` | `PageHeader.tsx` | — | `jspdf` |
| F-020 | Facturas recurrentes (plantillas y "Ejecutar pendientes") | `routes/_authenticated/recurrentes.tsx` | `PageHeader.tsx` | — | — |
| F-021 | Registrar cobro | `routes/_authenticated/cobros.tsx` | `PageHeader.tsx` | — | `jspdf` |
| F-022 | Editar / anular cobro | `routes/_authenticated/cobros.tsx` | `PageHeader.tsx` | — | `jspdf` |
| F-023 | Recibo de cobro (detalle y PDF) | `routes/_authenticated/cobros.$id.tsx` | `ReciboPreview.tsx` | — | `jspdf` |
| F-024 | Cuentas por cobrar (saldo, mora) | `routes/_authenticated/cuentas-por-cobrar.tsx` | `PageHeader.tsx` | — | — |
| F-025 | Cuotas vencidas, recordatorios y avisos de mora (automático) | `lib/recordatorios-cuotas.server.ts`, `server.ts` | — | `client.server.ts`, `recordatorios-cuotas.server.ts`, `send-internal.server.ts` | `@react-email/components` |
| F-026 | Proveedores | `routes/_authenticated/proveedores.tsx` | `PageHeader.tsx` | — | — |
| F-027 | Gastos (registrar, editar, pagar) | `routes/_authenticated/gastos.tsx` | `PageHeader.tsx` | — | — |
| F-028 | Catálogo de cuentas | `routes/_authenticated/cuentas.tsx` | `PageHeader.tsx` | — | — |
| F-029 | Asientos contables (consulta) | `routes/_authenticated/asientos.tsx` | `PageHeader.tsx` | — | — |
| F-030 | Resumen de nómina | `routes/_authenticated/nomina.index.tsx` | `PageHeader.tsx` | — | — |
| F-031 | Empleados | `routes/_authenticated/nomina.empleados.tsx` | `PageHeader.tsx` | — | — |
| F-032 | Configuración de nómina (TSS, ISR, departamentos, cargos) | `routes/_authenticated/nomina.configuracion.tsx` | `PageHeader.tsx` | — | — |
| F-033 | Períodos de nómina (crear, procesar, cerrar con asiento, pagar) | `routes/_authenticated/nomina.periodos.index.tsx`, `routes/_authenticated/nomina.periodos.nueva.tsx`, `routes/_authenticated/nomina.periodos.$id.tsx` | `PageHeader.tsx` | — | — |
| F-034 | Préstamos a empleados | `routes/_authenticated/nomina.prestamos.tsx` | `PageHeader.tsx` | — | — |
| F-035 | Ausencias | `routes/_authenticated/nomina.ausencias.tsx` | `PageHeader.tsx` | — | — |
| F-036 | Regalía pascual | `routes/_authenticated/nomina.regalia.tsx` | `PageHeader.tsx` | — | — |
| F-037 | Terminaciones y prestaciones | `routes/_authenticated/nomina.terminaciones.tsx` | `PageHeader.tsx` | — | — |
| F-038 | Reportes de nómina (IR-3, TSS SUIR+, DGT-3, CSV) | `routes/_authenticated/nomina.reportes.tsx` | `PageHeader.tsx` | — | — |
| F-039 | Dashboard | `routes/_authenticated/dashboard.tsx` | `PageHeader.tsx`, `SubscriptionBanner.tsx` | — | `recharts` |
| F-040 | Reportes DGII 606/607/608 (Excel y TXT) | `routes/_authenticated/reportes.tsx` | `PageHeader.tsx` | — | `xlsx` |
| F-041 | Ingresos y gastos (reporte interno, Excel) | `routes/_authenticated/reportes-internos.tsx` | `PageHeader.tsx` | — | `xlsx` |
| F-042 | Planes y solicitud de suscripción | `routes/_authenticated/planes.tsx` | `PageHeader.tsx` | — | — |
| F-043 | Mi suscripción y aviso de límite de facturación | `routes/_authenticated/suscripcion.tsx`, `components/SubscriptionBanner.tsx` | `PageHeader.tsx` | — | — |
| F-044 | Panel super admin (empresas, cuentas de acceso, eliminar empresa, activar nómina) | `routes/_authenticated/superadmin.tsx` | `PageHeader.tsx`, `TwoFactorCard.tsx` | `client.server.ts`, `superadmin.functions.ts` | — |
| F-045 | Gestión de suscripciones (aprobar, activar) | `routes/_authenticated/superadmin_.suscripciones.tsx` | `PageHeader.tsx` | — | — |
| F-046 | Auditoría | `routes/_authenticated/auditoria.tsx` | `PageHeader.tsx` | — | — |
| F-047 | API keys y webhooks (configuración) | `routes/_authenticated/api-integraciones.tsx` | `PageHeader.tsx` | `api-auth.server.ts`, `api-keys.functions.ts`, `client.server.ts` | `crypto` |
| F-048 | API pública v1 | `routes/api/public/v1/clientes.$id.ts`, `routes/api/public/v1/clientes.ts`, `routes/api/public/v1/cobros.ts` (+4) | — | `api-auth.server.ts`, `client.server.ts`, `cuotas-api.server.ts` | `crypto` |
| F-049 | Despacho de webhooks salientes | `routes/api/public/v1/deliver.ts` | — | `client.server.ts` | `crypto` |
| F-050 | Correo transaccional y de autenticación (vía Lovable) | `routes/lovable/email/auth/preview.ts`, `routes/lovable/email/auth/webhook.ts`, `routes/lovable/email/queue/process.ts` (+5) | — | — | `@lovable.dev/email-js`, `@lovable.dev/webhooks-js`, `@react-email/components` |
| F-051 | Baja de correos | `routes/unsubscribe.tsx`, `routes/email/unsubscribe.ts` | — | — | — |
| F-052 | Página principal | `routes/index.tsx` | `DashboardPreview.tsx` | — | — |
| F-053 | Términos y Seguridad | `routes/terminos.tsx`, `routes/seguridad.tsx` | — | — | — |
| F-054 | Sitemap | `routes/sitemap[.]xml.ts` | — | — | — |

Todos los archivos del cliente importan `src/integrations/supabase/client.ts`, que usa `previewAuthStorage.ts` (broker de sesión de la vista previa de Lovable; ver `20-lovable-exit.md`).

## 3. Funcionalidad → base de datos
**Lee/usa** = tablas tocadas desde el cliente. **RPC** = funciones SQL llamadas. **Escribe vía RPC** = tablas que modifican esas RPC (transitivo). Storage = buckets.

| ID | Lee / usa (cliente) | RPC | Escribe vía RPC | Storage |
|---|---|---|---|---|
| F-001 | — | — | — | — |
| F-002 | — | — | — | — |
| F-003 | — | — | — | — |
| F-004 | — | — | — | — |
| F-005 | — | — | — | — |
| F-006 | `suscripciones`, `tenants` | — | — | `tenant-assets` |
| F-007 | `logs_auditoria`, `tenants` | — | — | `tenant-assets` |
| F-008 | `logs_auditoria` | — | — | — |
| F-009 | `bancos`, `ecf_secuencias`, `ncf_secuencias`, `tenant_certificados_digitales`, `tenants` | — | — | — |
| F-010 | `tenant_certificados_digitales` | `verify_api_key` | `api_keys` | `certificados-digitales` |
| F-011 | `clientes`, `cotizaciones`, `facturas` | — | — | — |
| F-012 | `movimientos_inventario`, `productos` | `registrar_movimiento_inventario` | `movimientos_inventario`, `productos` | — |
| F-013 | `clientes`, `factura_cuotas`, `factura_lineas`, `facturas`, `productos` | `actualizar_factura`, `crear_factura`, `registrar_cobro` | `asiento_lineas`, `asientos_contables`, `cobros`, `factura_cuotas`, `factura_lineas`, `facturas`, `logs_auditoria`, `movimientos_inventario`, `ncf_secuencias`, `productos` | — |
| F-014 | `clientes`, `factura_cuotas`, `factura_lineas`, `facturas`, `productos` | `actualizar_factura`, `crear_factura`, `registrar_cobro` | `asiento_lineas`, `asientos_contables`, `cobros`, `factura_cuotas`, `factura_lineas`, `facturas`, `logs_auditoria`, `movimientos_inventario`, `ncf_secuencias`, `productos` | — |
| F-015 | `factura_lineas`, `facturas`, `tenants` | `anular_factura`, `cerrar_factura`, `crear_conduce_desde_factura` | `asiento_lineas`, `asientos_contables`, `conduce_lineas`, `conduces`, `facturas`, `logs_auditoria`, `movimientos_inventario`, `productos` | `tenant-assets` |
| F-016 | `factura_lineas`, `facturas`, `tenants` | `anular_factura`, `cerrar_factura`, `crear_conduce_desde_factura` | `asiento_lineas`, `asientos_contables`, `conduce_lineas`, `conduces`, `facturas`, `logs_auditoria`, `movimientos_inventario`, `productos` | `tenant-assets` |
| F-017 | `clientes`, `cotizacion_lineas`, `cotizaciones`, `productos`, `tenants` | `actualizar_cotizacion`, `convertir_cotizacion_a_factura`, `crear_cotizacion` | `asiento_lineas`, `asientos_contables`, `cotizacion_lineas`, `cotizaciones`, `factura_cuotas`, `factura_lineas`, `facturas`, `logs_auditoria`, `ncf_secuencias` | `tenant-assets` |
| F-018 | `cotizacion_lineas`, `cotizaciones`, `tenants` | `convertir_cotizacion_a_factura` | `asiento_lineas`, `asientos_contables`, `cotizaciones`, `factura_cuotas`, `factura_lineas`, `facturas`, `logs_auditoria`, `ncf_secuencias` | `tenant-assets` |
| F-019 | `clientes`, `conduce_lineas`, `conduces`, `productos`, `tenants` | `actualizar_conduce`, `cambiar_estado_conduce`, `crear_conduce` | `conduce_lineas`, `conduces` | `tenant-assets` |
| F-020 | `clientes`, `factura_recurrente_lineas`, `facturas_recurrentes` | `generar_facturas_recurrentes` | `facturas_recurrentes` | — |
| F-021 | `bancos`, `clientes`, `cobros`, `facturas`, `tenants` | `anular_cobro`, `editar_cobro`, `registrar_cobro` | `asiento_lineas`, `asientos_contables`, `cobros`, `facturas`, `logs_auditoria` | `tenant-assets` |
| F-022 | `bancos`, `clientes`, `cobros`, `facturas`, `tenants` | `anular_cobro`, `editar_cobro`, `registrar_cobro` | `asiento_lineas`, `asientos_contables`, `cobros`, `facturas`, `logs_auditoria` | `tenant-assets` |
| F-023 | `cobros`, `tenants` | — | — | `tenant-assets` |
| F-024 | `v_cuentas_por_cobrar` | — | — | — |
| F-025 | `clientes`, `email_send_log`, `email_unsubscribe_tokens`, `factura_cuotas`, `facturas`, `suppressed_emails`, `tenants` | `enqueue_email` | — | — |
| F-026 | `proveedores` | — | — | — |
| F-027 | `cuentas_contables`, `gastos`, `proveedores` | `actualizar_gasto`, `registrar_gasto`, `registrar_pago_gasto` | `asiento_lineas`, `asientos_contables`, `gastos`, `logs_auditoria`, `pagos_gasto` | — |
| F-028 | `cuentas_contables` | — | — | — |
| F-029 | `asientos_contables` | — | — | — |
| F-030 | `empleados`, `nominas` | — | — | — |
| F-031 | `cargos`, `departamentos`, `empleados` | — | — | — |
| F-032 | `cargos`, `departamentos`, `isr_escalas`, `tss_tasas` | — | — | — |
| F-033 | `nomina_detalle`, `nominas` | `cerrar_nomina`, `procesar_nomina`, `registrar_pago_nomina` | `asiento_lineas`, `asientos_contables`, `logs_auditoria`, `nomina_detalle`, `nominas`, `prestamos_empleado` | — |
| F-034 | `empleados`, `prestamos_empleado` | — | — | — |
| F-035 | `ausencias`, `empleados` | — | — | — |
| F-036 | `nominas` | `generar_regalia_pascual` | `nomina_detalle`, `nominas` | — |
| F-037 | `empleados`, `terminaciones` | `calcular_prestaciones`, `registrar_terminacion` | `empleados`, `terminaciones` | — |
| F-038 | `empleados` | `generar_ir3` | — | — |
| F-039 | `facturas`, `suscripciones` | — | — | — |
| F-040 | `facturas`, `gastos`, `nomina_detalle`, `nominas`, `tenants` | — | — | — |
| F-041 | `factura_lineas`, `facturas`, `gastos` | — | — | — |
| F-042 | `suscripciones` | — | — | — |
| F-043 | `facturas`, `suscripciones` | — | — | — |
| F-044 | `facturas`, `logs_auditoria`, `suscripciones`, `tenants` | — | — | — |
| F-045 | `suscripciones`, `tenants` | — | — | — |
| F-046 | `logs_auditoria` | — | — | — |
| F-047 | `api_keys`, `webhook_endpoints` | `verify_api_key` | `api_keys` | — |
| F-048 | `clientes`, `cobros`, `facturas`, `tenants`, `webhook_deliveries` | `crear_factura_api`, `registrar_cobro_api`, `verify_api_key` | `api_keys`, `asiento_lineas`, `asientos_contables`, `cobros`, `factura_cuotas`, `factura_lineas`, `facturas`, `ncf_secuencias` | — |
| F-049 | `webhook_deliveries` | — | — | — |
| F-050 | `email_send_log`, `email_send_state`, `email_unsubscribe_tokens`, `suppressed_emails` | `delete_email`, `enqueue_email`, `move_to_dlq`, `read_email_batch` | — | — |
| F-051 | `email_unsubscribe_tokens`, `suppressed_emails` | — | — | — |
| F-052 | — | — | — | — |
| F-053 | — | — | — | — |
| F-054 | — | — | — | — |

## 4. Funcionalidad → servicios externos

| Servicio | Funcionalidades | Cómo | Notas |
|---|---|---|---|
| Supabase Auth (Lovable Cloud) | F-001…F-008, F-044 y todas las privadas | `signUp`, `signInWithPassword`, MFA TOTP, `admin.createUser/deleteUser/updateUserById/listUsers` (server fns con service role) | Migrar usuarios y factores (U-004) |
| Supabase Postgres + PostgREST (Lovable Cloud) | todas salvo F-052…F-054 | RLS + 60 funciones SQL | Destino: Supabase propio |
| Supabase Storage | F-007, F-015…F-019, F-021…F-023 (logo y firma en PDF), F-010 | `tenant-assets`, `certificados-digitales` | Copiar buckets (U-007) |
| Correo de Lovable (`@lovable.dev/email-js`, `webhooks-js`) | F-050 → F-001, F-003, F-008, F-015, F-025, F-051 | cola `pgmq` + cron `process-email-queue` → `/lovable/email/queue/process`; webhook de auth | Sustituir (U-008); remitente "balanceactivo" (B-003) |
| Cloudflare Workers (cron `0 10 * * *`) | F-025 | `server.ts` `scheduled` → `recordatorios-cuotas.server.ts` | Hosting propio (U-002) |
| Cloudflare Turnstile | F-001, F-002 | `Turnstile.tsx` (`challenges.cloudflare.com`) | Clave de sitio propia |
| pg_net (HTTP saliente) | F-049 | `emit_webhook` → endpoints del cliente | SSRF (B-057) |
| DGII e-CF (`ecf.dgii.gov.do`) | F-010 | `src/lib/ecf/*` | Fuera de la réplica (ADR-004) |
| jsPDF / xlsx / recharts (en el navegador) | F-015…F-019, F-023 / F-040, F-041 / F-039 | generación local | Sin servicio externo |

## 5. Tabla → tabla
### 5.1 Claves foráneas (esquema vivo)

| Tabla | Referencias |
|---|---|
| `api_keys` | `created_by` → `auth.users`, `tenant_id` → `tenants` |
| `asiento_lineas` | `asiento_id` → `asientos_contables`, `cuenta_id` → `cuentas_contables`, `tenant_id` → `tenants` |
| `asientos_contables` | `tenant_id` → `tenants` |
| `clientes` | `tenant_id` → `tenants` |
| `cobros` | `asiento_id` → `asientos_contables`, `banco_id` → `bancos`, `created_by` → `auth.users`, `factura_id` → `facturas`, `tenant_id` → `tenants` |
| `conduce_lineas` | `conduce_id` → `conduces`, `producto_id` → `productos`, `tenant_id` → `tenants` |
| `conduces` | `cliente_id` → `clientes`, `factura_id` → `facturas`, `tenant_id` → `tenants` |
| `cotizacion_lineas` | `cotizacion_id` → `cotizaciones` |
| `cotizaciones` | `cliente_id` → `clientes`, `factura_id` → `facturas`, `tenant_id` → `tenants` |
| `cuentas_contables` | `parent_id` → `cuentas_contables`, `tenant_id` → `tenants` |
| `empleados` | `cargo_id` → `cargos`, `departamento_id` → `departamentos` |
| `factura_cuotas` | `factura_id` → `facturas` |
| `factura_lineas` | `factura_id` → `facturas`, `tenant_id` → `tenants` |
| `factura_recurrente_lineas` | `recurrente_id` → `facturas_recurrentes` |
| `facturas` | `asiento_id` → `asientos_contables`, `cliente_id` → `clientes`, `created_by` → `auth.users`, `tenant_id` → `tenants` |
| `gastos` | `cuenta_gasto_id` → `cuentas_contables`, `proveedor_id` → `proveedores` |
| `logs_auditoria` | `tenant_id` → `tenants`, `user_id` → `auth.users` |
| `ncf_secuencias` | `tenant_id` → `tenants` |
| `nomina_conceptos` | `detalle_id` → `nomina_detalle` |
| `nomina_detalle` | `empleado_id` → `empleados`, `nomina_id` → `nominas` |
| `profiles` | `id` → `auth.users`, `tenant_id` → `tenants` |
| `proveedores` | `tenant_id` → `tenants` |
| `tenant_certificados_digitales` | `created_by` → `auth.users`, `tenant_id` → `tenants` |
| `user_roles` | `tenant_id` → `tenants`, `user_id` → `auth.users` |
| `webhook_deliveries` | `endpoint_id` → `webhook_endpoints` |
| `webhook_endpoints` | `tenant_id` → `tenants` |

**Sin ninguna FK saliente (19):** `ausencias`, `bancos`, `cargos`, `departamentos`, `email_send_log`, `email_send_state`, `email_unsubscribe_tokens`, `facturas_recurrentes`, `isr_escalas`, `movimientos_inventario`, `nominas`, `pagos_gasto`, `prestamos_empleado`, `productos`, `suppressed_emails`, `suscripciones`, `tenants`, `terminaciones`, `tss_tasas`. Varias tienen `tenant_id` o columnas `*_id` sin restricción (B-016): la relación existe solo en el código.

### 5.2 Disparadores

| Tabla | Cuándo | Función | Efecto |
|---|---|---|---|
| `suscripciones` | BEFORE UPDATE | `touch_updated_at` | `updated_at` |
| `factura_lineas` | AFTER INSERT | `fn_descontar_stock_factura` | escribe `movimientos_inventario`, `productos` |
| `factura_cuotas` | AFTER INSERT | `fn_recalc_cuotas_por_insert` | llama `recalcular_cuotas_factura` |
| `clientes` | AFTER INSERT | `fn_wh_cliente` | llama `emit_webhook` |
| `clientes` | AFTER UPDATE | `fn_wh_cliente` | llama `emit_webhook` |
| `cobros` | AFTER INSERT | `fn_wh_cobro` | llama `emit_webhook` |
| `cobros` | AFTER UPDATE | `fn_wh_cobro` | llama `emit_webhook` |
| `webhook_endpoints` | BEFORE UPDATE | `touch_updated_at` | `updated_at` |
| `facturas` | AFTER INSERT | `fn_wh_factura` | llama `emit_webhook` |
| `facturas` | AFTER UPDATE | `fn_wh_factura` | llama `emit_webhook` |

Además, en `auth.users`: `on_auth_user_created` → `handle_new_user` (crea empresa, perfil y rol; siembra valores por defecto).

### 5.3 Funciones SQL → tablas que escriben

| Función | Escribe | Llama a |
|---|---|---|
| `actualizar_conduce` | `conduce_lineas`, `conduces` | `current_tenant_id`, `has_role` |
| `actualizar_cotizacion` | `cotizacion_lineas`, `cotizaciones` | `calcular_descuento_abs` |
| `actualizar_factura` | `asiento_lineas`, `asientos_contables`, `factura_cuotas`, `factura_lineas`, `facturas`, `logs_auditoria`, `movimientos_inventario`, `productos` | `calcular_descuento_abs` |
| `actualizar_gasto` | `asiento_lineas`, `asientos_contables`, `gastos`, `logs_auditoria` | `registrar_gasto` |
| `anular_cobro` | `asiento_lineas`, `asientos_contables`, `cobros`, `facturas`, `logs_auditoria` | — |
| `anular_factura` | `asiento_lineas`, `asientos_contables`, `facturas`, `logs_auditoria`, `movimientos_inventario`, `productos` | — |
| `aplicar_pago_prestamos_nomina` | `prestamos_empleado` | — |
| `cambiar_estado_conduce` | `conduces` | `current_tenant_id`, `has_role` |
| `cerrar_factura` | `facturas`, `logs_auditoria` | — |
| `cerrar_nomina` | `asiento_lineas`, `asientos_contables`, `logs_auditoria`, `nominas` | `aplicar_pago_prestamos_nomina` |
| `convertir_cotizacion_a_factura` | `cotizaciones` | `crear_factura` |
| `crear_conduce` | `conduce_lineas`, `conduces` | `current_tenant_id`, `has_role` |
| `crear_conduce_desde_factura` | — | `crear_conduce`, `current_tenant_id` |
| `crear_cotizacion` | `cotizacion_lineas`, `cotizaciones` | `calcular_descuento_abs` |
| `crear_factura` | `asiento_lineas`, `asientos_contables`, `factura_cuotas`, `factura_lineas`, `facturas`, `logs_auditoria` | `calcular_descuento_abs`, `siguiente_ncf_libre` |
| `crear_factura_api` | `asiento_lineas`, `asientos_contables`, `factura_cuotas`, `factura_lineas`, `facturas`, `ncf_secuencias` | `calcular_descuento_abs` |
| `editar_cobro` | `asiento_lineas`, `asientos_contables`, `cobros`, `facturas`, `logs_auditoria` | — |
| `email_queue_wake` | — | `email_queue_dispatch` |
| `emit_webhook` | `webhook_deliveries` | — |
| `facturacion_mes_actual` | — | `current_tenant_id` |
| `fn_descontar_stock_factura` | `movimientos_inventario`, `productos` | — |
| `fn_recalc_cuotas_por_factura` | — | `recalcular_cuotas_factura` |
| `fn_recalc_cuotas_por_insert` | — | `recalcular_cuotas_factura` |
| `fn_wh_cliente` | — | `emit_webhook` |
| `fn_wh_cobro` | — | `emit_webhook` |
| `fn_wh_factura` | — | `emit_webhook` |
| `generar_facturas_recurrentes` | `facturas_recurrentes` | — |
| `generar_ir3` | — | `current_tenant_id` |
| `generar_regalia_pascual` | `nomina_detalle`, `nominas` | — |
| `handle_new_user` | `logs_auditoria`, `profiles`, `tenants`, `user_roles` | `seed_tenant_defaults` |
| `has_role` | — | `current_tenant_id` |
| `marcar_cuotas_vencidas` | `factura_cuotas` | — |
| `procesar_nomina` | `nomina_detalle`, `nominas` | `calcular_isr_mensual` |
| `recalcular_cuotas_factura` | `factura_cuotas` | — |
| `registrar_cobro` | `asiento_lineas`, `asientos_contables`, `cobros`, `facturas`, `logs_auditoria` | — |
| `registrar_cobro_api` | `asiento_lineas`, `asientos_contables`, `cobros`, `facturas` | — |
| `registrar_gasto` | `asiento_lineas`, `asientos_contables`, `gastos` | `get_cuenta_id` |
| `registrar_movimiento_inventario` | `movimientos_inventario`, `productos` | — |
| `registrar_pago_gasto` | `asiento_lineas`, `asientos_contables`, `gastos`, `pagos_gasto` | `get_cuenta_id` |
| `registrar_pago_nomina` | `asiento_lineas`, `asientos_contables`, `nominas` | — |
| `registrar_terminacion` | `empleados`, `terminaciones` | `calcular_prestaciones` |
| `seed_nomina_defaults` | `cuentas_contables`, `isr_escalas`, `tss_tasas` | — |
| `seed_tenant_defaults` | `cuentas_contables`, `ncf_secuencias` | `seed_nomina_defaults` |
| `siguiente_ncf_libre` | `ncf_secuencias` | — |
| `verify_api_key` | `api_keys` | — |

### 5.4 Trabajos programados
- En el volcado: `process-email-queue` (pg_cron).
- Según migraciones y `API.md` (no confirmados en vivo, U-005): `marcar-cuotas-vencidas`, `despachar-webhooks`.
- Worker de Cloudflare: `0 10 * * *` (F-025).

## 6. Observaciones del mapa
- **Núcleo de acoplamiento:** `facturas` (17 funcionalidades la leen o escriben), `asientos_contables`/`asiento_lineas` (escritas por 13 funciones SQL distintas, cada una con su propia lógica de cuentas: códigos `4.1.01.01` frente a `1101`/`1102`, B-021, B-024) y `tenants` (configuración fiscal leída por facturación, cobros, PDF y recordatorios).
- **Lógica duplicada:** la API pública (`crear_factura_api`, `registrar_cobro_api`) reimplementa la de la UI; las tres sobrecargas de `registrar_cobro` (B-032, PGRST203).
- **Efectos ocultos por disparador:** stock al insertar `factura_lineas`, webhooks en `clientes`/`facturas`/`cobros`, recálculo de cuotas. Cualquier rediseño de la Capa 3 debe conservarlos o sustituirlos explícitamente.
- **Constante heredada que no se puede renombrar:** `src/lib/ecf/crypto.server.ts` deriva la clave de cifrado de los certificados con la sal fija `"balanceactivo-cert-passphrase"`; cambiarla al quitar la marca antigua (B-003) dejaría ilegibles los certificados cifrados. Se anota en B-003.
- **Sin dependencias de datos:** F-052, F-053, F-054 (páginas públicas).

## 7. Aristas desconocidas
- Trabajos de pg_cron en vivo (U-005) y su relación con F-025 y F-049.
- Políticas de storage (U-028).
- Lo que haya en `supabase/manual/` (no leído por regla del proyecto).
