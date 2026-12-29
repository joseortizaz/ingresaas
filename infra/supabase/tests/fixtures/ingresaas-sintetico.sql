-- =============================================================================
-- IngreSaaS — Fixtures SINTÉTICOS (Capa 1, corpus de referencia)
-- Skill app-migration-and-reconstruction 0.4.0 · esquema vivo de 2026-12-20
--
-- SOLO para una base de datos NUEVA y NO productiva (Supabase local o proyecto
-- de prueba) con el esquema vivo cargado. Todo es inventado:
--   · correos @ingresaas-sintetico.test (dominio reservado .test)
--   · RNC/cédulas con prefijo 999, teléfonos 809-555-01xx
--   · nombres con el prefijo [SINT]
-- La contraseña de las cuentas sintéticas es solo para el entorno local.
--
-- Ejecutar con psql (usa \gset):
--   psql -v ON_ERROR_STOP=1 -f ingresaas-sintetico.sql
--
-- Reproduce los flujos de la app: los datos de negocio se crean con las mismas
-- funciones RPC que llama la UI, suplantando a cada usuario (request.jwt.claims
-- + rol authenticated). Las inserciones directas (clientes, productos, gastos…)
-- se hacen como el usuario, así que también pasan por RLS, igual que en la UI.
-- =============================================================================

\set ON_ERROR_STOP 1
-- La contraseña de los usuarios sintéticos llega desde fuera: psql -v pw=... (nunca en el repo).
\if :{?pw}
\else
  \echo 'Falta la contraseña de los usuarios sintéticos: ejecutar con psql -v pw=...'
  \quit 1
\endif
SELECT quote_literal(:'pw') AS pw \gset

BEGIN;

-- -----------------------------------------------------------------------------
-- 0. Salvaguarda: abortar si la base no está vacía o contiene usuarios reales
-- -----------------------------------------------------------------------------
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM auth.users WHERE email NOT LIKE '%@ingresaas-sintetico.test') THEN
    RAISE EXCEPTION 'ABORTADO: hay usuarios no sintéticos en auth.users. Este script solo se ejecuta en una base nueva y no productiva.';
  END IF;
  IF EXISTS (SELECT 1 FROM public.tenants) OR EXISTS (SELECT 1 FROM public.facturas) THEN
    RAISE EXCEPTION 'ABORTADO: la base ya tiene empresas o facturas. Usar una base recién creada con el esquema vivo.';
  END IF;
END $$;

-- -----------------------------------------------------------------------------
-- 1. Usuarios (auth.users + auth.identities). El disparador on_auth_user_created
--    (handle_new_user) crea la empresa en el autorregistro o el perfil en la
--    empresa invitada, igual que en producción.
-- -----------------------------------------------------------------------------
CREATE TEMP TABLE _u (email text PRIMARY KEY, id uuid, nombre text, razon text, invitado_a text);
INSERT INTO _u VALUES
 ('admin.alfa@ingresaas-sintetico.test',   'a0000000-0000-4000-8000-000000000001', '[SINT] Ana Admin Alfa',      '[SINT] Comercial Alfa SRL', NULL),
 ('contador.alfa@ingresaas-sintetico.test','a0000000-0000-4000-8000-000000000002', '[SINT] Carlos Contador Alfa', NULL, 'alfa'),
 ('agente.alfa@ingresaas-sintetico.test',  'a0000000-0000-4000-8000-000000000003', '[SINT] Aída Agente Alfa',    NULL, 'alfa'),
 ('nuevo.alfa@ingresaas-sintetico.test',   'a0000000-0000-4000-8000-000000000004', '[SINT] Nelson Nuevo Alfa',   NULL, 'alfa'),
 ('admin.beta@ingresaas-sintetico.test',   'b0000000-0000-4000-8000-000000000001', '[SINT] Beatriz Admin Beta',  '[SINT] Servicios Beta EIRL', NULL),
 ('super.admin@ingresaas-sintetico.test',  'c0000000-0000-4000-8000-000000000001', '[SINT] Sergio Super Admin',  '[SINT] Plataforma IngreSaaS (superadmin)', NULL);

-- 1a. Autorregistros (crean empresa): admin Alfa, admin Beta, super admin
INSERT INTO auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
  confirmation_token, email_change, email_change_token_new, recovery_token)
SELECT '00000000-0000-0000-0000-000000000000', u.id, 'authenticated', 'authenticated', u.email,
  crypt(:pw, gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}'::jsonb,
  jsonb_build_object('nombre', u.nombre, 'razon_social', u.razon),
  now(), now(), '', '', '', ''
FROM _u u WHERE u.invitado_a IS NULL;

SELECT id AS t_alfa FROM public.tenants WHERE email_registro = 'admin.alfa@ingresaas-sintetico.test' \gset
SELECT id AS t_beta FROM public.tenants WHERE email_registro = 'admin.beta@ingresaas-sintetico.test' \gset
SELECT id AS t_super FROM public.tenants WHERE email_registro = 'super.admin@ingresaas-sintetico.test' \gset

-- 1b. Miembros invitados a Alfa (como addMember en team.functions.ts: app_metadata.invited_to_tenant)
INSERT INTO auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
  confirmation_token, email_change, email_change_token_new, recovery_token)
SELECT '00000000-0000-0000-0000-000000000000', u.id, 'authenticated', 'authenticated', u.email,
  crypt(:pw, gen_salt('bf')), now(),
  jsonb_build_object('provider','email','providers',jsonb_build_array('email'),'invited_to_tenant', :'t_alfa'),
  jsonb_build_object('nombre', u.nombre),
  now(), now(), '', '', '', ''
FROM _u u WHERE u.invitado_a = 'alfa';

INSERT INTO auth.identities (id, user_id, provider_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
SELECT gen_random_uuid(), u.id, u.id::text,
  jsonb_build_object('sub', u.id::text, 'email', u.email, 'email_verified', true),
  'email', now(), now(), now()
FROM _u u;

-- 1c. Roles asignados por el servidor (service role), como en la app
INSERT INTO public.user_roles (user_id, tenant_id, role) VALUES
  ('a0000000-0000-4000-8000-000000000002', :'t_alfa', 'contador'),
  ('a0000000-0000-4000-8000-000000000003', :'t_alfa', 'agente_facturacion'),
  ('a0000000-0000-4000-8000-000000000004', :'t_alfa', 'agente_facturacion'),
  -- super_admin: en producción se asigna a mano; además conserva el administrador de su propia empresa
  ('c0000000-0000-4000-8000-000000000001', :'t_super', 'super_admin');

-- Usuario que debe cambiar la contraseña en el primer acceso (pantalla /cambiar-password)
UPDATE public.profiles SET debe_cambiar_password = true WHERE id = 'a0000000-0000-4000-8000-000000000004';

-- Datos fiscales de las empresas sintéticas
UPDATE public.tenants SET rnc = '999000101', nombre_comercial = '[SINT] Alfa',
  direccion = 'Calle Ficticia 1, Santo Domingo', telefono = '809-555-0101' WHERE id = :'t_alfa';
UPDATE public.tenants SET rnc = '999000202', nombre_comercial = '[SINT] Beta', regimen_fiscal = 'rst',
  direccion = 'Av. Inventada 2, Santiago', telefono = '809-555-0102' WHERE id = :'t_beta';

-- -----------------------------------------------------------------------------
-- 2. Empresa ALFA — actuando como su administrador
-- -----------------------------------------------------------------------------
SELECT set_config('request.jwt.claims',
  '{"sub":"a0000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal1"}', true);
SET LOCAL ROLE authenticated;

-- 2a. Suscripción solicitada por el administrador (planes.tsx). La activa el super admin en el §4.
INSERT INTO public.suscripciones (tenant_id, plan, incluye_nomina, estado, precio_plan, precio_nomina, precio_total,
  limite_facturacion_mensual, metodo_pago, nomina_estado, created_by)
VALUES (:'t_alfa', 'mipyme', true, 'pendiente', 1000, 500, 1500, 500000, 'transferencia_bancaria', 'pendiente',
  'a0000000-0000-4000-8000-000000000001');

-- 2b. Bancos, clientes, proveedores, productos
INSERT INTO public.bancos (id, tenant_id, nombre) VALUES
  ('a1000000-0000-4000-8000-000000000001', :'t_alfa', '[SINT] Banco Ficticio Uno'),
  ('a1000000-0000-4000-8000-000000000002', :'t_alfa', '[SINT] Banco Ficticio Dos');

INSERT INTO public.clientes (id, tenant_id, tipo_documento, documento, razon_social, nombre_comercial, direccion, provincia, telefono, email, activo) VALUES
  ('a2000000-0000-4000-8000-000000000001', :'t_alfa', 'rnc_empresa', '999100001', '[SINT] Cliente Empresa Uno SRL', 'Uno', 'Calle A 1', 'Distrito Nacional', '809-555-0111', 'cliente1@ingresaas-sintetico.test', true),
  ('a2000000-0000-4000-8000-000000000002', :'t_alfa', 'rnc_empresa', '999100002', '[SINT] Cliente Empresa Dos SA', 'Dos', 'Calle B 2', 'Santiago', '809-555-0112', 'cliente2@ingresaas-sintetico.test', true),
  ('a2000000-0000-4000-8000-000000000003', :'t_alfa', 'rnc_persona', '999100003', '[SINT] Cliente Persona Física RNC', NULL, 'Calle C 3', 'La Vega', '809-555-0113', NULL, true),
  ('a2000000-0000-4000-8000-000000000004', :'t_alfa', 'cedula', '99900000004', '[SINT] Cliente Con Cédula', NULL, NULL, 'Puerto Plata', '809-555-0114', 'cliente4@ingresaas-sintetico.test', true),
  ('a2000000-0000-4000-8000-000000000005', :'t_alfa', 'rnc_empresa', '999100005', '[SINT] Entidad Gubernamental Ficticia', NULL, 'Av. Estado 5', 'Distrito Nacional', '809-555-0115', NULL, true),
  ('a2000000-0000-4000-8000-000000000006', :'t_alfa', 'rnc_empresa', '999100006', '[SINT] Cliente Inactivo SRL', NULL, NULL, NULL, NULL, NULL, false);

INSERT INTO public.proveedores (id, tenant_id, tipo_documento, documento, razon_social, telefono, email) VALUES
  ('a3000000-0000-4000-8000-000000000001', :'t_alfa', 'rnc_empresa', '999200001', '[SINT] Proveedor Papelería SRL', '809-555-0121', 'prov1@ingresaas-sintetico.test'),
  ('a3000000-0000-4000-8000-000000000002', :'t_alfa', 'rnc_empresa', '999200002', '[SINT] Proveedor Servicios SA', '809-555-0122', NULL),
  ('a3000000-0000-4000-8000-000000000003', :'t_alfa', 'cedula', '99900000203', '[SINT] Proveedor Informal (B11)', NULL, NULL);

INSERT INTO public.productos (id, tenant_id, codigo, nombre, precio, tasa_itbis, unidad, stock, controla_inventario, stock_minimo) VALUES
  ('a4000000-0000-4000-8000-000000000001', :'t_alfa', 'SINT-001', '[SINT] Producto con ITBIS 18%', 1000, 18, 'unidad', 0, true, 5),
  ('a4000000-0000-4000-8000-000000000002', :'t_alfa', 'SINT-002', '[SINT] Producto con ITBIS 16%', 250, 16, 'unidad', 0, true, 10),
  ('a4000000-0000-4000-8000-000000000003', :'t_alfa', 'SINT-003', '[SINT] Producto exento',        500, 0,  'caja',   0, true, 0),
  ('a4000000-0000-4000-8000-000000000004', :'t_alfa', 'SINT-SRV', '[SINT] Servicio de consultoría', 3000, 18, 'hora', 0, false, 0),
  ('a4000000-0000-4000-8000-000000000005', :'t_alfa', 'SINT-005', '[SINT] Producto bajo mínimo',   150, 18, 'unidad', 0, true, 20);

-- 2c. Inventario inicial (RPC registrar_movimiento_inventario)
SELECT public.registrar_movimiento_inventario('a4000000-0000-4000-8000-000000000001', 'entrada', 100, '[SINT] Compra inicial', current_date - 60);
SELECT public.registrar_movimiento_inventario('a4000000-0000-4000-8000-000000000002', 'entrada', 200, '[SINT] Compra inicial', current_date - 60);
SELECT public.registrar_movimiento_inventario('a4000000-0000-4000-8000-000000000003', 'entrada', 50,  '[SINT] Compra inicial', current_date - 60);
SELECT public.registrar_movimiento_inventario('a4000000-0000-4000-8000-000000000005', 'entrada', 25,  '[SINT] Compra inicial', current_date - 60);
SELECT public.registrar_movimiento_inventario('a4000000-0000-4000-8000-000000000001', 'ajuste', 2,     '[SINT] Ajuste por conteo', current_date - 30);

-- 2d. Facturas (RPC crear_factura) — un estado representativo de cada tipo
-- F1: B01 contado → pagada
SELECT public.crear_factura('a2000000-0000-4000-8000-000000000001', 'B01', 'contado', current_date - 45, 'monto', 0,
  '[{"producto_id":"a4000000-0000-4000-8000-000000000001","descripcion":"[SINT] Producto con ITBIS 18%","cantidad":3,"precio":1000,"tasa_itbis":18},
    {"producto_id":"a4000000-0000-4000-8000-000000000003","descripcion":"[SINT] Producto exento","cantidad":2,"precio":500,"tasa_itbis":0}]'::jsonb) AS f1 \gset
-- F2: B02 consumidor final, contado, descuento 10 %
SELECT public.crear_factura('a2000000-0000-4000-8000-000000000004', 'B02', 'contado', current_date - 40, 'porcentaje', 10,
  '[{"producto_id":"a4000000-0000-4000-8000-000000000002","descripcion":"[SINT] Producto con ITBIS 16%","cantidad":4,"precio":250,"tasa_itbis":16}]'::jsonb) AS f2 \gset
-- F3: B01 crédito en 3 cuotas, la primera ya vencida → mora, con un cobro parcial
SELECT public.crear_factura('a2000000-0000-4000-8000-000000000002', 'B01', 'credito', current_date - 75, 'monto', 0,
  '[{"producto_id":"a4000000-0000-4000-8000-000000000004","descripcion":"[SINT] Servicio de consultoría","cantidad":10,"precio":3000,"tasa_itbis":18}]'::jsonb,
  jsonb_build_array(
    jsonb_build_object('fecha', current_date - 45, 'monto', 11800),
    jsonb_build_object('fecha', current_date - 15, 'monto', 11800),
    jsonb_build_object('fecha', current_date + 15, 'monto', 11800))) AS f3 \gset
-- F4: B01 crédito sin cuotas, pagada después con un cobro total
SELECT public.crear_factura('a2000000-0000-4000-8000-000000000001', 'B01', 'credito', current_date - 30, 'monto', 0,
  '[{"producto_id":"a4000000-0000-4000-8000-000000000001","descripcion":"[SINT] Producto con ITBIS 18%","cantidad":1,"precio":1000,"tasa_itbis":18}]'::jsonb) AS f4 \gset
-- F5: B01 crédito con un cobro que luego se anula
SELECT public.crear_factura('a2000000-0000-4000-8000-000000000003', 'B01', 'credito', current_date - 20, 'monto', 100,
  '[{"descripcion":"[SINT] Línea libre sin producto","cantidad":1,"precio":5000,"tasa_itbis":18}]'::jsonb) AS f5 \gset
-- F6: anulada
SELECT public.crear_factura('a2000000-0000-4000-8000-000000000001', 'B01', 'contado', current_date - 10, 'monto', 0,
  '[{"producto_id":"a4000000-0000-4000-8000-000000000001","descripcion":"[SINT] Producto con ITBIS 18%","cantidad":1,"precio":1000,"tasa_itbis":18}]'::jsonb) AS f6 \gset
-- F7: crédito que se cierra (saldo incobrable)
SELECT public.crear_factura('a2000000-0000-4000-8000-000000000002', 'B01', 'credito', current_date - 120, 'monto', 0,
  '[{"descripcion":"[SINT] Servicio antiguo","cantidad":1,"precio":2000,"tasa_itbis":18}]'::jsonb) AS f7 \gset
-- F8: B15 gubernamental, crédito, al día
SELECT public.crear_factura('a2000000-0000-4000-8000-000000000005', 'B15', 'credito', current_date - 5, 'monto', 0,
  '[{"producto_id":"a4000000-0000-4000-8000-000000000004","descripcion":"[SINT] Servicio de consultoría","cantidad":2,"precio":3000,"tasa_itbis":18}]'::jsonb,
  jsonb_build_array(jsonb_build_object('fecha', current_date + 25, 'monto', 7080))) AS f8 \gset

-- 2e. Cobros (RPC registrar_cobro, la versión de 6 parámetros que usa la UI)
SELECT public.registrar_cobro(_factura_id => :'f3', _monto => 11800, _metodo => 'transferencia', _fecha => current_date - 44,
  _banco_id => 'a1000000-0000-4000-8000-000000000001', _nota => '[SINT] Cuota 1') AS c1 \gset
SELECT public.registrar_cobro(_factura_id => :'f3', _monto => 5000, _metodo => 'cheque', _fecha => current_date - 10,
  _banco_id => 'a1000000-0000-4000-8000-000000000002', _nota => '[SINT] Abono parcial cuota 2') AS c2 \gset
SELECT public.registrar_cobro(_factura_id => :'f4', _monto => 1180, _metodo => 'efectivo', _fecha => current_date - 25,
  _banco_id => NULL, _nota => '[SINT] Pago total') AS c3 \gset
SELECT public.registrar_cobro(_factura_id => :'f5', _monto => 2000, _metodo => 'deposito', _fecha => current_date - 15,
  _banco_id => 'a1000000-0000-4000-8000-000000000001', _nota => '[SINT] Cobro que se anulará') AS c4 \gset
SELECT public.anular_cobro(:'c4', '[SINT] Depósito devuelto');

-- 2f. Anular y cerrar facturas
SELECT public.anular_factura(:'f6', '[SINT] Error en la factura');
SELECT public.cerrar_factura(:'f7', '[SINT] Saldo incobrable');

-- 2g. Cotizaciones (RPC crear_cotizacion; los cambios de estado los hace la UI con un update)
SELECT public.crear_cotizacion('a2000000-0000-4000-8000-000000000001', current_date - 3, 15, 'monto', 0, '[SINT] Borrador',
  '[{"producto_id":"a4000000-0000-4000-8000-000000000001","descripcion":"[SINT] Producto con ITBIS 18%","cantidad":5,"precio":1000,"tasa_itbis":18}]'::jsonb) AS q1 \gset
SELECT public.crear_cotizacion('a2000000-0000-4000-8000-000000000002', current_date - 6, 15, 'porcentaje', 5, '[SINT] Enviada',
  '[{"descripcion":"[SINT] Servicio","cantidad":3,"precio":3000,"tasa_itbis":18}]'::jsonb) AS q2 \gset
SELECT public.crear_cotizacion('a2000000-0000-4000-8000-000000000002', current_date - 8, 30, 'monto', 0, '[SINT] Aprobada',
  '[{"descripcion":"[SINT] Servicio","cantidad":1,"precio":3000,"tasa_itbis":18}]'::jsonb) AS q3 \gset
SELECT public.crear_cotizacion('a2000000-0000-4000-8000-000000000003', current_date - 9, 15, 'monto', 0, '[SINT] Rechazada',
  '[{"descripcion":"[SINT] Servicio","cantidad":1,"precio":1500,"tasa_itbis":18}]'::jsonb) AS q4 \gset
SELECT public.crear_cotizacion('a2000000-0000-4000-8000-000000000004', current_date - 60, 15, 'monto', 0, '[SINT] Vencida',
  '[{"descripcion":"[SINT] Servicio","cantidad":1,"precio":800,"tasa_itbis":18}]'::jsonb) AS q5 \gset
SELECT public.crear_cotizacion('a2000000-0000-4000-8000-000000000001', current_date - 12, 30, 'monto', 0, '[SINT] Se convertirá en factura',
  '[{"producto_id":"a4000000-0000-4000-8000-000000000003","descripcion":"[SINT] Producto exento","cantidad":4,"precio":500,"tasa_itbis":0}]'::jsonb) AS q6 \gset
UPDATE public.cotizaciones SET estado = 'enviada'   WHERE id IN (:'q2', :'q3', :'q4', :'q6');
UPDATE public.cotizaciones SET estado = 'aprobada'  WHERE id IN (:'q3', :'q6');
UPDATE public.cotizaciones SET estado = 'rechazada' WHERE id = :'q4';
UPDATE public.cotizaciones SET estado = 'vencida'   WHERE id = :'q5';
SELECT public.convertir_cotizacion_a_factura(:'q6', 'B01', 'contado') AS f9 \gset

-- 2h. Conduces (RPC crear_conduce / crear_conduce_desde_factura / cambiar_estado_conduce)
SELECT public.crear_conduce('a2000000-0000-4000-8000-000000000001', current_date - 2, 'Calle A 1', '[SINT] Transportes Ficticios', 'A000000', '[SINT] Borrador',
  '[{"producto_id":"a4000000-0000-4000-8000-000000000001","descripcion":"[SINT] Producto con ITBIS 18%","cantidad":2,"unidad":"unidad"}]'::jsonb) AS d1 \gset
SELECT public.crear_conduce('a2000000-0000-4000-8000-000000000002', current_date - 7, 'Calle B 2', '[SINT] Transportes Ficticios', 'A000001', '[SINT] Despachado',
  '[{"descripcion":"[SINT] Material","cantidad":10,"unidad":"caja"}]'::jsonb) AS d2 \gset
SELECT public.crear_conduce('a2000000-0000-4000-8000-000000000003', current_date - 9, 'Calle C 3', NULL, NULL, '[SINT] Entregado',
  '[{"descripcion":"[SINT] Material","cantidad":1,"unidad":"unidad"}]'::jsonb) AS d3 \gset
SELECT public.crear_conduce('a2000000-0000-4000-8000-000000000004', current_date - 4, NULL, NULL, NULL, '[SINT] Anulado',
  '[{"descripcion":"[SINT] Material","cantidad":3,"unidad":"unidad"}]'::jsonb) AS d4 \gset
SELECT public.crear_conduce_desde_factura(:'f1') AS d5 \gset
SELECT public.cambiar_estado_conduce(:'d2', 'despachado');
SELECT public.cambiar_estado_conduce(:'d3', 'despachado');
SELECT public.cambiar_estado_conduce(:'d3', 'entregado', '[SINT] Recibido Por Ficticio', current_date - 8);
SELECT public.cambiar_estado_conduce(:'d4', 'anulado', NULL, NULL, '[SINT] Pedido cancelado');

-- 2i. Facturas recurrentes (insert directo, como recurrentes.tsx)
INSERT INTO public.facturas_recurrentes (id, tenant_id, nombre, cliente_id, tipo_ncf, condicion_pago, frecuencia, dia_emision,
  fecha_inicio, proxima_emision, activo, created_by) VALUES
  ('a5000000-0000-4000-8000-000000000001', :'t_alfa', '[SINT] Iguala mensual', 'a2000000-0000-4000-8000-000000000001', 'B01', 'credito', 'mensual', 1,
   current_date - 90, (date_trunc('month', current_date) + interval '1 month')::date, true, 'a0000000-0000-4000-8000-000000000001'),
  ('a5000000-0000-4000-8000-000000000002', :'t_alfa', '[SINT] Contrato pausado', 'a2000000-0000-4000-8000-000000000002', 'B01', 'contado', 'trimestral', 15,
   current_date - 200, current_date + 40, false, 'a0000000-0000-4000-8000-000000000001');
INSERT INTO public.factura_recurrente_lineas (tenant_id, recurrente_id, descripcion, cantidad, precio, tasa_itbis) VALUES
  (:'t_alfa', 'a5000000-0000-4000-8000-000000000001', '[SINT] Servicio mensual', 1, 10000, 18),
  (:'t_alfa', 'a5000000-0000-4000-8000-000000000002', '[SINT] Mantenimiento trimestral', 1, 6000, 18);

-- 2j. Gastos (insert + RPC registrar_gasto, como gastos.tsx; pago con registrar_pago_gasto)
SELECT id AS cta_gasto FROM public.cuentas_contables WHERE tenant_id = :'t_alfa' AND codigo = '6.1.01' \gset
SELECT id AS cta_banco FROM public.cuentas_contables WHERE tenant_id = :'t_alfa' AND codigo = '1.1.01.02' \gset
INSERT INTO public.gastos (id, tenant_id, fecha, proveedor_id, ncf, tipo_ncf_compra, categoria, concepto, cuenta_gasto_id,
  condicion_pago, fecha_vencimiento, subtotal, itbis, itbis_retenido, isr_retenido, total, cuenta_pago_id, notas, created_by) VALUES
  ('a6000000-0000-4000-8000-000000000001', :'t_alfa', current_date - 35, 'a3000000-0000-4000-8000-000000000001', 'B0100000901', 'B01', '05_operacionales',
   '[SINT] Papelería de oficina', :'cta_gasto', 'contado', NULL, 2000, 360, 0, 0, 2360, :'cta_banco', NULL, 'a0000000-0000-4000-8000-000000000001'),
  ('a6000000-0000-4000-8000-000000000002', :'t_alfa', current_date - 25, 'a3000000-0000-4000-8000-000000000002', 'B0100000902', 'B01', '02_trabajos_suministros',
   -- total = subtotal + ITBIS, como gastos.tsx (las retenciones NO se restan del total; registrar_gasto las resta del neto)
   '[SINT] Servicio técnico a crédito', :'cta_gasto', 'credito', current_date + 5, 10000, 1800, 0, 1000, 11800, NULL, NULL, 'a0000000-0000-4000-8000-000000000001'),
  ('a6000000-0000-4000-8000-000000000003', :'t_alfa', current_date - 15, 'a3000000-0000-4000-8000-000000000003', 'B1100000903', 'B11', '09_otros',
   '[SINT] Compra a informal (B11)', :'cta_gasto', 'credito', current_date - 1, 3000, 0, 0, 0, 3000, NULL, NULL, 'a0000000-0000-4000-8000-000000000001');
SELECT public.registrar_gasto('a6000000-0000-4000-8000-000000000001');
SELECT public.registrar_gasto('a6000000-0000-4000-8000-000000000002');
SELECT public.registrar_gasto('a6000000-0000-4000-8000-000000000003');
SELECT public.registrar_pago_gasto('a6000000-0000-4000-8000-000000000002', 4000, :'cta_banco', current_date - 10, 'transferencia');

RESET ROLE;

-- -----------------------------------------------------------------------------
-- 3. Super admin: activa la suscripción y el módulo de nómina de Alfa
--    (superadmin.tsx actualiza la suscripción con el usuario super_admin)
-- -----------------------------------------------------------------------------
SELECT set_config('request.jwt.claims',
  '{"sub":"c0000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal1"}', true);
SET LOCAL ROLE authenticated;
UPDATE public.suscripciones SET estado = 'activa', fecha_inicio = current_date - 90, fecha_termino = current_date + 275,
  activado_por = 'c0000000-0000-4000-8000-000000000001', activado_at = now(),
  nomina_estado = 'activa', nomina_fecha_inicio = current_date - 90, nomina_activado_at = now(),
  nomina_activado_por = 'c0000000-0000-4000-8000-000000000001'
WHERE tenant_id = :'t_alfa';
RESET ROLE;

-- -----------------------------------------------------------------------------
-- 4. Nómina de ALFA — actuando como el contador (rol con acceso a nómina en el menú)
-- -----------------------------------------------------------------------------
SELECT set_config('request.jwt.claims',
  '{"sub":"a0000000-0000-4000-8000-000000000002","role":"authenticated","aal":"aal1"}', true);
SET LOCAL ROLE authenticated;

INSERT INTO public.departamentos (id, tenant_id, nombre) VALUES
  ('a7000000-0000-4000-8000-000000000001', :'t_alfa', '[SINT] Administración'),
  ('a7000000-0000-4000-8000-000000000002', :'t_alfa', '[SINT] Ventas');
INSERT INTO public.cargos (id, tenant_id, nombre) VALUES
  ('a8000000-0000-4000-8000-000000000001', :'t_alfa', '[SINT] Gerente'),
  ('a8000000-0000-4000-8000-000000000002', :'t_alfa', '[SINT] Vendedor'),
  ('a8000000-0000-4000-8000-000000000003', :'t_alfa', '[SINT] Asistente');
INSERT INTO public.empleados (id, tenant_id, codigo, nombres, apellidos, cedula, sexo, departamento_id, cargo_id,
  tipo_contrato, forma_pago, salario_base, fecha_ingreso, dependientes, estado, banco, cuenta_bancaria, email, telefono) VALUES
  ('a9000000-0000-4000-8000-000000000001', :'t_alfa', 'E001', '[SINT] Elena', 'Empleada Gerente', '99900001001', 'F', 'a7000000-0000-4000-8000-000000000001', 'a8000000-0000-4000-8000-000000000001',
   'indefinido', 'mensual', 120000, current_date - 900, 2, 'activo', '[SINT] Banco Ficticio Uno', '0000000001', 'elena@ingresaas-sintetico.test', '809-555-0131'),
  ('a9000000-0000-4000-8000-000000000002', :'t_alfa', 'E002', '[SINT] Víctor', 'Empleado Vendedor', '99900001002', 'M', 'a7000000-0000-4000-8000-000000000002', 'a8000000-0000-4000-8000-000000000002',
   'indefinido', 'mensual', 35000, current_date - 400, 0, 'activo', '[SINT] Banco Ficticio Dos', '0000000002', NULL, '809-555-0132'),
  ('a9000000-0000-4000-8000-000000000003', :'t_alfa', 'E003', '[SINT] Sara', 'Empleada Suspendida', '99900001003', 'F', 'a7000000-0000-4000-8000-000000000002', 'a8000000-0000-4000-8000-000000000003',
   'fijo', 'mensual', 25000, current_date - 200, 1, 'suspendido', NULL, NULL, NULL, NULL),
  ('a9000000-0000-4000-8000-000000000004', :'t_alfa', 'E004', '[SINT] Tomás', 'Empleado Saliente', '99900001004', 'M', 'a7000000-0000-4000-8000-000000000001', 'a8000000-0000-4000-8000-000000000003',
   'indefinido', 'mensual', 30000, current_date - 700, 0, 'activo', NULL, NULL, NULL, NULL);

-- C3 (B-013): los préstamos se registran con su asiento (débito 1.1.02.02, crédito banco), como en la app
SELECT public.registrar_prestamo_empleado('a9000000-0000-4000-8000-000000000002', 20000, 2000, current_date - 60,
  (SELECT id FROM public.cuentas_contables WHERE tenant_id = :'t_alfa' AND codigo = '1.1.01.02'), true, '[SINT] Préstamo personal');
INSERT INTO public.ausencias (tenant_id, empleado_id, tipo, fecha_inicio, fecha_fin, dias, con_goce, notas, created_by) VALUES
  (:'t_alfa', 'a9000000-0000-4000-8000-000000000001', 'vacaciones', current_date - 20, current_date - 14, 5, true, '[SINT] Vacaciones', 'a0000000-0000-4000-8000-000000000002'),
  (:'t_alfa', 'a9000000-0000-4000-8000-000000000003', 'licencia_medica', current_date - 10, current_date + 5, 12, true, '[SINT] Licencia ficticia', 'a0000000-0000-4000-8000-000000000002');

-- Terminación: NO se puede crear con el esquema vivo. registrar_terminacion → calcular_prestaciones
-- falla siempre (EXTRACT(EPOCH FROM date - date): date - date es integer). Ver B-012.
-- No se simula con un INSERT directo: la app actual no puede producir ese estado.
-- El empleado E004 queda 'activo'.

-- Nómina regular del mes anterior: procesada, cerrada y pagada
INSERT INTO public.nominas (id, tenant_id, nombre, forma_pago, periodo_inicio, periodo_fin, fecha_pago, tipo, created_by) VALUES
  ('aa000000-0000-4000-8000-000000000001', :'t_alfa', '[SINT] Nómina mes anterior', 'mensual',
   (date_trunc('month', current_date) - interval '1 month')::date, (date_trunc('month', current_date) - interval '1 day')::date,
   (date_trunc('month', current_date) - interval '1 day')::date, 'regular', 'a0000000-0000-4000-8000-000000000002'),
  ('aa000000-0000-4000-8000-000000000002', :'t_alfa', '[SINT] Nómina mes actual (borrador)', 'mensual',
   date_trunc('month', current_date)::date, (date_trunc('month', current_date) + interval '1 month - 1 day')::date,
   (date_trunc('month', current_date) + interval '1 month - 1 day')::date, 'regular', 'a0000000-0000-4000-8000-000000000002');
SELECT public.procesar_nomina('aa000000-0000-4000-8000-000000000001');
SELECT public.cerrar_nomina('aa000000-0000-4000-8000-000000000001');
SELECT public.registrar_pago_nomina('aa000000-0000-4000-8000-000000000001', '1.1.01.02');
SELECT public.procesar_nomina('aa000000-0000-4000-8000-000000000002');

RESET ROLE;

-- -----------------------------------------------------------------------------
-- 5. Una factura creada por el AGENTE de facturación (created_by distinto)
-- -----------------------------------------------------------------------------
SELECT set_config('request.jwt.claims',
  '{"sub":"a0000000-0000-4000-8000-000000000003","role":"authenticated","aal":"aal1"}', true);
SET LOCAL ROLE authenticated;
SELECT public.crear_factura('a2000000-0000-4000-8000-000000000004', 'B02', 'contado', current_date - 1, 'monto', 0,
  '[{"producto_id":"a4000000-0000-4000-8000-000000000005","descripcion":"[SINT] Producto bajo mínimo","cantidad":10,"precio":150,"tasa_itbis":18}]'::jsonb) AS f10 \gset
RESET ROLE;

-- -----------------------------------------------------------------------------
-- 6. Empresa BETA (para probar el aislamiento entre empresas): datos mínimos
-- -----------------------------------------------------------------------------
SELECT set_config('request.jwt.claims',
  '{"sub":"b0000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal1"}', true);
SET LOCAL ROLE authenticated;
INSERT INTO public.suscripciones (tenant_id, plan, incluye_nomina, estado, precio_plan, precio_total, limite_facturacion_mensual, metodo_pago, created_by)
VALUES (:'t_beta', 'emprendedor', false, 'pendiente', 500, 500, 150000, 'transferencia_bancaria', 'b0000000-0000-4000-8000-000000000001');
INSERT INTO public.clientes (id, tenant_id, tipo_documento, documento, razon_social, email) VALUES
  ('b2000000-0000-4000-8000-000000000001', :'t_beta', 'rnc_empresa', '999300001', '[SINT] Cliente Exclusivo de Beta SRL', 'beta-cli1@ingresaas-sintetico.test'),
  ('b2000000-0000-4000-8000-000000000002', :'t_beta', 'cedula', '99900003002', '[SINT] Cliente Persona de Beta', NULL);
SELECT public.crear_factura('b2000000-0000-4000-8000-000000000001', 'B01', 'credito', current_date - 3, 'monto', 0,
  '[{"descripcion":"[SINT] Servicio de Beta","cantidad":1,"precio":4000,"tasa_itbis":18}]'::jsonb) AS fb1 \gset
RESET ROLE;

COMMIT;

\echo 'Fixtures sintéticos cargados. Ejecutar ingresaas-sintetico-verificacion.sql para comprobar estados y aislamiento.'
