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
