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

## 8. Plan de seguridad y datos personales (Capa 3) — 2026-12-21

Según `references/checklists/security-checklist.md` y `pii-and-sensitive-data.md`. Estado hoy y slice que lo cierra; la revisión integral es la Capa 5.

| Punto | Estado hoy | Plan | Slice |
|---|---|---|---|
| RLS en toda tabla expuesta, probada por rol y anónimo | RLS en las 45; probada con fixtures; escritura directa corregida (B-061) | Pruebas SQL por rol y anónimas en CI | S1, R1–R4 |
| Autorización en el servidor, no solo en la UI | Guardas solo en el cliente (B-011); RPC sin chequeo de rol (B-014) | Réplica: igual (documentado); corrección en C1 | C1 |
| IDOR (cambiar un id) | Probado: aislamiento entre empresas correcto tras B-015/B-019 | `idor-checklist` en R1–R4 | R1–R4 |
| Un usuario no puede asignarse un rol | Políticas de `user_roles` correctas; B-049 corregido (pendiente de publicar) | Prueba en CI | R1 |
| Sin claves de servicio en el cliente, bundle ni historial | `.env` versionado con valores (07-integrations); claves públicas de respaldo en `vite.config.ts` | Quitar respaldos (S1); **rotar todas las claves al crear los servicios propios** (las de Lovable Cloud dejan de usarse en el corte) | S1, S6 |
| `.env*` ignorado y claves expuestas rotadas | `.env` en git | `.gitignore` + claves nuevas en Supabase/Cloudflare/Resend propios | S1, S6 |
| CORS y URLs de redirección restringidas | Sin revisar en Lovable Cloud | Configurar en el Supabase propio (solo `ingresaas.net` y pruebas) | S2, S6 |
| Validación de entrada en el servidor | Parcial (zod en la API; RPC sin validar importes, B-032/B-048) | Réplica igual; C2/C3 | C2, C3 |
| Sin HTML sin sanear | Correo transaccional acepta contenido del cliente (B-025) | C1 | C1 |
| Subidas limitadas por tipo, tamaño y política | Políticas de storage desconocidas (U-028) | Exportar y replicar en S2; revisar en C1 | S2, C1 |
| Límite de peticiones en inicio de sesión y endpoints costosos | Turnstile en alta/login; límite de la API nunca aplicado (`api_rate_limit_counters` ausente) | Límites de Supabase Auth; API en C1 | S2, C1 |
| Datos personales fuera de logs, URLs y mensajes de error | `email_send_log` guarda destinatarios; `ERROR_WEBHOOK_URL` | Revisar en C1; retención de logs | C1 |
| Respaldos y restauración probada | B0 probado (salvo 4 tablas) | Respaldo nuevo antes de S5 y de S6; restauración probada en el Supabase propio | S5, S6 |
| Avisos de dependencias resueltos o aceptados | 132 avisos (`01-reference-corpus.md`) | Aceptación razonada en S1; actualización en C5 | S1, C5 |
| Datos reales fuera de Claude Code | Cumplido | ADR-012: el usuario ejecuta la migración y comparte solo conteos | S5, S6 |

### 8.1 Avisos de dependencias: aceptación razonada (S1, 2026-12-21)

Base: `bun audit` de la Capa 1 (132 avisos en 29 paquetes; `01-reference-corpus.md`). Durante la fase A no se actualizan dependencias (cambiaría el comportamiento y la publicación desde Lovable, ADR-014); se actualizan en C5.

| Paquete | Exposición | Decisión hasta C5 | Motivo |
|---|---|---|---|
| `seroval` 1.5.6 (crítico) | Producción (Worker/SSR) | **Riesgo aceptado temporalmente; prioridad 1 en C5** (o antes como corrección urgente si aparece explotación) | Lo fija un `overrides` del bot; cambiarlo exige probar TanStack Start completo |
| `xlsx` 0.18.5 | Producción (solo escritura de reportes) | Aceptado | Los fallos afectan a la lectura de archivos; la app solo escribe |
| `zod` 3.x | API pública | Aceptado hasta C1/C5 | Agotamiento de memoria con colecciones enormes; mitigación: límites de tamaño en C1 |
| `dompurify` vía `jspdf` | Navegador | Aceptado | `jspdf.html()` no se usa |
| `vite`, `vitest`, `eslint`, `esbuild`, `wrangler`/`miniflare` y demás | Solo desarrollo y build | Aceptado | No se despliegan; el servidor de desarrollo no se expone en red |
| `engine.io`/`socket.io-parser` vía `react-email` | Herramienta | Aceptado (U-018) | El servidor de vista previa no se despliega |

**Actualización C5a (2026-12-29).** `bun audit`: de 132 avisos (5 críticos) a **44** (0 críticos, 17 altos, 21 moderados, 6 bajos). Corregidos: `seroval` 1.9.11 (override), `zod` 4.6.7, `xlsx` 0.20.3 (distribución oficial de SheetJS desde `cdn.sheetjs.com`), `dompurify` 3.5.0, `vite` 7.3.8, `vitest` 4.1.12 (y `tinypool`), `cross-spawn`, `brace-expansion`, `fast-uri`, `js-yaml`, `nanoid`, `postcss` y otros dentro de rango; `react-email` retirado (U-018). Quedan, con riesgo aceptado:

| Paquete | Exposición | Decisión | Motivo |
|---|---|---|---|
| `domutils` 3.2.2 (vía `@react-email/render` → `html-to-text` → `htmlparser2`) | Worker (texto plano de los correos) | Aceptado | Bloqueos por HTML anidado de forma extrema; solo procesa nuestras plantillas, no HTML de terceros. No hay versión compatible corregida (la 4.x no la admite `htmlparser2`) |
| `undici`, `ws`, `sharp`, `esbuild` (vía `wrangler`/`miniflare` 4) | Solo el servidor local de desarrollo y pruebas (`wrangler dev`) | Aceptado | En producción el Worker corre en Cloudflare. La versión con los arreglos (`@cloudflare/vite-plugin` 1.72.4, miniflare 5) hace caer el runtime local en Windows (2 caídas por ronda R2 tras enviar un correo; con miniflare 4, 0): `@cloudflare/vite-plugin` se fija en 1.33.1 hasta que se corrija. No exponer `wrangler dev` en la red |
| `minimatch` (vía `eslint`) | Solo desarrollo | Aceptado | No se despliega |

Protección de la cadena de suministro: `bunfig.toml` impide instalar versiones publicadas hace menos de 24 h.

## 9. Rutas nuevas de la infraestructura propia (revisar en la Capa 5)

| Ruta | Slice | Protección | Qué hace | Probado |
|---|---|---|---|---|
| `POST /api/auth/email-hook` | S4 | Firma Standard Webhooks con `SEND_EMAIL_HOOK_SECRET` (tolerancia 5 min, comparación en tiempo constante) | Encola correos de autenticación (cola auth_emails) | Firma válida, alterada, vieja, otro secreto (unitarias); firma falsa → 401 (local) |
| `POST /api/email/resend-webhook` | S4 | Firma Svix con `RESEND_WEBHOOK_SECRET` | Escribe en `suppressed_emails` y `email_send_log` (solo rebote permanente y queja) | Ídem; queja firmada → supresión (local) |
| `POST /lovable/email/queue/process` (existente) | S4 | Bearer con la clave de servicio (sin cambios) | Envía por Resend si hay `RESEND_API_KEY` | Extremo a extremo local |
