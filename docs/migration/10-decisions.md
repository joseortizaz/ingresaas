# 10 — Decisiones (ADR)

## ADR-001 — Congelar la edición en Lovable durante la migración

- **Fecha:** 2026-12-20 (sesión 1, Capa 1).
- **Contexto:** el bot de Lovable (`gpt-engineer-app[bot]`) hacía commits directos en `main`; el último fue `9cfa3c4`, el 2026-11-20. Cualquier edición nueva en Lovable desfasaría el corpus de referencia, tomado en ese commit, y rompería la comparación de "sin regresión" (U-009).
- **Opciones:**
  1. Seguir editando en Lovable y volver a capturar el corpus en cada cambio.
  2. Congelar la edición en Lovable mientras dure la migración.
- **Decisión:** opción 2, tomada por el usuario. Nadie edita el proyecto en Lovable (ni con prompts, ni con el editor visual, ni con el conector) hasta que se complete la salida de Lovable.
- **Alcance:**
  - La app publicada **sigue funcionando** en Lovable Cloud. Lo que se congela es la edición, no el servicio.
  - Los cambios urgentes en producción se hacen en el repo, en una rama con PR y con aprobación del usuario, y se registran en `09-migration-log.md` como desviación del corpus.
  - Lovable no ofrece un bloqueo técnico. La congelación es una regla de proceso. Una salvaguarda técnica posible sería proteger `main` en GitHub para exigir PR. Está pendiente de que el usuario la decida, porque podría afectar a la sincronización de Lovable.
- **Consecuencias:**
  - El corpus sigue siendo válido en `9cfa3c4`.
  - Al inicio de cada sesión, comprobar que en `main` no hay commits nuevos del bot: `git fetch && git log 9cfa3c4..origin/main --format='%h %an %s'`. Si aparece alguno, registrarlo como incidencia y evaluar si hay que volver a capturar.
- **Contratos relacionados:** ninguno todavía.

## ADR-018 — Reglas de facturas y cobros (C2a)

- **Fecha:** 2026-12-28 (fase B).
- **Contexto:** editar una factura fallaba siempre (B-024), el pago inicial también (B-032) y editar un cobro dejaba el cobro sin asiento (B-021). Al corregirlos había que fijar reglas que el original no tenía.
- **Decisión (usuario):** no se editan facturas con cobros activos (primero se anulan); la fecha de una factura editada no cambia de mes (período fiscal del 607); un cobro debe ser mayor que cero, no superar el saldo y no aplicarse a facturas anuladas, cerradas o ya pagadas; efectivo (y pago inicial) se contabiliza en Caja General (1.1.01.01) y transferencia, depósito y cheque en Banco Principal (1.1.01.02), igual en la app y en la API. Los cobros que perdieron su asiento se reparan **según su método** (en producción había 15 de 652).
- **Consecuencias:** los cobros anteriores registrados por banco siguen en Caja (no se reescribe el pasado). La reparación es una función de servidor (`reparar_asientos_cobros`) idempotente y auditada.

## ADR-017 — Permisos de las funciones de escritura (C1b)

- **Fecha:** 2026-12-26 (fase B).
- **Contexto:** las funciones de escritura leían la empresa del perfil (sin exigir la 2FA, B-052) y casi ninguna comprobaba el rol (B-014): la interfaz solo controla qué módulos aparecen en el menú.
- **Decisión:** cada función toma la empresa de `current_tenant_id()` (exige aal2 si el usuario tiene 2FA) y exige el rol que ve su módulo en el menú: facturación, cotizaciones, conduces, cobros, clientes e inventario → administrador, contador y agente; gastos y nómina → administrador y contador; recurrentes → administrador y agente. **Decisiones del usuario:** anular y cerrar facturas, solo **administrador y contador**; anular y editar cobros, **administrador, agente y contador**. `is_super_admin()` exige aal2 al consultarse por el propio super admin.
- **Consecuencias:** el agente ya no puede anular ni cerrar facturas ni tocar la nómina por ninguna vía; una sesión sin la 2FA no escribe. La migración `20261226140000_permisos_rpc.sql` se generó a partir de las definiciones vigentes (cambio mecánico revisado función a función) y la prueba `prueba-c1b-permisos` fija la matriz.

## ADR-016 — Correo propio: proveedor por entorno y hook nativo de Supabase

- **Fecha:** 2026-12-22 (Capa 4, S4). Desarrolla ADR-010.
- **Contexto:** el procesador de la cola solo dependía de Lovable en la llamada de envío; los correos de autenticación llegan por un webhook firmado por Lovable y las supresiones por otro. Producción debe seguir enviando por Lovable hasta el corte (ADR-014).
- **Decisión:** (propuesta de diseño, dentro de S4)
  1. **Proveedor por entorno:** `src/lib/email/proveedor.server.ts` envía por Resend si el Worker tiene `RESEND_API_KEY` y por Lovable si no. Producción no tiene esa clave: no cambia. Remitente propio con `EMAIL_FROM` (IngreSaaS, B-003); baja en un clic con `List-Unsubscribe` hacia `/email/unsubscribe`.
  2. **Autenticación por el hook nativo "Send Email" de Supabase** (`/api/auth/email-hook`, firma Standard Webhooks) en vez de SMTP: conserva las plantillas React, los asuntos y la cola tal cual.
  3. **Supresiones por webhooks de Resend** (`/api/email/resend-webhook`, firma Svix) con la misma escritura que la ruta de Lovable.
  Las rutas `/lovable/email/*` siguen para producción y se retiran en S7.
- **Consecuencias:** nuevos secretos del Worker: `RESEND_API_KEY`, `EMAIL_FROM`, `SEND_EMAIL_HOOK_SECRET`, `RESEND_WEBHOOK_SECRET` (y `EMAIL_UNSUBSCRIBE_BASE_URL` opcional). Dos rutas públicas nuevas, protegidas por firma (`15-security-review.md`).

## ADR-015 — Supabase propio en `infra/` y cola de correo sin la URL de Lovable

- **Fecha:** 2026-12-22 (Capa 4, S2).
- **Contexto:** (1) ADR-014 exige que `main` siga publicable desde Lovable; poner la migración base en `supabase/migrations` arriesga que Lovable la vea o la intente aplicar en producción. (2) El volcado mostró que `email_queue_dispatch` y `email_queue_wake` llaman a una **URL fija del proyecto de Lovable** con la clave de servicio leída del vault: una base propia que la conservara enviaría su clave de servicio a Lovable.
- **Decisión:** (propuesta de diseño, dentro de S2) el Supabase propio vive en un proyecto de Supabase CLI aparte, `infra/supabase/` (`--workdir infra`), con su migración base, las 4 correcciones y las pruebas; `supabase/` y `drizzle/` no se tocan hasta el corte (archivar las migraciones históricas y retirar `drizzle/` pasan de S2 a S6). En la base, la URL del procesador de la cola se lee del secreto `email_queue_process_url` del vault; si no existe, no se envía nada. S4 sustituye el procesador por Resend.
- **Consecuencias:** en S6, `infra/` pasa a ser el único proyecto de Supabase del repo. Nuevo secreto por entorno (`email_queue_process_url`). En producción (Lovable Cloud) nada cambia.

## ADR-014 — `main` sigue siendo publicable desde Lovable hasta el corte

- **Fecha:** 2026-12-21 (Capa 4, planificación de S1).
- **Contexto:** producción se publica desde Lovable a partir de `main` hasta el corte (S6); B-049 sigue pendiente de publicar y las correcciones urgentes (ADR-011) usan ese cauce. Lovable construye con su propia configuración y con el `.env` versionado y las claves de respaldo de `vite.config.ts`.
- **Decisión:** (propuesta de diseño, ajuste del plan aprobado) ningún cambio fusionado en `main` antes de S6 puede romper la publicación desde Lovable. Por eso: quitar las claves de respaldo de `vite.config.ts` y sacar `.env` de git pasan de S1 a **S6**; sustituir `@lovable.dev/vite-tanstack-config` (S3) debe dejar la construcción de Lovable funcionando o hacerse en una rama que se fusiona en el corte.
- **Consecuencias:** las claves expuestas se rotan en S6 al crear los servicios propios (las de Lovable Cloud dejan de usarse); S3 se diseña con esta restricción.

## ADR-013 — Entornos: local, pruebas propio y producción propio

- **Fecha:** 2026-12-21 (Capa 3).
- **Contexto:** hoy solo existe producción en Lovable Cloud y un entorno local de validación con datos sintéticos. Salir primero (ADR-011) exige ensayar todo antes del corte.
- **Decisión:** (propuesta de diseño) tres entornos: **local** (Supabase CLI + fixtures sintéticos, ya en uso), **pruebas** (proyecto Supabase propio + Worker de Cloudflare propio, solo datos sintéticos) y **producción** (proyecto Supabase propio + Worker propio en `ingresaas.net`). Lovable Cloud sigue intacto y congelado hasta el corte y como vuelta atrás durante el periodo estable.
- **Consecuencias:** dos proyectos Supabase y dos Workers en las cuentas del usuario; las migraciones se aplican primero en pruebas; los secretos los crea el usuario en cada entorno. Coste: plan gratuito o Pro de Supabase según volumen (conteos pendientes).

## ADR-012 — Migración de usuarios, datos y archivos la ejecuta el usuario

- **Fecha:** 2026-12-21 (Capa 3).
- **Contexto:** datos SENSIBLES (dossier §2): Claude Code no puede leer filas reales (`pii-and-sensitive-data.md`). Hay que mover usuarios con sus contraseñas y factores TOTP, 45 tablas y 2 buckets.
- **Decisión:** (propuesta de diseño) Claude Code prepara y prueba los scripts con datos sintéticos; **el usuario los ejecuta** con los datos reales y comparte solo conteos y códigos de error. Usuarios: se prefiere copiar `auth.users`, `auth.identities` y `auth.mfa_factors` con sus hashes (los usuarios conservan contraseña y 2FA); si Lovable Cloud no lo permite (U-004), plan B: restablecimiento de contraseña obligatorio con aviso por correo y nueva activación de la 2FA. Archivos: descarga y subida de los buckets (U-007). Orden de carga por FK con disparadores desactivados (`06-database.md` §10).
- **Concreción (S5, 2026-12-23):** sin `service_role` ni conexión directa a Lovable Cloud, la fuente es la exportación oficial ("Export data", `.backup` de `pg_dump` personalizado). `infra/migracion/`: `inspeccionar.mjs` (solo el índice), `cargar.mjs` (auth.users, identities y mfa_factors + public con secuencias, en una transacción con `session_replication_role = replica`, que Supabase permite a `postgres` mediante supautils; comprobado en `ingresaas-pruebas`), `subir-archivos.mjs`, `contar.mjs` + `conteos.sql` y `probar-acceso.mjs`. Ensayo sintético completo en `infra/migracion/ensayo/` y en el CI.
- **Decisión del usuario (2026-12-24):** se cargan también `api_keys` (1) y `webhook_endpoints` (1, activo) con `--incluir=api_keys,webhook_endpoints`, para que la integración existente siga funcionando sin reconfigurarla; el historial `webhook_deliveries` no se copia. En la carga final de S6 se usará la misma opción. `tenant_certificados_digitales` y el bucket `certificados-digitales` están vacíos en origen.
- **Consecuencias:** un ensayo completo en pruebas antes del corte (slice S6); conteos comparados por el usuario; tablas excluidas de B0 tratadas aparte (claves de API y secretos de webhook se regeneran; certificados e-CF fuera de la réplica).

## ADR-011 — Estrategia: salir de Lovable primero, corregir después

- **Fecha:** 2026-12-21 (Capa 3).
- **Contexto:** hay ~60 elementos en el backlog. Corregirlos antes del corte obligaría a aplicarlos a través de Lovable (SQL + publicación), con la edición congelada (ADR-001).
- **Opciones:** 1) salir primero; 2) corregir primero; 3) en paralelo.
- **Decisión:** usuario, **opción 1**. Primero se lleva la app tal cual (réplica, con las correcciones ya aplicadas en producción) a Supabase + Cloudflare + Resend propios, verificando cada funcionalidad con su contrato, y se corta con Lovable. Después, el backlog se corrige por slices en la infraestructura propia.
- **Consecuencias:** durante la réplica no se arreglan fallos funcionales conocidos (B-024, B-031, B-012…): se conservan como están y los contratos lo reflejan. **Excepción:** un fallo de seguridad grave sigue el cauce de corrección urgente (ADR-003/005/006/007), aplicado en producción mientras siga en Lovable Cloud.

## ADR-010 — Correo con Resend

- **Fecha:** 2026-12-21 (Capa 3).
- **Contexto:** todo el correo (autenticación y transaccional) sale por la API de Lovable (`@lovable.dev/email-js`, `notify.ingresaas.net` delegado a Lovable).
- **Opciones:** Resend; Amazon SES; SMTP de Supabase + otro proveedor.
- **Decisión:** usuario, **Resend**. Correos de autenticación: SMTP de Resend configurado en Supabase Auth (o hook de envío) con las plantillas actuales; transaccionales: la cola `pgmq` existente se conserva y el procesador envía por la API de Resend con las plantillas React Email que ya usa la app.
- **Consecuencias:** dominio de envío propio verificado por DNS (SPF, DKIM, DMARC) bajo control del usuario (U-008); se eliminan las 6 rutas `/lovable/email/*` y los paquetes `@lovable.dev/email-js` y `webhooks-js`; el remitente pasa a IngreSaaS (B-003, sin tocar la sal de certificados).

## ADR-009 — Alojamiento en Cloudflare Workers propio

- **Fecha:** 2026-12-21 (Capa 3).
- **Contexto:** la app ya corre como Worker de Cloudflare (`tanstack-start-app`), publicado por Lovable, con un cron diario.
- **Opciones:** Cloudflare propio; Vercel.
- **Decisión:** usuario, **Cloudflare Workers en la cuenta del usuario**, mismo entorno de ejecución y mismo cron.
- **Consecuencias:** se sustituye `@lovable.dev/vite-tanstack-config` por una configuración de Vite explícita (plugin de Cloudflare, sin `componentTagger`), `wrangler` propio con nombre `ingresaas`, despliegue desde GitHub Actions; dominio `ingresaas.net` en la zona DNS del usuario (U-002, U-003).

## ADR-008 — La base de datos propia parte del esquema vivo (U-015)

- **Fecha:** 2026-12-21 (Capa 3).
- **Contexto:** las 58 migraciones del repo + drizzle no reproducen la base de producción (tablas e-CF nunca aplicadas, funciones creadas por la plataforma, `rls_auto_enable` ausente; `06-database.md` §8).
- **Opciones:** 1) esquema vivo como base; 2) reproducir las migraciones históricas.
- **Decisión:** usuario, **opción 1**. Se crea una **migración base única** a partir del volcado del esquema vivo (sin objetos de la plataforma) que ya incluye B-015, B-018/B-019, B-041 y B-061; las migraciones históricas se archivan (no se borran: `supabase/migrations/_historico/` o similar) y `drizzle/` se retira (B-005).
- **Consecuencias:** `supabase db reset` reproduce producción; las migraciones nuevas parten de esa base; el volcado debe repetirse justo antes del corte por si cambió algo (diferencias comparadas por esquema, nunca por datos).

## ADR-007 — Corrección urgente de B-061 (escritura directa en tablas fiscales y contables)

- **Fecha:** 2026-12-21 (Capa 2, análisis de la base de datos).
- **Contexto:** las políticas RLS permitían INSERT/UPDATE/DELETE directos por PostgREST en `facturas`, `cobros`, asientos y tablas relacionadas. Reproducido en local: el agente cambia total, estado y NCF de una factura emitida e inserta cobros sin asiento; el contador borra facturas emitidas y líneas de asiento (B-061, `06-database.md` §4).
- **Decisión:** usuario, mismo cauce que ADR-003, ADR-005 y ADR-006: rama `fix/b061-escritura-directa`, PR y aprobación del usuario.
- **Alcance:** solo privilegios (migración `20261221150000_fix_escritura_directa_tablas_fiscales.sql`): se retiran INSERT, UPDATE, DELETE y TRUNCATE a `anon` y `authenticated` en `facturas`, `factura_lineas`, `factura_cuotas`, `cobros`, `asientos_contables`, `asiento_lineas`, `movimientos_inventario`; se conserva `UPDATE (fecha_vencimiento)` en `facturas`, la única escritura directa de la UI (`facturas.nueva.tsx`). Lectura, políticas, RPC (SECURITY DEFINER), disparadores y servidor (`service_role`) no cambian. Sin cambios de código.
- **Verificación:** local con fixtures, por SQL y por HTTP con la clave pública: los 5 ataques devuelven `42501 permission denied` (HTTP 403); guardar `fecha_vencimiento` y leer siguen funcionando; las verificaciones en lote P1, P2 y P3 dan el mismo resultado antes y después; aplicar dos veces no da error. Evidencia: `.corpus/pruebas/b061-resultado.txt`.
- **Despliegue:** SQL en el editor de Lovable Cloud, después de B-015, B-018/B-019 y B-041. No requiere publicar la app.
- **Consecuencias:** cualquier escritura en esas tablas debe pasar por una RPC. Riesgo residual: cualquier rol de la empresa puede cambiar `fecha_vencimiento`; el administrador puede editar `ncf_secuencias` (configuración, fuera de este alcance); cotizaciones, conduces y recurrentes conservan escritura directa (no son documentos fiscales emitidos).
## ADR-006 — Corrección urgente de B-049 (toma de cuentas por "Agregar miembro")

- **Fecha:** 2026-12-21 (Capa 2, durante los contratos P3).
- **Contexto:** `addMember` asignaba la contraseña elegida por cualquier administrador a una cuenta existente y la movía a su empresa conservando `super_admin`. Reproducido en local: toma de la cuenta del super administrador desde una empresa recién registrada (B-049, `15-security-review.md` §6).
- **Decisión:** usuario, mismo cauce que ADR-003 y ADR-005: rama `fix/b049-addmember-cuenta-existente`, PR y aprobación del usuario.
- **Alcance:** solo `src/lib/team.functions.ts` → `addMember`. Si el correo existe, el alta se rechaza sin tocar la cuenta. Se conserva el borrado de roles de otras empresas de la cuenta nueva: al quitarlo en la validación apareció una escalada (rol administrador de la empresa huérfana).
- **Verificación:** app local de la rama + Supabase local con fixtures: ataques rechazados con las contraseñas intactas; alta nueva correcta. Evidencia: `.corpus/pruebas/b049-despues.txt`.
- **Despliegue:** **es código del servidor:** hay que publicar la app (hoy desde Lovable). Es una excepción puntual a ADR-001.
- **Consecuencias:** ya no se puede incorporar una cuenta existente de otra empresa. Quedan en el backlog: aal2 en `is_super_admin`, empresas huérfanas (B-050) y la comprobación de administrador sin limitar a la empresa.

## ADR-005 — Corrección urgente de B-018 y B-019 (permisos de funciones y aislamiento de cobros y gastos)

- **Fecha:** 2026-12-21 (Capa 2).
- **Contexto:** la revisión de funciones SECURITY DEFINER (`15-security-review.md`) mostró que todas eran ejecutables sin cuenta (B-018) y que `editar_cobro`, `anular_cobro` y `registrar_gasto` no filtraban por empresa (B-019). Afecta a producción.
- **Decisión:** usuario, mismo cauce que ADR-003: rama `fix/b018-b019-permisos-rpc`, PR y aprobación del usuario.
- **Alcance:** migración `20261221130000_fix_permisos_rpc_y_cobros_tenant.sql`: revocar permisos y añadir chequeos de sesión y empresa (y de rol solo en `registrar_gasto`, donde coincide con la RLS). Sin cambios en la app ni en la lógica de negocio.
- **Verificación:** 0 de 23 ataques permitidos (antes 12); regresión de flujos legítimos OK; fixtures completos cargados con los permisos nuevos; alta de usuario OK como `supabase_auth_admin`; HTTP anon → 401; idempotente. Evidencia: `.corpus/pruebas/b018-b019-despues.txt`.
- **Consecuencias:**
  - El corpus describe el comportamiento anterior. La réplica parte de las funciones corregidas.
  - Se conserva a propósito B-021 (asiento de `editar_cobro`) y la falta de rol en cobros (B-014).
  - En el proyecto Supabase de destino hay que decidir los privilegios por defecto (Capa 3).

## ADR-004 — Facturación electrónica (e-CF) fuera de la réplica

- **Fecha:** 2026-12-21 (Capa 2).
- **Contexto:** el código de e-CF (F-010) existe, pero su migración (`20260925090000_infraestructura_ecf.sql`) no está aplicada en producción. La sección falla (404 en `ecf_secuencias`, B-007). Es una funcionalidad sin terminar (sin XML, firma ni cliente DGII).
- **Decisión:** usuario. F-010 **no entra en la réplica**. Su contrato describe el comportamiento actual, y terminarla será una funcionalidad nueva después de la migración.
- **Consecuencias:**
  - U-015 queda resuelta solo para e-CF. El rate limiting de la API (B-006) sigue pendiente de decidir.
  - La réplica conserva la sección tal como se comporta hoy, o la oculta si el usuario lo aprueba como mejora.

## ADR-003 — Corrección urgente de B-015 antes de cerrar la Capa 1

- **Fecha:** 2026-12-21.
- **Contexto:** durante la validación de los fixtures apareció B-015. `registrar_pago_gasto` (SECURITY DEFINER, con `GRANT` a `anon`) permitía registrar pagos sobre gastos de cualquier empresa, incluso sin cuenta. Es un fallo de seguridad entre empresas en producción.
- **Opciones:** (1) dejarlo en el backlog hasta su slice en la Capa 4; (2) corregirlo ya como excepción a "no modificar código hasta cerrar la Capa 1".
- **Decisión:** opción 2, por decisión del usuario, siguiendo el cauce de ADR-001: rama `fix/b015-registrar-pago-gasto`, PR y aprobación del usuario.
- **Alcance:** solo una migración nueva (`20261221120000_fix_registrar_pago_gasto_tenant.sql`) que reescribe la función con chequeos de sesión, empresa, rol y monto, y revoca `anon`. Sin cambios en la app ni en la lógica contable.
- **Verificación:** Supabase local con el esquema vivo y los fixtures sintéticos. 10/10 casos OK (antes fallaban 7). Los flujos legítimos dan el mismo resultado. Es idempotente. Evidencia: `.corpus/pruebas/b015-despues.txt` y `prueba-b015.sql`.
- **Despliegue:** lo hace el usuario en el SQL Editor de producción. Fusionar el PR no lo aplica. Comprobación posterior: ACL sin `anon` y uso de `current_tenant_id` en la función.
- **Consecuencias:**
  - El corpus de referencia (`9cfa3c4` + esquema del 2026-12-20) describe el comportamiento **anterior** al arreglo. Esta desviación es intencionada: la réplica de la Capa 4 debe partir de la función ya corregida.
  - B-014 y la revisión IDOR del resto de funciones siguen en el backlog.

## ADR-002 — `.corpus/` en un contenedor cifrado de VeraCrypt

- **Fecha:** 2026-12-20 (sesión 1, Capa 1).
- **Contexto:** la referencia PII exige que `.corpus/` esté en un volumen cifrado y fuera de git. El equipo tiene Windows 11 Home, sin BitLocker para crear volúmenes. VeraCrypt y 7-Zip no estaban instalados.
- **Opciones:**
  1. Contenedor VeraCrypt montado como unidad y enlazado al repo.
  2. Solo el cifrado de dispositivo de Windows (protege con el equipo apagado; no aísla el corpus).
  3. Archivo 7-Zip con AES (no es un volumen; las herramientas no pueden escribir en él directamente).
- **Decisión:** opción 1, tomada por el usuario.
  - Contenedor: `C:\Users\Ceapsi\Cifrado\ingresaas-corpus.hc`, 2 GB, AES, sistema de archivos NTFS.
  - Montaje: unidad `V:`. Carpeta `V:\ingresaas-corpus`.
  - Enlace: `docs/migration/.corpus` → `V:\ingresaas-corpus` (`mklink /J`).
  - El usuario crea el contenedor y la contraseña. Claude nunca ve la contraseña.
- **Salvaguarda git:** `.gitignore` contiene `docs/migration/.corpus`, sin `/` final para que también coincida con el enlace. Comprobado el 2026-12-20 con un enlace de prueba: git lo marca como ignorado.
- **Consecuencias:**
  - Con el contenedor desmontado, el enlace apunta a nada y el corpus no se puede leer. Hay que montarlo al empezar cada sesión de captura.
  - `schema.sql` y `auth-triggers.txt` se mueven al corpus en cuanto exista.
  - Respaldo del contenedor: a criterio del usuario. Es un archivo cifrado y se puede copiar como tal.
  - Purga: se destruye tras la Capa 6, salvo que el usuario decida conservarlo (regla 6 de PII).
- **Desviación (2026-12-21):** el contenedor se formateó en **FAT32**, no en NTFS. Funciona: el enlace, la escritura y la regla de git están verificados. Limitaciones: archivos de 4 GB como máximo (irrelevante aquí), sin permisos NTFS dentro del volumen y sin registro de transacciones, así que hay más riesgo de corrupción si se desmonta sin cerrar bien. Mitigación: desmontar siempre desde VeraCrypt ("Dismount") antes de apagar. El cifrado es el mismo. Reformatear en NTFS es opcional; el corpus es pequeño y se puede mover.
