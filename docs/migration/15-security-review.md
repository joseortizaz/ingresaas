# 15 — Revisión de seguridad

Estado: **en curso** (Capa 2, adelantada por decisión del usuario el 2026-12-21). Solo esquema y datos sintéticos: pruebas en Supabase local con el esquema vivo y los fixtures, cada caso en una transacción deshecha. Nunca contra producción.

Evidencia (corpus cifrado): `.corpus/pruebas/security-definer-estatico.txt`, `prueba-idor-rpc.sql`, `idor-rpc-resultado.txt`, `prueba-b015.sql` y `b015-despues.txt`.

## 1. Hallazgo estructural
- 62 funciones en `public`; **59 son `SECURITY DEFINER`** (se saltan la RLS).
- **Las 59 son ejecutables por `anon`** (comprobado con `has_function_privilege` y en los `GRANT` del volcado). Son los privilegios por defecto de Supabase. En Supabase, cualquier función de `public` ejecutable por `anon` está publicada en `POST /rest/v1/rpc/<función>` con la clave pública de la app, que va en el bundle del navegador.
- Por tanto, cada función que no comprueba la sesión ni la empresa queda expuesta a internet.

## 2. Resultados de las pruebas (local, datos sintéticos)
| # | Atacante | Función | Intento | Resultado | Severidad | Backlog |
|---|---|---|---|---|---|---|
| 1 | anónimo | `read_email_batch` | leer la cola de correos salientes | **PERMITIDO** (lee los mensajes: destinatarios, asuntos, contenido) | **crítica**: fuga de datos personales | B-018 |
| 2 | anónimo | `enqueue_email` | encolar un correo arbitrario | **PERMITIDO** (lo enviaría el despachador como `noreply@ingresaas.net`) | **crítica**: suplantación, phishing | B-018 |
| 3 | anónimo | `delete_email` | borrar correos de la cola | denegado (sin permiso sobre el esquema `pgmq`) | — | — |
| 4 | anónimo | `get_super_admin_emails` | obtener los correos de los super admin | **PERMITIDO** (también por HTTP: 200) | media | B-018 |
| 5 | anónimo | `crear_factura_api` | crear una factura en otra empresa | **PERMITIDO** (necesita los UUID de la empresa y del cliente) | **alta** | B-018 |
| 6 | anónimo | `registrar_cobro_api` | registrar un cobro en una factura ajena | **PERMITIDO** (necesita los UUID de la empresa y de la factura) | **alta** | B-018 |
| 7 | anónimo | `emit_webhook` | emitir un webhook falso de otra empresa | **PERMITIDO** (necesita el UUID de la empresa; el evento sale firmado con el secreto del cliente) | **alta** | B-018 |
| 8 | anónimo | `siguiente_ncf_libre` | consumir NCF de otra empresa | **PERMITIDO** (también por HTTP: la secuencia B01 pasó de 7 a 9) | **alta**: huecos en la secuencia fiscal | B-018 |
| 9 | anónimo | `generar_facturas_recurrentes` | disparar la facturación recurrente de todas las empresas | **PERMITIDO** | media | B-018 |
| 10 | anónimo | `registrar_gasto` | asiento sobre un gasto ajeno | denegado *en esta prueba* ("ya tiene asiento"): la función no comprueba ni la sesión ni la empresa; sobre un gasto sin asiento se permitiría | media (por confirmar) | B-018 |
| 11 | anónimo | `seed_tenant_defaults` | volver a sembrar una empresa | denegado por una restricción única (seguro por casualidad, no por diseño) | baja | B-018 |
| 12 | anónimo | `get_cuenta_id` | leer IDs contables de otra empresa | **PERMITIDO** | baja | B-018 |
| 13 | anónimo | `crear_factura` (control) | — | denegado ("No autenticado") | — | — |
| 20 | otra empresa | `editar_cobro` | modificar un cobro ajeno | **PERMITIDO** (monto cambiado a 1,00) | **crítica**, igual que B-015 | B-019 |
| 21 | otra empresa | `anular_cobro` | anular un cobro ajeno | **PERMITIDO** | **crítica**, igual que B-015 | B-019 |
| 22–28 | otra empresa | `anular_factura`, `cerrar_factura`, `crear_conduce_desde_factura`, `registrar_movimiento_inventario`, `procesar_nomina`, `convertir_cotizacion_a_factura`, `registrar_gasto` | operar sobre datos de Alfa | denegados ("no encontrado"): filtran por empresa | — | — |
| 29 | otra empresa | `recalcular_cuotas_factura` | recalcular cuotas ajenas | **PERMITIDO** (recálculo idempotente, sin cambio de datos) | baja | B-018 |
| B-015 | anónimo / otra empresa | `registrar_pago_gasto` | pagar gastos ajenos | **PERMITIDO** en producción; arreglado en `main` (#21), **pendiente de aplicar** | crítica | B-015 |

Otros hallazgos de rol (no de empresa) en B-014: `cerrar_nomina`, `anular_factura` y otras RPC no comprueban el rol.

## 3. Quién llama legítimamente a cada función expuesta
| Función | Llamador legítimo | ¿Se puede cerrar a `anon` y `authenticated`? |
|---|---|---|
| `enqueue_email`, `read_email_batch`, `delete_email`, `move_to_dlq`, `email_queue_dispatch` | servidor con `service_role` (`/lovable/email/*`, `send-internal.server.ts`), pg_cron | Sí |
| `crear_factura_api`, `registrar_cobro_api`, `verify_api_key` | API pública v1 con `supabaseAdmin` (`service_role`) | Sí |
| `emit_webhook`, `siguiente_ncf_libre`, `get_cuenta_id`, `recalcular_cuotas_factura`, `seed_tenant_defaults`, `seed_nomina_defaults`, `marcar_cuotas_vencidas`, `calcular_isr_mensual` | otras funciones SQL, disparadores, pg_cron (se ejecutan con los privilegios del dueño) | Sí |
| `get_super_admin_emails` | ningún llamador en el código ni en SQL | Sí |
| `generar_facturas_recurrentes` | botón "Ejecutar pendientes" (`authenticated`). Procesa las plantillas de **todas** las empresas | Solo cerrar a `anon` (el alcance entre empresas va al backlog) |
| `registrar_gasto` | UI de gastos (`authenticated`) | No: necesita chequeo de empresa en el cuerpo, como B-015 |

## 4. Corrección (ADR-005)
Migración `20261221130000_fix_permisos_rpc_y_cobros_tenant.sql`, rama `fix/b018-b019-permisos-rpc`. Validada en local: 0 de 23 ataques permitidos; regresión de flujos legítimos OK; fixtures cargados con los permisos nuevos; alta de usuario OK; HTTP anon → 401. Solo quedan ejecutables por `anon` `current_tenant_id`, `has_role` e `is_super_admin` (RLS). También se comprobó `registrar_gasto` con un gasto sin asiento: antes lo permitía a anon y a otra empresa, ahora lo deniega. Evidencia: `.corpus/pruebas/b018-b019-despues.txt`. **Pendiente: que el usuario lo aplique en producción.**

## 5. Pendiente
- Revisar el resto de funciones `authenticated` en busca de parámetros de otra empresa (por ejemplo `actualizar_gasto` con una `_cuenta_pago_id` ajena, o `editar_cobro` con un `_banco_id` ajeno).
- Privilegios por defecto (`ALTER DEFAULT PRIVILEGES … TO anon`): toda función nueva nacerá expuesta. Decidirlo para el proyecto Supabase de destino (Capa 3).
- Storage (`certificados-digitales`, `tenant-assets`) y API pública v1: pendientes de prueba.
- Checklist completo: `references/checklists/security-checklist.md` en la Capa 5.

## 6. Toma de cuentas por "Agregar miembro" (B-049) — 2026-12-21
- **Código:** `addMember` (`src/lib/team.functions.ts`). Con un correo ya registrado, `createUser` falla y el código **reutiliza la cuenta existente, le asigna la contraseña provisional elegida por el administrador**, mueve el perfil a su empresa y borra sus roles de otras empresas salvo `super_admin`.
- **Requisito del atacante:** ser administrador de cualquier empresa (basta con el autorregistro, F-001) y conocer el correo de la víctima.
- **Reproducción local** (UI normal de la app, datos sintéticos; evidencia `.corpus/pruebas/toma-cuenta-resultado.txt`):

| Paso | Resultado |
|---|---|
| super.admin entra con su contraseña (antes) | 200 |
| admin.beta → Perfil de Empresa → Equipo → Agregar miembro con el correo de super.admin y una contraseña propia | "Miembro creado. Comparte la contraseña provisional." |
| super.admin con su contraseña (después) | **400** |
| super.admin con la contraseña del atacante | **200** |
| Roles de la cuenta tomada | **super_admin** + agente_facturacion |
| Datos visibles con la cuenta tomada | **3 empresas, 11 facturas, 8 clientes** (todas) |

- **Agravante:** `is_super_admin()` solo comprueba el rol, no `aal2`. Con 2FA activa, el atacante con aal1 sigue leyendo por la API todo lo que permiten las políticas `super_admin_*`.
- **El resto de funciones de equipo** (`updateMemberRole`, `removeMember`, `resetMemberPassword`, `resetMemberMfa`) **sí** comprueban que el usuario objetivo sea de la misma empresa.
- **Despliegue del arreglo:** es código del Worker, no SQL. Requiere publicar la app (hoy la despliega Lovable, U-002/U-020).

## 7. Escritura directa en tablas fiscales y contables (B-061) — 2026-12-21

Las políticas de INSERT/UPDATE/DELETE de `facturas`, `cobros` y asientos permitían a los roles de la empresa escribir por PostgREST sin pasar por las RPC. Verificado en local (SQL y HTTP con la clave pública):

| Caso | Rol | Antes | Después (ADR-007) |
|---|---|---|---|
| Cambiar total y estado de una factura emitida | agente | permitido | 403 `42501` |
| Cambiar el NCF de una factura emitida | agente | permitido | 403 `42501` |
| Insertar un cobro sin asiento | agente | permitido | 403 `42501` |
| Borrar una factura emitida (cascada a cobros) | contador | permitido | 403 `42501` |
| Borrar líneas de asiento | contador | permitido | 403 `42501` |
| Guardar `fecha_vencimiento` (flujo de la UI) | agente | permitido | permitido |

Evidencia: `.corpus/pruebas/escritura-directa-resultado.txt` y `.corpus/pruebas/b061-resultado.txt`.
