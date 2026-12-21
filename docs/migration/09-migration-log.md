# 09 — Bitácora de migración

## 2026-12-20 — Sesión 1 — Capa 0 + inicio de Capa 1

### Hecho
- Skill 0.4.0 fijada (`SKILL_VERSION.md`).
- Sensibilidad clasificada como **SENSIBLE** (usuario). Se aplica la referencia de PII. Respaldo B0 fuera del repo, no consultado.
- Datos compartidos con Academia Ceapsi registrados como pendientes (`21-shared-data.md`, B-001).
- Sonda de capacidades ejecutada, matriz de capacidades, **camino A** propuesto y regla de arbitraje → `00-project-dossier.md`.
- `.env` del historial de git analizado sin mostrar valores: solo valores públicos (URL, anon key, project id).
- Inicio de la Capa 1: instantánea del repo, rutas, nombres de variables de entorno, integraciones e inventario de salida de Lovable (`01`, `07`, `20`).
- No se ha modificado ningún archivo de código, configuración ni base de datos. Solo se escribió en `docs/migration/` y `CLAUDE.md`.

### Incidencias
- Una búsqueda con grep de nombres de trabajos cron incluyó por error `supabase/manual/` (excluido por el usuario). Solo devolvió un nombre que ya estaba en las migraciones. No se mostró contenido del archivo. Corregido en las búsquedas siguientes.
- Al leer `vite.config.ts` se mostró en la sesión la anon key pública de Lovable Cloud escrita en el código. Es pública por diseño y no se ha copiado a ningún documento.

### Gate
- **Capa 0 aprobada (L3) por el usuario el 2026-12-20, con el camino A.** La migración está en la Capa 1 (Captura).

### Control de versiones
- Documentación en la rama `migracion/capa-0-1` (commit `0827700`), subida a GitHub. **PR #16** hacia `main`, abierto manualmente por el usuario y **fusionado con squash** como `39c2719` (2026-12-20). Solo cambia documentación; no hay cambios de código desde `9cfa3c4`, así que el corpus sigue siendo válido.
- La anotación del PR y el ADR-001 llegaron después de la fusión y fueron en la rama `migracion/adr-001` → **PR #17**, fusionado con squash como `b12c9d5`.
- Los hallazgos del esquema, el B0 y el ADR-002 van en la rama `migracion/capa1-esquema`. `main` no tiene cambios de código desde `9cfa3c4`.

### Decisiones
- **ADR-001:** edición en Lovable congelada durante la migración, por decisión del usuario. Resuelve U-009. El corpus sigue fijado en `9cfa3c4`.

### Entregas del usuario (2026-12-20, continuación)
- Esquema vivo sin filas (`schema.sql`) y disparadores de auth (`auth-triggers.txt`), verificados por Claude con conteos antes de leerlos. Resuelven BL-1.
- URL de producción `https://ingresaas.net` (U-003), roles y conteos de asignaciones (U-011), B0 con restauración probada (U-012).
- Hallazgos: 2 migraciones del repo no aplicadas en vivo (U-001, B-006, B-007). "Tabla sin RLS" = probablemente la vista `v_cuentas_por_cobrar` (U-013). El alta de usuarios crea empresa por autorregistro (B-008). Detalle en el informe al usuario.
- Consulta de **solo catálogo** propuesta al usuario para cerrar U-013 (no lee filas de negocio):
  `select n.nspname, c.relname, c.relkind, c.relrowsecurity from pg_class c join pg_namespace n on n.oid = c.relnamespace where n.nspname not in ('pg_catalog','information_schema','pg_toast') and n.nspname not like 'pg_temp%' and c.relkind in ('r','p','v','m','f') and not c.relrowsecurity order by 1,2;`

- **ADR-002:** `.corpus/` en un contenedor VeraCrypt (`V:`), enlazado con `mklink /J`. Entrada `docs/migration/.corpus` añadida a `.gitignore` y comprobada con un enlace de prueba (ya borrado).

### Pendiente
- ~~Contenedor VeraCrypt y traslado del esquema~~ (hecho el 2026-12-21).
- ~~BL-1 esquema vivo~~ (resuelto), BL-2 cuentas sintéticas (la URL ya está), BL-3 acceso a paneles.
- Capa 1: LOC, dependencias y CVE, guardas de rutas por rol, capturas, fixtures sintéticos.
- U-013: el usuario ejecuta la consulta de catálogo. U-016: probar la restauración de las 4 tablas excluidas.

### 2026-12-21 — continuación
- Comprobación de inicio: 0 commits del bot en `main` desde `9cfa3c4`; solo los PR #16 y #17 (documentación). El corpus sigue siendo válido.
- Contenedor VeraCrypt montado por el usuario en `V:` (2 GB, **FAT32**: desviación registrada en ADR-002).
- Enlace `docs/migration/.corpus` → `V:\ingresaas-corpus` creado. Escritura comprobada y git lo ignora.
- `schema.sql` y `auth-triggers.txt` movidos a `.corpus/schema/` (SHA-256 idéntico); originales borrados del repo.

### 2026-12-21 — Capa 1: LOC, dependencias y guardas
- Inicio: skill 0.4.0 = proyecto; 0 commits del bot en `main`; PR #18 fusionado (solo docs); corpus montado. Rama nueva `migracion/capa1-inventario` desde `main`, sin upstream hacia `main`.
- LOC por área → `01-reference-corpus.md`. En bruto: `.corpus/capa1/inventory.txt`.
- Dependencias: 62 + 20 directas; `bun audit` con 132 avisos (6 críticos), clasificados por exposición con `bun why`. Hallazgo principal: `seroval` 1.5.6 fijado por `overrides` y usado en producción (B-009). No se instaló nada: no hay `node_modules`.
- Guardas: el layout protege solo en el cliente; el menú solo oculta; 7 de 41 páginas comprueban el rol; server functions y APIs bien protegidas; RLS por rol en 41/45 tablas. B-011, U-017, U-019.
- Nuevas: B-009, B-010, B-011; U-017 … U-020.

### 2026-12-21 — Capa 1: fixtures sintéticos
- Escritos en `.corpus/fixtures/`: carga (`ingresaas-sintetico.sql`), verificación con solo conteos y RLS por rol, y README. Basados en el esquema vivo (enums, columnas, disparadores, firmas y validaciones de las RPC) y en los flujos de la UI.
- Salvaguarda: el script aborta si hay usuarios no sintéticos o empresas.
- **Sin validar**: Docker Desktop no está arrancado y no hay imágenes de Supabase descargadas. Supabase CLI 2.109.1 sí está instalado.
- Hallazgo para U-017: varias RPC de escritura no comprueban el rol.

### 2026-12-21 — Validación de fixtures
- Supabase local aislado (carpeta temporal fuera del repo, `project_id` propio, puertos 554xx, solo base y auth). Ya había otro stack local corriendo (`csjvljemnidlljcorlht`), que no se tocó. Esquema vivo cargado: 45 tablas, 131 políticas, igual que en la restauración del usuario.
- Fixtures cargados sin errores y verificados dos veces desde una base limpia. Salida en `.corpus/fixtures/verificacion-2026-12-21.txt`. Stack local detenido y borrado al terminar (datos solo sintéticos).
- Correcciones al fixture: total del gasto con retención; se quitó la terminación.
- **Hallazgos en la app:** B-012 (terminaciones fallan siempre), B-013 (asiento de nómina descuadrado con préstamos), B-014 (RPC sin chequeo de rol), **B-015 (crítico: `registrar_pago_gasto` sin chequeo de empresa)**, U-021 (super_admin lee datos de negocio de todas las empresas). Las pruebas de escritura se hicieron en transacciones deshechas.
- U-017: la matriz de lectura por rol está medida.

### 2026-12-21 — Corrección urgente de B-015 (ADR-003)
- El usuario elige corregirlo ya (rama + PR + su aprobación).
- Con la función de producción, en local, fallan 7 de 10 casos, incluido el **acceso anónimo** (la función tenía `GRANT` a `anon`) y los **montos negativos**.
- Migración `20261221120000_fix_registrar_pago_gasto_tenant.sql` en la rama `fix/b015-registrar-pago-gasto` (`39b7571`), creada en un worktree aparte desde `main`. Subida a GitHub. 10/10 casos OK; flujos legítimos sin cambios; idempotente.
- `gh` sin sesión: el usuario abre el PR con el texto preparado. Despliegue en producción a cargo del usuario (SQL Editor) más comprobación.
- PR #19 (`migracion/capa1-inventario`) ya estaba fusionado. Los cambios de documentación de esta sesión irán en una rama nueva.

### 2026-12-21 — Capturas por rol (Capa 1)
- App local (`bun install --frozen-lockfile`, lock sin cambios; `vite dev` solo en 127.0.0.1) contra Supabase local (auth, PostgREST, Kong y BD) con el esquema vivo y los fixtures. `.dev.vars` temporal con valores **locales**, borrado al terminar.
- Salvaguardas: se comprobó que el cliente apunta solo a `127.0.0.1:55421` (0 menciones de producción), y Playwright bloqueó todo host externo (0 intentos).
- 225 capturas; los 6 usuarios entraron. Índice en `.corpus/screenshots/2026-12-21/README.md`.
- Hallazgos: **B-016** (14 tablas sin FKs en vivo: 4 pantallas salen vacías por 400 `PGRST200`), B-017 (UX), B-007 confirmado (404 `ecf_secuencias` en Configuración), U-019 resuelto, U-021 confirmado visualmente; aislamiento entre empresas por URL correcto.
- Limpieza: servidor de desarrollo y stack local detenidos; `src/routeTree.gen.ts` regenerado por el servidor (solo fines de línea) y restaurado; repo limpio. `node_modules` se queda (ignorado).

### Gate
- **Capa 1 (Captura) CERRADA: aprobación L3 del usuario el 2026-12-21.** La migración pasa a la **Capa 2 (Entender)**. Pendientes en producción, sin bloquear: U-013, U-016, B-016.

### 2026-12-21 — Inicio de la Capa 2 (Entender)
- Inicio de sesión: skill 0.4.0 = proyecto; 0 commits del bot; PR #22 fusionado; corpus montado.
- Leídos `03-understand.md`, `audit-checklist`, `idor-checklist`, `security-checklist`, el patrón `confirm-resource-existence` y las plantillas.
- Mapa de operaciones por archivo (`.corpus/capa1/operaciones-por-archivo.txt`). Las RPC que la extracción no detectó (`anular_factura`, `editar_cobro`, …) se comprobaron a mano: se usan, con nombre dinámico.
- **Semilla del inventario funcional** `03-functional-inventory.md`: 54 funcionalidades en 10 módulos y las 67 rutas asignadas. **Pendiente: validar la taxonomía con el usuario antes de escribir contratos** (riesgo señalado por la guía).

### 2026-12-21 — Taxonomía validada y revisión de SECURITY DEFINER
- Usuario: 54 funcionalidades; e-CF fuera de la réplica (ADR-004); prioridad con la facturación primero; revisión de seguridad ya en la Capa 2.
- Análisis estático de las 59 funciones SECURITY DEFINER y pruebas en local (fixtures, ROLLBACK) más dos casos por HTTP real (PostgREST como `anon`).
- **Hallazgos críticos:** B-018 (todas ejecutables por `anon`: correo, facturas, cobros, webhooks y NCF de otras empresas sin cuenta) y B-019 (`editar_cobro` y `anular_cobro` entre empresas). B-020 (alcance de la facturación recurrente). Detalle en `15-security-review.md`.

### 2026-12-21 — Corrección urgente de B-018 y B-019 (ADR-005)
- Migración `20261221130000_fix_permisos_rpc_y_cobros_tenant.sql` en la rama `fix/b018-b019-permisos-rpc` (`adbeb72`), creada en un worktree desde `main`. **PR #23 fusionado.** Pendiente: que el usuario la aplique en producción.
- Durante la validación apareció que `registrar_gasto` también estaba abierto (anon y otra empresa): se incluyó. El alcance se amplió a revocar `anon` en todas las funciones SECURITY DEFINER salvo las 3 de RLS.
- Validación desde base limpia: 0 de 23 ataques; regresión OK; fixtures completos cargados después del arreglo; alta como `supabase_auth_admin` OK; HTTP anon → 401; idempotente.
- Nuevo: B-021 (`editar_cobro` no recrea el asiento).

### 2026-12-21 — Contratos P1 (Capa 2)
- PR #24 (documentación de la Capa 2) fusionado; worktree del arreglo eliminado. Rama nueva `migracion/capa2-contratos`.
- Usuario: el formato de los contratos es válido; verificar en lote al final de P1.
- **17 contratos P1** en `04-behavioral-contracts/` (F-011 a F-025, F-039, F-040), con marcas [V]/[C]/[U].
- **Verificación en lote** en local (esquema vivo + B-015 + B-018/B-019 + fixtures; 12 casos SQL y 1 por HTTP): todas las afirmaciones probadas se confirman. Hallazgos funcionales graves:
  - **F-014 editar factura falla siempre** (FK `facturas_asiento_id_fkey` y cuenta `4.1.01.01`);
  - **el pago inicial de F-013 falla siempre** (PGRST203 por las 3 versiones de `registrar_cobro`);
  - **F-020 no emite facturas** y avanza las plantillas de todas las empresas;
  - **la conversión de cotización no descuenta stock** y permite facturar dos veces;
  - **un cobro sobre una factura anulada la pasa a pagada**.
  - Seguridad: **B-025** (correo transaccional con contenido del cliente: phishing).
- Nuevos: B-022 a B-036; U-022 a U-027 (U-022, U-024 y U-026 resueltas). Evidencia: `.corpus/pruebas/verificacion-contratos-p1.txt`. Stack local detenido.

### 2026-12-21 — Contratos P2 (Capa 2)
- PR #25 (contratos P1) fusionado. Rama nueva `migracion/capa2-contratos-p2`.
- **14 contratos P2** (F-026 a F-038, F-041). Verificación en lote en local (8 casos, W01–W08): todo confirmado.
- **Sin regresión** de ADR-005 en gastos: editar sigue funcionando (W01).
- **B-041 (urgente, con fecha):** desde el **1-ene-2027** el ISR de la nómina será 0 (no hay escalas del año nuevo y la UI no permite cargarlas; verificado 16 809,94 → 0).
- Otros: B-048 (se paga al proveedor también la retención), ausencias sin efecto, regalía duplicable, terminaciones rotas (B-012), préstamos y ausencias con lista vacía (B-016).
- Nuevos: B-037 a B-048. Evidencia: `.corpus/pruebas/verificacion-contratos-p2.txt`. Stack local detenido.

### 2026-12-21 — Contratos P3: hallazgo crítico B-049
- PR #26 (contratos P2) fusionado. Rama nueva `migracion/capa2-contratos-p3`.
- Al revisar F-008 (equipo) apareció y se **reprodujo en local** la toma de cualquier cuenta vía "Agregar miembro", incluida la del super admin (B-049). Contratos P3 en pausa hasta la decisión del usuario.
- `profiles_update_self` parece impedir el cambio de `tenant_id` propio (lectura estática); queda por verificar en el lote P3.
- Entorno local (app + Supabase) limpiado: servidor detenido, `.dev.vars` borrado, stack detenido, `routeTree.gen.ts` restaurado.
- **Corrección urgente B-049 (ADR-006):** rama `fix/b049-addmember-cuenta-existente` (`e18b8de`), validada en local con la app de la rama (ataques rechazados, alta nueva correcta). En la validación apareció que el borrado de roles de otras empresas es necesario (empresa huérfana con rol administrador): se conservó. Nuevo: B-050.

### Siguiente
- **El usuario: abrir el PR de B-049 (`fix/b049-addmember-cuenta-existente`), fusionarlo y PUBLICAR la app** (código del servidor).
- **El usuario: aplicar en producción B-015 y B-018/B-019** (en ese orden) y enviar el resultado de las comprobaciones de los PR.
- **El usuario: decidir B-041 antes del 1-ene-2027** (cargar las escalas ISR 2027 oficiales o un arreglo de código).
- Contratos P3; después, el mapa de dependencias, `06-database.md` (db-analysis-checklist), `02-architecture.md` (as-is) y la checklist de auditoría.

### Incertidumbres abiertas tocadas
U-001 … U-012 (todas nuevas).

### Nuevos elementos en cuarentena
B-001 … B-005.
