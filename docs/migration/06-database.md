# 06 — Base de datos (Capa 2)

Estado: **borrador para revisión** (2026-12-21). Checklist: `references/checklists/db-analysis-checklist.md` (skill 0.4.0).
Fuentes: esquema vivo exportado por el usuario (`.corpus/schema/schema.sql`, 20-dic; solo estructura), migraciones del repo (`supabase/migrations`, `drizzle/migrations`) y pruebas locales con datos sintéticos. **No se leyó ninguna fila real.** Extracción con un script local (fuera del repo).

Resumen: Postgres 17 en Lovable Cloud · **45 tablas**, 1 vista, 29 enums, 62 funciones (59 `SECURITY DEFINER`), 10 disparadores en `public` + 1 en `auth.users`, **131 políticas RLS**, 23 índices propios, 51 FK. Extensiones: `pg_cron`, `pg_net`, `pgmq`, `supabase_vault`.

## Checklist

| Punto | Estado | Resumen | Sección |
|---|---|---|---|
| Tablas, columnas, tipos, nulos, valores por defecto | ok + hallazgo | Todas con PK `uuid` (`gen_random_uuid()`); importes `numeric(14,2)`; estados como enums | §1 |
| PK, FK, únicas, CHECK | **hallazgo** | 19 tablas sin FK saliente y 22 con `tenant_id` sin FK (B-016); solo 4 CHECK | §1, §2 |
| Índices | **hallazgo** | 24 tablas con `tenant_id` sin índice que empiece por él; FK sin índice (B-062) | §3 |
| RLS por tabla y cada política explicada | ok + **hallazgo** | RLS activa en las 45; 131 políticas en 24 patrones. **Escritura directa** en tablas fiscales y contables sin pasar por las RPC (B-061, verificado) | §4 |
| Vistas, funciones (SECURITY DEFINER) y disparadores | hallazgo (corregido en parte) | 59 SECURITY DEFINER, todas con `search_path`; abiertas a `anon` (B-018, en aplicación) | §5 |
| Auth: proveedores, roles, dónde se guarda el rol y quién lo cambia | ok + hallazgo | Email y contraseña + TOTP; roles en `user_roles`; B-049, B-052, B-053 | §6 |
| Buckets de storage y políticas | **incierto** | 2 buckets según el código; políticas no están en el volcado (U-028) | §7 |
| Diferencias entre migraciones y esquema vivo | hallazgo | 3 tablas y 2 funciones de migraciones que no existen en vivo; 3 funciones vivas sin migración; `rls_auto_enable` ya no existe en producción | §8 |
| Datos personales o sensibles | ok (inventariado) | Cédulas, salarios, cuentas bancarias, RNC, correos, certificados | §9 |
| Migración de datos (volumen, orden, reversión) | pendiente de conteos | Orden por FK propuesto; conteos los aporta el usuario con una consulta agregada | §10 |

## 1. Tablas

`c` columnas · `nn` NOT NULL · `uq` restricciones únicas además de la PK · `fk` FK salientes · `idx` índices propios · `pol` políticas.

| Tabla | c | nn | uq | fk | idx | pol | Módulo |
|---|---|---|---|---|---|---|---|
| `tenants` | 19 | 11 | — | 0 | 0 | 5 | empresa |
| `profiles` | 6 | 5 | — | 2 | 0 | 4 | acceso |
| `user_roles` | 5 | 5 | (user_id, tenant_id, role) | 2 | 0 | 7 | acceso |
| `suscripciones` | 25 | 14 | — | 0 | 2 | 3 | planes |
| `logs_auditoria` | 8 | 4 | — | 2 | 0 | 2 | auditoría |
| `clientes` | 13 | 7 | (tenant_id, documento) | 1 | 0 | 3 | ventas |
| `productos` | 14 | 12 | — | 0 | 1 | 4 | ventas |
| `movimientos_inventario` | 12 | 9 | — | 0 | 1 | 2 | ventas |
| `ncf_secuencias` | 9 | 8 | (tenant_id, tipo) | 1 | 0 | 2 | fiscal |
| `bancos` | 5 | 5 | — | 0 | 1 | 2 | fiscal |
| `facturas` | 20 | 16 | (tenant_id, ncf) | 4 | 0 | 5 | ventas |
| `factura_lineas` | 11 | 10 | — | 2 | 0 | 2 | ventas |
| `factura_cuotas` | 11 | 9 | — | 1 | 0 | 4 | cobros |
| `facturas_recurrentes` | 18 | 15 | — | 0 | 0 | 4 | ventas |
| `factura_recurrente_lineas` | 7 | 7 | — | 1 | 0 | 4 | ventas |
| `cotizaciones` | 17 | 14 | — | 3 | 0 | 4 | ventas |
| `cotizacion_lineas` | 11 | 10 | — | 1 | 0 | 4 | ventas |
| `conduces` | 16 | 7 | (tenant_id, numero) | 3 | 2 | 4 | ventas |
| `conduce_lineas` | 7 | 6 | — | 3 | 1 | 4 | ventas |
| `cobros` | 15 | 8 | — | 5 | 0 | 5 | cobros |
| `proveedores` | 11 | 7 | (tenant_id, documento) | 1 | 0 | 2 | gastos |
| `gastos` | 23 | 17 | — | 2 | 1 | 2 | gastos |
| `pagos_gasto` | 10 | 7 | — | 0 | 0 | 2 | gastos |
| `cuentas_contables` | 10 | 9 | (tenant_id, codigo) | 2 | 0 | 2 | contabilidad |
| `asientos_contables` | 10 | 8 | — | 1 | 0 | 4 | contabilidad |
| `asiento_lineas` | 7 | 6 | — | 3 | 0 | 4 | contabilidad |
| `empleados` | 28 | 13 | (tenant_id, cedula) índice único | 2 | 2 | 2 | nómina |
| `departamentos` | 5 | 5 | — | 0 | 0 | 2 | nómina |
| `cargos` | 5 | 5 | — | 0 | 0 | 2 | nómina |
| `tss_tasas` | 14 | 14 | — | 0 | 0 | 2 | nómina |
| `isr_escalas` | 8 | 7 | (tenant_id, anio, tramo) | 0 | 0 | 2 | nómina |
| `nominas` | 18 | 14 | — | 0 | 0 | 2 | nómina |
| `nomina_detalle` | 17 | 17 | (nomina_id, empleado_id) | 2 | 0 | 2 | nómina |
| `nomina_conceptos` | 9 | 9 | — | 1 | 0 | 2 | nómina |
| `prestamos_empleado` | 12 | 10 | — | 0 | 0 | 2 | nómina |
| `ausencias` | 11 | 9 | — | 0 | 0 | 2 | nómina |
| `terminaciones` | 19 | 16 | — | 0 | 0 | 2 | nómina |
| `api_keys` | 9 | 6 | (key_hash) | 2 | 2 | 4 | API |
| `webhook_endpoints` | 8 | 8 | — | 1 | 1 | 4 | API |
| `webhook_deliveries` | 12 | 8 | — | 1 | 2 | 1 | API |
| `tenant_certificados_digitales` | 13 | 9 | 1 activo por empresa (índice único parcial) | 2 | 1 | 1 | e-CF (fuera de la réplica) |
| `email_send_log` | 8 | 5 | 1 envío por `message_id` (parcial) | 0 | 4 | 3 | correo |
| `email_send_state` | 7 | 6 | — | 0 | 0 | 1 | correo |
| `email_unsubscribe_tokens` | 5 | 4 | (email), (token) | 0 | 1 | 3 | correo |
| `suppressed_emails` | 5 | 4 | (email) | 0 | 1 | 2 | correo |

Vista: `v_cuentas_por_cobrar` con `security_invoker = true` (respeta la RLS de quien consulta).
Tablas sin `tenant_id`: `tenants` (es la empresa) y las 4 de correo (globales, solo `service_role`).
Enums principales: `app_role` (administrador, contador, agente_facturacion, super_admin), `estado_factura` (pendiente, pagada, anulada, cerrada), `tipo_ncf` (B01, B02, B04, B15), `tipo_ncf_compra` (incluye E31…E47 de e-CF), `plan_codigo` (emprendedor, mipyme, corporativo). Lista completa en el volcado.

## 2. Integridad referencial
- FK completas en `05-dependency-map.md` §5.1. Borrado en cascada desde `facturas` a `factura_lineas`, `factura_cuotas` y `cobros`; `SET NULL` en `conduces.factura_id` y `cotizaciones.factura_id`. `facturas.asiento_id` → `asientos_contables` **sin** cascada: borrar una factura deja su asiento huérfano (ver B-061).
- **19 tablas sin FK saliente** y **22 con `tenant_id` sin FK a `tenants`** (B-016): `nominas`, `empleados`, `gastos`, `productos`, `suscripciones`, etc. Consecuencia ya verificada: 4 listados vacíos por joins de PostgREST que necesitan FK.
- Solo 4 CHECK (`conduce_lineas` y tablas de correo). Importes, cantidades y porcentajes no tienen CHECK de rango (se valida en RPC o en ningún sitio: B-032, B-048).

## 3. Índices (hallazgo B-062)
- 23 índices propios. Casi todas las políticas filtran por `tenant_id = current_tenant_id()`, pero **24 tablas con `tenant_id` no tienen índice que empiece por esa columna**, entre ellas `cobros`, `asientos_contables`, `asiento_lineas`, `factura_lineas`, `nominas`, `nomina_detalle`, `profiles`, `user_roles`, `logs_auditoria`.
- FK sin índice en la columna hija: `factura_lineas.factura_id`, `cobros.factura_id`, `asiento_lineas.asiento_id`, `factura_cuotas.factura_id`, `nomina_detalle.nomina_id` (cubierto por la única), etc.
- `user_roles` y `profiles` se consultan en **cada** evaluación de política (`has_role`, `current_tenant_id`) y no tienen índice por `user_id`/`tenant_id` más allá de la PK y la única.
- El volumen real aún no se conoce (conteos pendientes, §10); es deuda de rendimiento, no un fallo. Se recoge para la Capa 3.

## 4. RLS
RLS **activa en las 45 tablas** y ninguna sin políticas. Abreviaturas: `T` = `tenant_id = current_tenant_id()`; `A`, `C`, `G` = `has_role(auth.uid(), 'administrador' | 'contador' | 'agente_facturacion')`. `has_role` ya filtra por la empresa actual; `current_tenant_id()` devuelve NULL si el usuario tiene 2FA y la sesión es aal1.

| # | Patrón | Operación | Tablas | Explicación |
|---|---|---|---|---|
| 1 | `T AND (A OR C)` | SELECT | 19: asientos, líneas, ausencias, bancos, cargos, cuentas, departamentos, empleados, gastos, isr_escalas, ncf_secuencias, nómina (3), pagos_gasto, préstamos, proveedores, terminaciones, tss_tasas | Contabilidad, gastos y nómina: solo administrador y contador de la empresa |
| 2 | `T` | SELECT | 14: clientes, cobros, conduces (+líneas), cotizaciones (+líneas), cuotas, factura_lineas, recurrentes (+líneas), facturas, movimientos, productos, profiles | Ventas: cualquier usuario de la empresa, incluido el agente |
| 3 | `T AND (A OR C)` | ALL | 13: ausencias, bancos, cargos, clientes, departamentos, empleados, gastos, nómina (3), pagos_gasto, préstamos, terminaciones | Mantenimiento directo por administrador y contador |
| 4 | `T AND (A OR C)` | DELETE | 12: asientos, líneas, cobros, conduces (+líneas), cotizaciones (+líneas), cuotas, recurrentes (+líneas), **facturas**, productos | Borrado directo por administrador y contador (**B-061**) |
| 5 | `T AND (A OR C OR G)` | INSERT | 10: cobros, conduces (+líneas), cotizaciones (+líneas), factura_lineas, recurrentes (+líneas), **facturas**, productos | El agente puede insertar directamente, sin RPC (**B-061**) |
| 6 | `is_super_admin` | SELECT | 9: asientos, líneas, clientes, cobros, facturas, logs, profiles, tenants, user_roles | El super admin lee todas las empresas; **sin exigir aal2** (B-052) |
| 7 | `T AND A` | SELECT | 7: api_keys, logs_auditoria, suscripciones, certificados, user_roles, webhook_deliveries, webhook_endpoints | Datos de administración de la empresa |
| 8 | `T AND (A OR C OR G)` | UPDATE | 6: cotizaciones (+líneas), recurrentes (+líneas), **facturas**, productos | Cualquier rol modifica directamente cualquier columna (**B-061**: total, estado, NCF) |
| 9 | `T AND (A OR C)` | INSERT | 4: asientos, líneas, cuotas, movimientos | Asientos y movimientos insertables a mano (**B-061**) |
| 10 | `T AND A` | INSERT | 3: api_keys, suscripciones, webhook_endpoints | Alta por el administrador |
| 11 | `auth.role() = 'service_role'` | SELECT/INSERT/UPDATE/ALL | 4 de correo | Solo el servidor (redundante: `service_role` ya ignora la RLS) |
| 12 | `T AND A` | ALL | isr_escalas, ncf_secuencias, tss_tasas | Configuración fiscal y de nómina: solo administrador (la UI de ISR es de solo lectura, B-041) |
| 13 | `T AND A` | UPDATE/DELETE | api_keys, webhook_endpoints | Revocar y editar |
| 14 | `T AND (A OR C)` | UPDATE | cobros, factura_cuotas | Modificación directa de cobros y cuotas (**B-061**) |
| 15 | `T AND (A OR C OR G)` / check `T` | UPDATE | conduces (+líneas) | El agente actualiza conduces |
| 16 | `T AND (C OR A)` | ALL | cuentas_contables, proveedores | Catálogo de cuentas y proveedores |
| 17 | `is_super_admin` | ALL | suscripciones, user_roles | El super admin aprueba suscripciones y gestiona roles |
| 18 | `id = auth.uid()` + tenant igual al actual | INSERT/UPDATE | profiles | El usuario edita su perfil pero **no puede cambiar de empresa** (verificado X01); sí puede quitarse `debe_cambiar_password` (B-051) |
| 19 | `is_super_admin` | INSERT/UPDATE | tenants | Alta y edición de empresas por el super admin |
| 20 | `id = current_tenant_id()` | SELECT | tenants | Cada usuario ve su empresa |
| 21 | `id = current_tenant_id() AND A` | UPDATE | tenants | El administrador edita su empresa |
| 22 | `T AND A AND role IN (A, C, G) AND user_id <> uid` | DELETE | user_roles | El administrador quita roles de otros (no el suyo, no super_admin) |
| 23 | `T AND A AND role IN (A, C, G)` | INSERT/UPDATE | user_roles | El administrador asigna roles de empresa; no puede crear super_admin |
| 24 | `user_id = auth.uid()` | SELECT | user_roles | Cada usuario ve sus roles |

**Hallazgo B-061 (verificado en local, `.corpus/pruebas/escritura-directa-resultado.txt`):** las políticas permiten escribir en las tablas que las RPC protegen con su lógica (NCF, asientos, saldos, auditoría). Con la clave pública de la app y su sesión:
- D01: el **agente** cambia `total`, `monto_pagado` y `estado` de una factura emitida (queda `pagada`, total 1,00);
- D02: el **agente** cambia el **NCF** de una factura emitida;
- D03: el **agente** inserta un cobro de 999 999 sin asiento y sin actualizar la factura;
- D04: el **contador** borra una factura emitida (líneas, cuotas y cobros en cascada; el asiento queda huérfano; hueco en la secuencia NCF);
- D05: el **contador** borra las líneas de asiento de la empresa.

No cruza empresas (la RLS de empresa funciona), pero rompe la integridad fiscal y contable desde dentro, sin rastro en `logs_auditoria`. Propuesta (Capa 3, no implementada): quitar INSERT/UPDATE/DELETE directos en `facturas`, `factura_lineas`, `factura_cuotas`, `cobros`, `asientos_contables`, `asiento_lineas`, `movimientos_inventario` y `ncf_secuencias`, y dejar solo las RPC; revisar antes qué escrituras directas usa la UI (p. ej. estado de cotizaciones, productos, recurrentes).

## 5. Vistas, funciones y disparadores
- 62 funciones en `public`, 59 `SECURITY DEFINER`, **todas con `search_path` fijo**. Hasta B-018 todas eran ejecutables por `anon`; tras aplicar B-018/B-019 quedan 3 a propósito (`current_tenant_id`, `has_role`, `is_super_admin`, usadas por la RLS). Detalle de quién llama a cada una: `15-security-review.md` §3.
- Funciones → tablas que escriben y llamadas entre funciones: `05-dependency-map.md` §5.3. Disparadores: §5.2 (stock, cuotas, webhooks, `updated_at`) y `on_auth_user_created` en `auth.users` → `handle_new_user`.
- Hallazgos ya registrados: B-012, B-013, B-014, B-015, B-019, B-020, B-021, B-024, B-029, B-031, B-032, B-041, B-048.

## 6. Auth
- **Proveedores:** email y contraseña (`signInWithPassword`, `signUp`), TOTP (`mfa.*`), captcha Turnstile en alta e inicio de sesión. Sin OAuth en el código; la configuración del panel de Lovable Cloud (confirmación de correo, proveedores activos, plantillas) no es visible (U-004).
- **Dónde está el rol:** `user_roles (user_id, tenant_id, role app_role)`; la empresa del usuario en `profiles.tenant_id`. `has_role` exige rol **en la empresa actual**; `is_super_admin` mira el rol en cualquier fila.
- **Quién lo cambia:** el administrador de la empresa (políticas 22–23, sin poder crear super_admin ni quitarse su propio rol); el super admin (política 17); el servidor con `service_role` (`team.functions.ts`, `superadmin.functions.ts`, disparador `handle_new_user`, que crea empresa, perfil y rol administrador en cada alta).
- Hallazgos: B-049 (toma de cuentas, corregido), B-050, B-051, B-052 (aal1 escribe por RPC; super admin sin aal2), B-053 (comprobación de administrador en `team.functions` no limitada a la empresa).

## 7. Storage
- Buckets usados por el código: `tenant-assets` (logo y firma, usados en PDF) y `certificados-digitales` (privado, certificados e-CF cifrados con `CERT_ENCRYPTION_KEY`).
- El volcado no incluye el esquema `storage` (ni buckets ni políticas). **U-028** sigue abierta: hace falta exportar `storage.buckets` (nombre, público/privado) y las políticas de `storage.objects` — solo estructura.

## 8. Migraciones del repo frente al esquema vivo
| Diferencia | Objetos | Nota |
|---|---|---|
| En migraciones, **no** en vivo | tablas `ecf_secuencias`, `ecf_eventos`, `api_rate_limit_counters`; funciones `siguiente_encf_libre`, `check_api_rate_limit` | e-CF y límite de la API nunca aplicados (B-007); la UI de e-CF falla |
| En vivo, sin migración en el repo | funciones `email_queue_dispatch`, `email_queue_wake`, `rls_auto_enable` | Creadas por la plataforma / Lovable. **`rls_auto_enable` ya no existe en producción** (fallo de B-018 del 21-dic) |
| Solo en drizzle | tabla `tenant_certificados_digitales` | Existe en vivo; las dos carpetas de migraciones conviven (B-005) |
| Trabajos pg_cron | solo `process-email-queue` en el volcado | `marcar-cuotas-vencidas` y `despachar-webhooks` sin confirmar (U-005) |

**Consecuencia para la Capa 3:** las migraciones del repo no reconstruyen la base viva. La base de partida del Supabase propio debe ser el esquema vivo (volcado) más las migraciones nuevas (B-015, B-018/B-019, B-041), no la reproducción de las 58 migraciones históricas.

## 9. Datos personales y sensibles (por nombre de columna)
| Categoría | Tablas y columnas |
|---|---|
| Identificación de personas | `empleados.cedula`, `fecha_nacimiento`; `clientes.documento` / `proveedores.documento` (cédula o RNC); `tenant_certificados_digitales.titular_documento` |
| Contacto | `email`, `telefono`, `direccion` en `clientes`, `proveedores`, `empleados`, `profiles`, `tenants`; `email_send_log.recipient_email`, `suppressed_emails.email`, `email_unsubscribe_tokens.email` |
| Laboral y salarial | `empleados.salario_base`, `banco`, `cuenta_bancaria`, `tipo_cuenta`, `tipo_contrato`; `nomina_detalle` (salario, ISR, TSS); `prestamos_empleado`; `ausencias.tipo` (incluye licencia médica y maternidad); `terminaciones` (prestaciones) |
| Fiscal y financiero | `tenants.rnc`; `facturas`, `cobros`, `gastos`, asientos |
| Secretos y credenciales | `api_keys.key_hash` (hash), `webhook_endpoints.secret` (**en claro**, necesario para firmar; lo ve el administrador), `email_unsubscribe_tokens.token`, certificados en storage (cifrados), `tenants.firma_url` |

Clasificación: **SENSIBLE** (dossier §2). Las tablas excluidas por el usuario del respaldo B0 (`tenant_certificados_digitales`, `api_keys`, `webhook_endpoints`, `email_unsubscribe_tokens`) requieren un plan propio: regenerar claves de API y secretos de webhook, y volver a subir certificados.

## 10. Migración de datos
- **Volumen (2026-12-24, exportación real; solo recuentos):** ~9 200 filas en total; 3 empresas, 5 cuentas (4 con 2FA), 308 facturas, 650 cobros, 1 164 asientos, 2 archivos en `tenant-assets`. Cabe con holgura en el plan gratuito de Supabase. Antes: Los conteos los aporta el usuario con esta consulta, que solo devuelve números por tabla, sin filas ni datos:
  ```sql
  select relname as tabla, n_live_tup as filas_aprox
  from pg_stat_user_tables where schemaname = 'public' order by relname;
  ```
  Y de `auth`: `select count(*) from auth.users;` · `select count(*) from auth.mfa_factors where status = 'verified';`
- **Orden propuesto** (por dependencias): `auth.users` (+ factores MFA, U-004) → `tenants` → `profiles`, `user_roles`, `suscripciones` → catálogos (`cuentas_contables`, `ncf_secuencias`, `bancos`, `departamentos`, `cargos`, `tss_tasas`, `isr_escalas`) → `clientes`, `proveedores`, `productos`, `empleados` → `asientos_contables` → `facturas` → líneas, cuotas, `cobros`, cotizaciones, conduces, recurrentes, `gastos`, `pagos_gasto`, `movimientos_inventario` → nómina → `logs_auditoria` → correo y webhooks (o empezar vacíos). Desactivar los disparadores durante la carga (stock, webhooks, cuotas, `handle_new_user`) para no duplicar efectos.
- **Reversión:** Lovable Cloud sigue intacto y congelado hasta el corte; respaldo B0 del usuario (y uno nuevo antes del corte); el corte es reversible apuntando de nuevo el dominio. Plan detallado en la Capa 3.
