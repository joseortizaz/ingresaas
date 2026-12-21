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
