# 03 — Inventario funcional (Capa 2)

Estado: **taxonomía VALIDADA por el usuario el 2026-12-21**: 54 funcionalidades; e-CF fuera de la réplica; prioridad con la facturación primero. Siguiente paso: un contrato por funcionalidad.
**Capa 2 cerrada (L2 aprobada, 2026-12-21).** **Capa 4: F-001…F-009 verificadas en R1 (2026-12-23)**, **F-011…F-024, F-039 y F-040 en R2 (2026-12-23)**, F-025 por base de datos y S3, **F-026…F-038 y F-041 en R3 (2026-12-23)**, **F-042…F-049 en R4 (2026-12-23)**; F-050 y F-051 en S4. Contratos: **los 54 escritos** (P1 17, P2 14, P3 23); P1, P2 y P3 verificados en lote (2026-12-21) en `04-behavioral-contracts/`.

Fuentes: código en `9cfa3c4` (sin cambios de código en `main` hasta `c9833c4`, salvo la migración de B-015), esquema vivo (`.corpus/schema/`), capturas (`.corpus/screenshots/2026-12-21/`), verificación de fixtures y `.corpus/capa1/operaciones-por-archivo.txt`.

Columnas reducidas respecto a la plantilla: entradas, precondiciones y comportamiento esperado irán en cada contrato (`04-behavioral-contracts/F-XXX.md`). Rol = roles del menú (`AppShell`); lo que la RLS y las RPC permiten de verdad está en U-017, B-011 y B-014.

**Estado observado:** ✅ funciona en la verificación local · ⚠️ funciona con hallazgos · ❌ roto con el esquema vivo · ◻️ sin verificar.

## M01 — Acceso y cuenta
| ID | Funcionalidad | Rutas / entradas | Rol | Datos y operaciones | Observado | Prioridad |
|---|---|---|---|---|---|---|
| F-001 | Registro de empresa (autorregistro) | `/signup` | anónimo | `auth.signUp` → disparador `handle_new_user` (crea empresa, perfil, rol administrador, `seed_tenant_defaults`) | ⚠️ B-008 | P3 |
| F-002 | Inicio de sesión (+ captcha Turnstile + reto 2FA) | `/login`, `/mfa-challenge` (redirige a `/login`) | anónimo | `signInWithPassword`, `mfa.challengeAndVerify` | ✅ (sin captcha ni 2FA probados) | P3 |
| F-003 | Recuperar contraseña | `/login` (olvidé), `/reset-password` | anónimo | `resetPasswordForEmail`, `updateUser` | ◻️ | P3 |
| F-004 | Cambio obligatorio de contraseña | `/cambiar-password` | usuario con `debe_cambiar_password` | `profiles.debe_cambiar_password` | ⚠️ B-051 (indicador evitable) | P3 |
| F-005 | Verificación en dos pasos (TOTP) | `/mfa` | todos | Supabase MFA; `current_tenant_id()` exige aal2 | ⚠️ B-052 (aal1 escribe por RPC); super admin sin aal2 | P3 |
| F-006 | Sesión y guardas del área privada | layout `_authenticated` → `AppShell`, cerrar sesión | todos | guardas solo en el cliente | ⚠️ B-011, B-017 | P3 |
## M02 — Empresa, equipo y configuración
| ID | Funcionalidad | Rutas / entradas | Rol | Datos y operaciones | Observado | Prioridad |
|---|---|---|---|---|---|---|
| F-007 | Perfil de empresa (datos, logo, firma) | `/perfil-empresa` (pestaña Empresa) | admin edita; contador y agente ven | `tenants`, storage `tenant-assets` | ◻️ | P3 |
| F-008 | Gestión del equipo | `/perfil-empresa` (pestaña Equipo) | administrador | server fns `team.*` (alta, cambio de rol, baja, reset de contraseña, reset de 2FA) | ✅ tras ADR-006 (antes ❌ B-049); B-050, B-053 | P3 |
| F-009 | Configuración fiscal (NCF, ITBIS, bancos, recordatorios) | `/configuracion` | administrador | `tenants`, `ncf_secuencias`, `bancos` | ⚠️ B-054 (configuración sin efecto; tope NCF) | P3 |
| F-010 | Facturación electrónica e-CF (estado, certificado, secuencias e-NCF) | `/configuracion` (sección e-CF), `POST /api/internal/ecf-certificado` | administrador | `tenant_certificados_digitales`, storage `certificados-digitales`, `ecf_secuencias` | ❌ B-007 (tablas inexistentes en vivo) | fuera de la réplica |
## M03 — Ventas
| ID | Funcionalidad | Rutas / entradas | Rol | Datos y operaciones | Observado | Prioridad |
|---|---|---|---|---|---|---|
| F-011 | Clientes | `/clientes` | admin, agente, contador | `clientes` (CRUD) | ✅ | P1 |
| F-012 | Productos e inventario | `/productos` | admin, agente, contador | `productos`, RPC `registrar_movimiento_inventario` | ✅ | P1 |
| F-013 | Emitir factura (contado/crédito, cuotas, descuento, cobro inicial) | `/facturas/nueva` | admin, agente, contador | RPC `crear_factura` (+ `registrar_cobro`); asiento, NCF, stock, webhook | ⚠️ B-014; **pago inicial roto** (U-026, PGRST203); B-023 | P1 |
| F-014 | Editar factura | `/facturas/nueva` (modo edición) | admin, agente, contador | RPC `actualizar_factura` | ❌ **falla siempre** (B-024: FK y cuenta 4.1.01.01) | P1 |
| F-015 | Consultar facturas (lista, detalle, PDF, envío por correo) | `/facturas`, `/facturas/$id` | admin, agente, contador | `facturas`, `factura_lineas`, `tenants`, jsPDF, correo | ✅ | P1 |
| F-016 | Anular / cerrar factura | `/facturas`, `/facturas/$id` | admin, agente, contador | RPC `anular_factura`, `cerrar_factura` | ⚠️ B-014, B-027 (no toca los cobros) | P1 |
| F-017 | Cotizaciones (crear, editar, estados, PDF) | `/cotizaciones`, `/cotizaciones/nueva` | admin, agente, contador | RPC `crear_cotizacion`, `actualizar_cotizacion`; `update` de estado | ✅ | P1 |
| F-018 | Convertir cotización en factura | `/cotizaciones` | admin, agente, contador | RPC `convertir_cotizacion_a_factura` | ⚠️ B-029 (sin stock; doble conversión) | P1 |
| F-019 | Conduces (crear, editar, estados, desde factura, PDF) | `/conduces`, `/conduces/nueva`, `/facturas/$id` | admin, agente, contador | RPC `crear_conduce`, `actualizar_conduce`, `cambiar_estado_conduce`, `crear_conduce_desde_factura` | ✅ | P1 |
| F-020 | Facturas recurrentes (plantillas y "Ejecutar pendientes") | `/recurrentes` | admin, agente | `facturas_recurrentes`, `factura_recurrente_lineas`, RPC `generar_facturas_recurrentes` | ❌ B-031 (generador sin facturas) y B-016 | P1 |
## M04 — Cobros y cuentas por cobrar
| ID | Funcionalidad | Rutas / entradas | Rol | Datos y operaciones | Observado | Prioridad |
|---|---|---|---|---|---|---|
| F-021 | Registrar cobro | `/cobros` | admin, agente | RPC `registrar_cobro` | ⚠️ B-032 (cobro sobre anulada la pasa a pagada) | P1 |
| F-022 | Editar / anular cobro | `/cobros` | admin, agente | RPC `editar_cobro`, `anular_cobro` | ⚠️ B-021 (editar pierde el asiento), B-033 | P1 |
| F-023 | Recibo de cobro (detalle y PDF) | `/cobros/$id` | admin, agente | `cobros`, `tenants`, jsPDF | ✅ | P1 |
| F-024 | Cuentas por cobrar (saldo, mora) | `/cuentas-por-cobrar` | admin, contador | vista `v_cuentas_por_cobrar` | ✅ | P1 |
| F-025 | Cuotas vencidas, recordatorios y avisos de mora (automático) | cron del Worker `0 10 * * *` (`server.ts scheduled`), pg_cron `marcar-cuotas-vencidas` | sistema | `factura_cuotas`, correo (`aviso-mora`, `recordatorio-cuota`) | ◻️ | P1 |
## M05 — Compras y contabilidad
| ID | Funcionalidad | Rutas / entradas | Rol | Datos y operaciones | Observado | Prioridad |
|---|---|---|---|---|---|---|
| F-026 | Proveedores | `/proveedores` | admin, contador | `proveedores` (CRUD) | ✅ | P2 |
| F-027 | Gastos (registrar, editar, pagar) | `/gastos` | admin, contador | `gastos`, RPC `registrar_gasto`, `actualizar_gasto`, `registrar_pago_gasto` | ⚠️ B-048 (sobrepago con retenciones), B-038 | P2 |
| F-028 | Catálogo de cuentas | `/cuentas` | admin, contador | `cuentas_contables` | ✅ | P2 |
| F-029 | Asientos contables (consulta) | `/asientos` | admin, contador | `asientos_contables`, `asiento_lineas` | ⚠️ B-013 (asiento descuadrado de nómina) | P2 |
## M06 — Nómina
| ID | Funcionalidad | Rutas / entradas | Rol | Datos y operaciones | Observado | Prioridad |
|---|---|---|---|---|---|---|
| F-030 | Resumen de nómina | `/nomina` | admin, contador | `empleados`, `nominas` | ✅ | P2 |
| F-031 | Empleados | `/nomina/empleados` | admin, contador | `empleados`, `departamentos`, `cargos` | ✅ | P2 |
| F-032 | Configuración de nómina (TSS, ISR, departamentos, cargos) | `/nomina/configuracion` | admin, contador | `tss_tasas`, `isr_escalas`, `departamentos`, `cargos` | ❌ **ISR 0 desde el 1-ene-2027** (B-041) | P2 |
| F-033 | Períodos de nómina (crear, procesar, cerrar con asiento, pagar) | `/nomina/periodos`, `/nueva`, `/$id` | admin, contador | `nominas`; RPC `procesar_nomina`, `cerrar_nomina`, `registrar_pago_nomina` | ⚠️ B-013, B-014, B-041, B-045 | P2 |
| F-034 | Préstamos a empleados | `/nomina/prestamos` | admin, contador | `prestamos_empleado` (descuento en nómina) | ❌ B-016 (la lista sale vacía) | P2 |
| F-035 | Ausencias | `/nomina/ausencias` | admin, contador | `ausencias` | ❌ B-016 (lista vacía); sin efecto en la nómina | P2 |
| F-036 | Regalía pascual | `/nomina/regalia` | admin, contador | RPC `generar_regalia_pascual` | ⚠️ B-047 (duplicable) | P2 |
| F-037 | Terminaciones y prestaciones | `/nomina/terminaciones` | admin, contador | RPC `calcular_prestaciones`, `registrar_terminacion` | ❌ B-012 (falla siempre) y B-016 | P2 |
| F-038 | Reportes de nómina (IR-3, TSS SUIR+, DGT-3, CSV) | `/nomina/reportes` | admin, contador | RPC `generar_ir3`; exportación de archivos | ◻️ | P2 |
## M07 — Reportes
| ID | Funcionalidad | Rutas / entradas | Rol | Datos y operaciones | Observado | Prioridad |
|---|---|---|---|---|---|---|
| F-039 | Dashboard | `/dashboard` (el super admin se redirige a `/superadmin`) | todos | `facturas` (+ indicadores) | ⚠️ B-035 (cálculos) | P1 |
| F-040 | Reportes DGII 606/607/608 (Excel y TXT) | `/reportes` | todos | `facturas`, `gastos`, `nominas`, `nomina_detalle`, `xlsx` | ◻️ | P1 |
| F-041 | Ingresos y gastos (reporte interno, Excel) | `/reportes-internos` | administrador | `facturas`, `factura_lineas`, `gastos` | ✅ | P2 |
## M08 — Suscripción y plataforma
| ID | Funcionalidad | Rutas / entradas | Rol | Datos y operaciones | Observado | Prioridad |
|---|---|---|---|---|---|---|
| F-042 | Planes y solicitud de suscripción | `/planes` | administrador | `suscripciones` (insert pendiente) | ✅ | P3 |
| F-043 | Mi suscripción y aviso de límite de facturación | `/suscripcion`, `SubscriptionBanner` | administrador | `suscripciones`, ventas del mes | ✅ | P3 |
| F-044 | Panel super admin (empresas, cuentas de acceso, eliminar empresa, activar nómina) | `/superadmin` | super_admin | `tenants`, `profiles`, `user_roles`, `logs_auditoria`, server fns `superadmin.*` | ⚠️ U-021 | P3 |
| F-045 | Gestión de suscripciones (aprobar, activar) | `/superadmin/suscripciones` | super_admin | `suscripciones` | ✅ | P3 |
| F-046 | Auditoría | `/auditoria` | administrador | `logs_auditoria` | ✅ | P3 |
## M09 — Integraciones y correo
| ID | Funcionalidad | Rutas / entradas | Rol | Datos y operaciones | Observado | Prioridad |
|---|---|---|---|---|---|---|
| F-047 | API keys y webhooks (configuración) | `/api-integraciones` | administrador | `api_keys`, `webhook_endpoints`, server fns `api-keys.*` | ◻️ | P3 |
| F-048 | API pública v1 | `GET /api/public/v1/me`, `clientes`, `clientes/$id`, `facturas`, `facturas/$id`, `cobros` | integración externa (API key) | RPC `verify_api_key`, `crear_factura_api`, `registrar_cobro_api` | ⚠️ B-006 (sin límite de peticiones) | P3 |
| F-049 | Despacho de webhooks salientes | `POST /api/public/v1/deliver` (`WEBHOOK_DISPATCH_SECRET`), pg_cron `despachar-webhooks`, disparadores `fn_wh_*` | sistema | `webhook_deliveries`, `pg_net` | ◻️ | P3 |
| F-050 | Correo transaccional y de autenticación (vía Lovable) | `/lovable/email/*` (6 rutas), cola `pgmq`, cron `process-email-queue` | sistema / Lovable | `@lovable.dev/email-js`, `email_send_log`, `suppressed_emails` | ◻️ dependencia de Lovable | P3 |
| F-051 | Baja de correos | `/unsubscribe`, `/email/unsubscribe` | destinatario | `email_unsubscribe_tokens`, `suppressed_emails` | ◻️ | P3 |
## M10 — Sitio público
| ID | Funcionalidad | Rutas / entradas | Rol | Datos y operaciones | Observado | Prioridad |
|---|---|---|---|---|---|---|
| F-052 | Página principal | `/` | anónimo | — | ✅ | P3 |
| F-053 | Términos y Seguridad | `/terminos`, `/seguridad` | anónimo | — (`/seguridad` menciona Lovable) | ✅ | P3 |
| F-054 | Sitemap | `/sitemap.xml` | buscadores | — | ◻️ | P3 |
## Cobertura de rutas
Las 67 rutas del corpus (`01-reference-corpus.md`) están asignadas al menos a una funcionalidad. Rutas sin página propia: `/mfa-challenge` (redirige a `/login`, F-002), `/email/unsubscribe` (API de F-051) y el layout `_authenticated` (F-006).

## Decisiones del usuario (2026-12-21)
1. Nivel de detalle: **54 funcionalidades** tal como están (un contrato por funcionalidad).
2. **F-010 (e-CF) fuera de la réplica.** Se documenta como "en preparación" y su contrato describe el comportamiento actual (falla). Terminarla será una funcionalidad nueva después de la migración. Ver ADR-004.
3. Prioridad: **P1** = facturación, cobros, clientes, productos, cuentas por cobrar, dashboard y reportes DGII; **P2** = gastos, contabilidad y nómina; **P3** = acceso, empresa, suscripciones, plataforma, integraciones y sitio público.
4. La revisión de seguridad de las funciones SECURITY DEFINER se hace **ya en la Capa 2** (`15-security-review.md`), sin esperar a la Capa 5.
