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

### 2026-12-21 — Contratos P3 (Capa 2)
- PR #27 (arreglo B-049) y #28 (documentación) fusionados; worktree eliminado. Rama nueva `migracion/capa2-contratos-p3b`.
- **23 contratos P3** (F-001 a F-010, F-042 a F-054): **los 54 contratos del inventario están escritos**.
- Verificación en lote (X01–X04):
  - **un usuario no puede cambiar su empresa** (la RLS de `profiles` lo impide, bien);
  - el indicador de cambio obligatorio de contraseña se puede quitar sin cambiarla (B-051);
  - **con 2FA y sesión aal1 se escribe por las RPC** (B-052) y el super admin lee todas las empresas;
  - el tope de NCF no se comprueba (B-054).
- Nuevos: B-051 a B-058; U-028 (políticas de storage). Evidencia: `.corpus/pruebas/verificacion-contratos-p3.txt`. Stack local detenido.

### 2026-12-21 — Información del usuario
- Las dos cuentas de super admin tienen 2FA activa. **Ojo:** la 2FA no protege la lectura de datos del super admin por la API con sesión aal1 (`is_super_admin` no mira aal; verificado X03), así que tras publicar B-049 conviene igualmente cambiar sus contraseñas.
- Pedido: cambio de contraseña en el panel del super admin (B-059).
- El proyecto aún no está en una cuenta Supabase propia: los arreglos SQL (B-015, B-018/B-019) se aplican en la base de producción gestionada por Lovable Cloud.

### 2026-12-21 — B-041: escala ISR 2027 (opción A)
- El usuario aportó la escala ISR 2027 de personas físicas extraída del portal de la DGII. Es suficiente para la opción A: 5 tramos con desde, hasta, tasa y cuota fija, aritméticamente coherentes (30 750 / 75 750 / 1 048 250). Contrastada con prensa (Ley 30-26, vigente desde el 1-ene-2027, sin retroactividad); no se encontró el texto oficial en dgii.gov.do. Las tasas de sociedades (27 % y 30 % transitoria) no afectan a la nómina.
- Migración `supabase/migrations/20261221140000_isr_escala_2027.sql` en la rama `fix/b041-escala-isr-2027` (worktree en el scratchpad): inserta la escala 2027 en todas las empresas (idempotente) y `seed_nomina_defaults` siembra 2026 y 2027 con año explícito; permisos de B-018 conservados.
- Validada en local con datos sintéticos tras B-015 y B-018/B-019: 5 tramos 2027 por empresa, cálculos 2027 correctos (112 908 → 15 581,17; 120 000 → 17 354,17), 2026 sin cambios (16 809,94), empresa nueva con 2026 y 2027, idempotente. Evidencia: `.corpus/pruebas/b041-resultado.txt`.
- Nuevo: B-060 (la escala de 2028 y la salvaguarda de la opción B).

### 2026-12-21 — Aplicación en producción: fallo de B-018 y corrección
- PR #29 (B-041) fusionado. Al aplicar B-018/B-019 en Lovable Cloud falló: `42883: function public.rls_auto_enable() does not exist` (está en el volcado del 20-dic, no en producción; probablemente de la plataforma). El editor ejecuta todo en una transacción: no se aplicó nada.
- Corrección: los bucles de permisos omiten con un aviso las funciones ausentes (`to_regprocedure`). Validada en local eliminando la función (3 funciones abiertas a anon, comprobación de empresa true, ISR 2027 true; `.corpus/pruebas/b018-sin-rls-auto-enable.txt`). Rama `fix/b018-funciones-ausentes` (`a5c39e8`), PR abierto por el usuario. SQL corregido entregado al usuario para aplicarlo.
- Lección: el volcado del esquema puede diferir de producción en objetos de la plataforma; los scripts para producción deben tolerar su ausencia (propuesta para la skill).

### 2026-12-21 — Mapa de dependencias (Capa 2)
- `05-dependency-map.md` (borrador): funcionalidad → funcionalidad (curado desde los contratos), → componentes, → base de datos (cliente, RPC y escrituras transitivas), → servicios externos; FK, disparadores, funciones SQL y trabajos programados. Extracción automática con un script local sobre el código de `main` y el esquema vivo.
- Observaciones: `facturas` toca 17 funcionalidades; 13 funciones SQL escriben asientos con lógicas de cuentas distintas; efectos ocultos por disparador (stock, webhooks, cuotas). Sal fija `balanceactivo-cert-passphrase` anotada en B-003 (no renombrar).

### 2026-12-21 — Base de datos (Capa 2)
- `06-database.md` (borrador) según la db-analysis-checklist: 45 tablas, 131 políticas explicadas en 24 patrones, índices, funciones, auth, storage (U-028 abierta), diferencias migraciones/vivo, columnas sensibles y plan de migración de datos (orden por FK; conteos agregados pendientes del usuario).
- **Hallazgo B-061 (alta, verificado en local):** las políticas permiten escribir directamente en facturas, cobros y asientos sin pasar por las RPC: el agente cambia total, estado y NCF de una factura emitida; el contador borra facturas y asientos. Evidencia: `.corpus/pruebas/escritura-directa-resultado.txt`. Stack local detenido.
- Nuevo: B-062 (índices). Las migraciones del repo no reconstruyen la base viva: el Supabase propio partirá del esquema vivo.

### 2026-12-21 — Corrección urgente de B-061 (ADR-007)
- PR #30 (B-018 tolerante a funciones ausentes) fusionado. El usuario pidió la corrección urgente de B-061.
- Búsqueda de escrituras directas en el código: la única en las tablas afectadas es `facturas.nueva.tsx:155` (`fecha_vencimiento`); las de `factura_cuotas` son del servidor con `service_role`.
- Migración `20261221150000_fix_escritura_directa_tablas_fiscales.sql` (rama `fix/b061-escritura-directa`): retira INSERT/UPDATE/DELETE/TRUNCATE a `anon` y `authenticated` en 7 tablas y conserva `UPDATE (fecha_vencimiento)` en `facturas`.
- Validada en local (SQL y HTTP): ataques → 403 `42501`; `fecha_vencimiento` y lectura funcionan; P1–P3 idénticos antes y después; idempotente. Evidencia: `.corpus/pruebas/b061-resultado.txt`. Stack local detenido.

### 2026-12-21 — Aplicado en producción (Lovable Cloud, informado por el usuario)
- PR #31 (B-061) fusionado.
- Comprobaciones del usuario: B-018 aplicada (3 funciones SECURITY DEFINER abiertas a anon), B-015/B-019 aplicadas (comprobación de empresa en las 4 funciones: true), **B-041 aplicada** (todas las empresas con la escala 2027 y 5 tramos: true / 0). Un primer intento falló por copiar texto explicativo junto al SQL; no se aplicó nada en ese intento.
- **B-061 aplicada**: comprobación de privilegios correcta (false/false/false/true). Pruebas del usuario en la app correctas: factura a crédito, cobro y su anulación, anulación de factura, gasto y su pago.

### 2026-12-21 — Arquitectura, auditoría y salida de Lovable por funcionalidad (Capa 2)
- PR #31 (B-061) fusionado; PR de documentación P3 (`migracion/capa2-contratos-p3b`) abierto por el usuario. B-061 aplicada y probada en producción.
- `02-architecture.md`: sección actual (as-is) y resultados de la audit-checklist. Tests: 3 archivos, 22 tests, todos pasan; `tsc` sin errores; `vite build` correcto en local; `eslint`: 24 303 problemas (23 964 de formato Prettier, 328 `no-explicit-any`). Código muerto: 28 componentes shadcn, 3 módulos e-CF, `drizzle/`, `/mfa-challenge`.
- `20-lovable-exit.md`: funcionalidades afectadas por cada dependencia de Lovable y orden sugerido.
- Incertidumbres resueltas: U-001, U-014, U-017. Propuestas para la skill: SP-004 a SP-006.
- **Todos los artefactos de la Capa 2 están escritos**: listos para la revisión y el cierre L2.

### 2026-12-21 — **Capa 2 CERRADA (L2 aprobada por el usuario)**
- PR #32 (contratos P3, mapa de dependencias, base de datos) fusionado. El usuario aprueba el cierre de la Capa 2.
- Siguiente capa: 3 (diseño). Gate L3 al entrar en la Capa 4.

### 2026-12-21 — Capa 3 (diseño): decisiones y plan
- PR de cierre de la Capa 2 (`migracion/capa2-cierre`) abierto por el usuario.
- Decisiones del usuario: base desde el esquema vivo (ADR-008, resuelve U-015), Cloudflare Workers propio (ADR-009), Resend (ADR-010), **salir de Lovable primero y corregir después** (ADR-011). Propuestas de diseño: migración ejecutada por el usuario (ADR-012) y entornos local/pruebas/producción (ADR-013).
- Escritos: `02-architecture.md` (objetivo), `08-migration-plan.md` (fase A: S1–S7 y R1–R4; fase B: C1–C5 y A1), `13-not-migrated.md` (F-010 y retiradas), `14-test-plan.md`, plan de seguridad (`15-security-review.md` §8), plan de salida por dependencia (`20-lovable-exit.md`), A1 en `21-shared-data.md`.
- Cobertura: las 53 funcionalidades replicadas tienen exactamente un slice; F-010 en `13-not-migrated.md`.

### 2026-12-21 — **Capa 3 CERRADA (L3 aprobada por el usuario)**
- El usuario aprueba el diseño (ADR-008 a ADR-013, plan de slices, plan de pruebas, seguridad y salida de Lovable). Entrada en la Capa 4 con el slice S1.

### 2026-12-21 — Capa 4 · S1 Fundaciones del repo (en verificación)
- Hallazgo: ya existía un CI (`ea8ea46`, de "Balance Activo Assistant") que ejecutaba `bun install`, lint, pruebas y build; **fallaba siempre en lint** (6 302 problemas con finales LF: 5 963 de formato Prettier, 328 `no-explicit-any`), así que pruebas y build nunca corrían en CI. Corregida la auditoría de `02-architecture.md`.
- Cambios (rama `migracion/s1-fundaciones`, worktree con LF): CI con bun 1.4.5 fijo, `bun install --frozen-lockfile`, `tsc --noEmit`, `vitest`, `vite build` bloqueantes y lint informativo hasta C5; permisos de solo lectura, concurrencia y tiempo máximo; `.gitattributes` (`* text=auto eol=lf`, binarios). Ningún archivo cambia de contenido al renormalizar (todo estaba ya en LF en git).
- Verificación local en copia limpia con LF: YAML válido; instalación estricta, tipos (0 errores), 22 pruebas y build correctos.
- Ajustes del plan (ADR-014): `main` debe seguir publicable desde Lovable hasta el corte, así que las claves de respaldo y `.env` pasan a S6; los fixtures y las pruebas SQL pasan a S2 (necesitan la base en el repo); el formateo de Prettier pasa a C5 (cambiaría los números de línea citados en los contratos). Aceptación razonada de avisos de dependencias en `15-security-review.md` §8.1.
- Incidencia: un `git config core.autocrlf false` dentro del worktree cambió la configuración compartida; se restauró a `true` en el acto.

### 2026-12-21 — **S1 CERRADO (L3 aprobada por el usuario)**
- PR #34 fusionado; CI verde en GitHub.

### 2026-12-22 — Capa 4 · S2 Base de datos propia (en verificación)
- Rama `migracion/s2-base-datos`. Proyecto de Supabase CLI aparte en `infra/` (ADR-015) para no tocar `supabase/` mientras Lovable publique `main` (ADR-014).
- **Migración base** `20261220000000_esquema_base.sql` generada desde el volcado del esquema vivo (script local reproducible): sin metacomandos `\restrict`, sin objetos de plataforma, sin `rls_auto_enable`; **la cola de correo ya no llama a la URL fija del proyecto de Lovable** (secreto `email_queue_process_url`); añadidos extensiones, colas `pgmq`, disparador de alta, buckets y políticas de storage (de las migraciones, pendiente U-028) y `marcar-cuotas-vencidas` (pendiente U-005). Siguen las 4 correcciones ya aplicadas en producción.
- **Verificación:** `supabase db reset` aplica todo sin errores; el diff de esquema con el volcado de producción solo muestra lo esperado (las 4 correcciones, la URL del vault, `rls_auto_enable`).
- **Pruebas en el repo:** fixtures sintéticos (la contraseña llega por `psql -v pw`, ya no está en el archivo), 8 scripts SQL (P1–P3, B-015, B-018, B-041, B-061, IDOR) y salidas esperadas; `infra/supabase/tests/run.sh` compara y falla si algo cambia. Deterministas (dos pasadas iguales, avisos de `pgmq` silenciados). Nuevo trabajo `db-tests` en el CI con Supabase CLI 2.111.0.
- Incidencia evitada: `git add` recogió `infra/supabase/.temp/` (secretos del stack local); se sacó antes de confirmar y se añadió `infra/supabase/.gitignore`.
- Nueva dependencia de Lovable registrada en `20-lovable-exit.md` (URL en funciones SQL).

### 2026-12-22 — S2: datos estructurales del usuario y complemento `despachar-webhooks`
- PR #35 (S2) fusionado con CI verde (`build-and-test` y `db-tests`). El usuario creó el proyecto Supabase `ingresaas-pruebas`.
- Consultas de estructura en Lovable Cloud (sin datos): pg_cron vivo = `marcar-cuotas-vencidas` (5 4 * * *) y **`despachar-webhooks` (* * * * *)**, que no estaba en el volcado ni en las migraciones: llama a `https://ingresaas.net/api/public/v1/deliver` con credencial del vault (resuelve U-005). Storage: buckets `tenant-assets` y `certificados-digitales` (privados) y sus 4 políticas coinciden con `infra/` (resuelve U-028). Un tercer bucket privado, `database_export_20_12_26`, es una exportación de la base del usuario: fuera de la app, no se migra ni se abre; se recomienda al usuario retirarlo de Lovable Cloud cuando tenga su copia verificada.
- Como #35 ya estaba fusionado (y podía estar aplicado en pruebas), `despachar-webhooks` va en una **migración nueva** `20261222120000_cron_despachar_webhooks.sql` (rama `migracion/s2b-cron-webhooks`) en vez de modificar la base. Secretos por entorno `webhook_dispatch_url` y `webhook_dispatch_secret`; sin URL no envía nada.
- Verificación local: migraciones aplicadas; pruebas de base de datos iguales; el trabajo corre cada minuto sin enviar nada sin secreto y encola la llamada con él. Nueva prueba `cron-trabajos` que fija la lista de trabajos.
- El generador de la base vuelve a reproducir byte a byte la base fusionada.

### 2026-12-22 — **S2 CERRADO (L3 aprobada por el usuario)**
- PR #36 fusionado. Las 6 migraciones de `infra/` aplicadas en `ingresaas-pruebas` y sincronizadas (`migration list`). Esquema remoto = local (45 tablas, 131 políticas, 23 índices, 11 disparadores, 1 vista); única diferencia, `rls_auto_enable`, que crea la plataforma de Supabase en proyectos nuevos (explica por qué estaba en el volcado).

### 2026-12-22 — Capa 4 · S3 Construcción y despliegue propios (en verificación)
- Rama `migracion/s3-despliegue-propio`. Sin tocar `vite.config.ts` ni `package.json`/`bun.lock` (ADR-014): todos los plugins necesarios ya eran dependencias directas.
- `vite.config.propio.ts`: reproduce lo que hace `@lovable.dev/vite-tanstack-config` fuera de su entorno (Tailwind, alias, TanStack Start con protección de importaciones, Nitro `cloudflare-module`, React, VITE_*, lightningcss, deduplicación) sin `componentTagger` ni diagnósticos del editor; **sin claves de respaldo** (las VITE_SUPABASE_* son obligatorias; sin ellas el build falla); nombre del Worker por entorno (`CF_WORKER_NAME`, por defecto `ingresaas-pruebas`). `previewAuthStorage.ts` sustituido por alias por `src/lib/almacenamiento-sesion.ts` (localStorage, como el original fuera de la vista previa de Lovable), con prueba unitaria.
- CI: paso nuevo «Build (configuración propia)». Despliegue: `.github/workflows/desplegar.yml` (manual, solo desde `main`, entorno de GitHub `pruebas`).
- **Verificación local** (Worker construido + `wrangler dev` + Supabase local de `infra/` + fixtures): capturas por rol (225 páginas, 6 usuarios + anónimo) contra la **misma construcción con la configuración de Lovable** en idénticas condiciones: 219 de 225 páginas idénticas; las 6 diferencias son la recarga cancelada del icono `/icon-512.png` en `/dashboard` tras iniciar sesión (sin impacto funcional; una sonda dedicada no la reproduce en ninguna de las dos construcciones). Evidencia: `.corpus/pruebas/s3-resultado.txt`. Ningún host externo contactado. API pública sin clave → 401. El broker de sesión de Lovable ya no está en el bundle.
- **Hallazgo B-063:** el cron diario del Worker no ejecuta los recordatorios (Nitro solo dispara un hook que nadie registra); igual en la construcción de Lovable. Contrato F-025 actualizado. Se conserva en la réplica (ADR-011).
- Nota: `.env` ya no está versionado (solo `.env.example`; sigue en el historial, `07-integrations.md`).

### 2026-12-22 — S3: despliegue en pruebas verificado · **S3 CERRADO (L3)**
- PR #37 fusionado; el usuario creó la cuenta y el entorno `pruebas` y desplegó `ingresaas-pruebas` en Cloudflare.
- El Worker desplegado solo contacta consigo mismo y con `ingresaas-pruebas` (ningún host de Lovable). Fixtures sintéticos cargados en `ingresaas-pruebas` con `supabase db query --linked` (conversión a SQL plano validada en local). Capturas por rol contra el despliegue: 219/225 idénticas a la construcción de Lovable; las 6 diferencias son peticiones canceladas por la redirección tras iniciar sesión. Evidencia: `.corpus/pruebas/s3-resultado.txt`.
- Nota operativa: `supabase link` en la copia principal guarda versiones remotas en `infra/supabase/.temp` que rompen `supabase start` local; los arranques locales se hacen desde una copia sin enlazar.

### 2026-12-22 — Capa 4 · S4 Correo con Resend (en curso)
- Rama `migracion/s4-correo-resend` (ADR-016). Proveedor por entorno (`RESEND_API_KEY` → Resend; si no, Lovable como hoy), hook nativo "Send Email" de Supabase (`/api/auth/email-hook`) con las mismas plantillas y cola, webhooks de Resend para supresiones (`/api/email/resend-webhook`); verificación Standard Webhooks propia. Cambio mínimo en el procesador (solo la llamada de envío y la comprobación de `LOVABLE_API_KEY`). 13 pruebas unitarias nuevas (37 en total).
- **Prueba de extremo a extremo local** (hook activado temporalmente, Resend simulado): recuperación de contraseña y factura llegan a Resend con remitente IngreSaaS, enlace de verificación, baja en un clic y etiqueta; `email_send_log` en `sent`; webhook de queja → supresión; firmas falsas → 401. Evidencia: `.corpus/pruebas/s4-correo-e2e.txt`.
- **Hallazgos:** (1) faltaban en la base los disparadores que llaman a `email_queue_wake()` en las tablas de `pgmq` (los crea la plataforma): sin ellos la cola no se procesa. El usuario aportó su definición; migración `20261222130000_disparadores_cola_correo.sql` idéntica a producción y prueba nueva (U-030 resuelta). (2) `wrangler dev` local da 503 intermitentes a la petición que sigue a una llamada de `pg_net`; también con la construcción de Lovable: no lo introduce S4; se comprueba en Cloudflare real. (3) U-029: ¿pie de baja visible en los correos de Lovable?

### 2026-12-23 — S4 verificado en pruebas · **S4 CERRADO (L3)**
- PR #38 fusionado; migración de los disparadores aplicada en `ingresaas-pruebas`; el usuario configuró Resend (modo de prueba, remitente `onboarding@resend.dev`), el hook "Send Email" y los secretos.
- Incidencias resueltas con diagnóstico de solo lectura: (1) 403 en el procesador por clave distinta en el vault (primero se guardó el texto de ejemplo de la instrucción); (2) Resend 403 por remitente `ingresaas.net` sin verificar → `EMAIL_FROM`; (3) enlace de recuperación a `localhost:3000` → Site URL y URL permitidas de Auth; (4) límite de correos de Auth de Supabase; (5) la baja en un clic apuntaba al dominio de producción (`EMAIL_UNSUBSCRIBE_BASE_URL`; la petición llegó a producción con un token inexistente allí, sin efecto).
- Verificado con correo real: recuperación (F-003), alta y confirmación (F-001), factura por correo (F-015) y baja (F-051, comprobada contra pruebas). En Cloudflare real **no hubo 503** (el problema era solo de `wrangler dev`).
- Nuevo B-064 (no se pueden borrar cuentas con auditoría). Los pendientes de correo de producción pasan a la preparación de S6 (`08-migration-plan.md`).

### 2026-12-23 — Capa 4 · R1 Réplica verificada: acceso y empresa (en verificación)
- Rama `migracion/r1-acceso-empresa`. Suite `e2e/r1-acceso-empresa.mjs` (paquete aparte, ADR-014): 23 casos contra F-001…F-009 (interfaz, respuestas reales del servidor y efectos en la base), con los fallos conocidos marcados (B-050, B-054, B-064).
- Resultados: **23/23 con la construcción propia y 23/23 con la de Lovable** en local (entorno reiniciado en cada ronda) y **15/15 en modo humo contra pruebas**. Evidencia: `.corpus/pruebas/r1-resultado.txt`.
- Ajustes en `infra/supabase/config.toml` (solo local): TOTP activado (como en producción) y el Worker local en las URL permitidas de Auth.
- Aclaraciones en los contratos: razón social obligatoria en la UI (F-001), rol por defecto "Agente de Facturación" (F-008), quitar acceso no borra la cuenta (F-008, B-064), aviso del cambio obligatorio oculto por la recarga (F-004, B-065).

### 2026-12-23 — **R1 CERRADO (L3 aprobada por el usuario)**

### 2026-12-23 — Capa 4 · R2 Réplica verificada: ventas, cobros y DGII (en verificación)
- Rama `migracion/r2-ventas-cobros` (sobre R1, pendiente de fusionar). Suite `e2e/r2-ventas-cobros.mjs`: 19 casos contra F-011…F-024, F-039 y F-040 (interfaz, respuestas reales y efectos en la base), con los fallos conocidos marcados (B-014, B-016, B-020, B-021, B-022, B-023, B-024, B-029, B-031, B-032, B-066). Mejoras en `e2e/lib.mjs`: línea del fallo, captura de la página (`DIR_FALLOS`), `SOLO`.
- Resultados: **19/19 con la construcción propia y con la de Lovable** (local, entorno reiniciado) y **6/6 en modo humo contra pruebas**. Evidencia: `.corpus/pruebas/r2-resultado.txt`.
- **Hallazgos:** B-066 (la página del recibo `/cobros/$id` nunca se ve: ruta hija sin `<Outlet />`; igual en el original, y el contrato F-023 decía lo contrario: corregido); causa de B-029 confirmada (`crear_cotizacion` no guarda `producto_id`). F-025 sin prueba de extremo a extremo (procesos programados): cubierto por la base y por S3 (B-063).

### 2026-12-23 — **R2 CERRADO (L3 aprobada por el usuario)**

### 2026-12-23 — Capa 4 · R3 Réplica verificada: gastos, contabilidad y nómina (en verificación)
- Rama `migracion/r3-gastos-nomina` (desde `main`, tras fusionar R2). Suite `e2e/r3-gastos-nomina.mjs`: 18 casos contra F-026…F-038 y F-041, incluido el ciclo completo de una nómina por la UI, con los fallos conocidos marcados (B-012, B-013, B-016, B-048) y las correcciones ya aplicadas comprobadas (B-015: el agente no paga gastos; B-041: escalas 2027).
- Resultados: **18/18 con la construcción propia y con la de Lovable** (local, entorno reiniciado) y **6/6 en modo humo contra pruebas**. Evidencia: `.corpus/pruebas/r3-resultado.txt`.
- Sin hallazgos nuevos. Detalles añadidos a los contratos: la regalía abre la nómina nueva al generarse (F-036); `calcular_prestaciones` responde 404 (F-037).

### 2026-12-23 — **R3 CERRADO (L3 aprobada por el usuario)**

### 2026-12-23 — Capa 4 · R4 Réplica verificada: planes, super admin, auditoría y API (en verificación)
- Rama `migracion/r4-planes-api` (desde `main`, tras fusionar R3). Suite `e2e/r4-planes-api.mjs`: 11 casos contra F-042…F-049: planes y suscripción, panel y gestión del super admin (activar, eliminar empresa), auditoría, claves de API y webhooks, la API pública v1 con una clave real y el despacho de webhooks contra un receptor local con firma HMAC comprobada.
- Resultados: **11/11 con la construcción propia y con la de Lovable** (local, entorno reiniciado) y **5/5 en modo humo contra pruebas**. Evidencia: `.corpus/pruebas/r4-resultado.txt` (tokens y prefijos enmascarados).
- **Hallazgo nuevo: B-067** — `POST /api/public/v1/facturas` falla siempre (tipo de NCF en minúsculas frente al enum en mayúsculas). Fijado como comportamiento actual; bloquea la integración con Academia Ceapsi.
- Correcciones a la documentación: la ruta de despacho es `/api/public/v1/deliver`; la revocación de claves usa `revoked_at`; un no administrador ve los botones de planes deshabilitados.
- **Con R4 termina la réplica verificada (R1–R4).**

### 2026-12-23 — **R4 CERRADO (L3 aprobada por el usuario). Réplica verificada R1–R4 completa.**

### 2026-12-23 — Capa 4 · S5 Ensayo de migración de datos (en verificación)
- Rama `migracion/s5-ensayo-datos` (desde `main`, tras fusionar R4).
- Acceso disponible (usuario): el B0 se hizo con la **exportación de Lovable**; **sin `service_role` ni conexión directa**. Documentación oficial de Lovable: la exportación es un `.backup` de PostgreSQL con las cuentas y sus hashes; los archivos se descargan aparte desde *More → Storage*.
- `infra/migracion/`: `inspeccionar.mjs`, `cargar.mjs`, `subir-archivos.mjs`, `contar.mjs` + `conteos.sql`, `probar-acceso.mjs` y `README.md` con los pasos para el usuario. Ninguno imprime filas ni valores: solo nombres, números y códigos SQLSTATE/HTTP. Herramientas de PostgreSQL en Docker; la cadena de conexión viaja en una variable de entorno.
- **Ensayo sintético completo** (`infra/migracion/ensayo/ensayo.sh`, también en el CI): exportación con el formato de Lovable (`pg_dump -Fc -Z zstd`) → base recién migrada → carga de 44 tablas en una transacción → 48 conteos iguales + 2 excluidas a propósito → las 5 cuentas sintéticas entran con su contraseña, la cuenta con 2FA conserva el factor y su código da aal2, el archivo llega idéntico y un registro nuevo sigue creando su empresa. Fallo provocado a mitad de carga: se revierte todo, la salida solo da la tabla y el código 23514. Repetición: se niega sin `--vaciar`; con `--vaciar --incluir` carga también las tablas excluidas.
- En `ingresaas-pruebas` (alojado): `postgres` puede escribir en `auth.users`, `identities` y `mfa_factors`, tiene BYPASSRLS y puede fijar `session_replication_role = replica` (supautils).
- U-004 y U-007 en curso: se cierran con la salida de `inspeccionar.mjs` y de `subir-archivos.mjs` sobre los datos reales.

### 2026-12-24 — Capa 4 · S5 Ejecución real del usuario (en verificación)
- El usuario hizo una exportación nueva de Lovable Cloud, la guardó en el contenedor VeraCrypt fuera del corpus (`V:\migracion\`) y ejecutó `infra/migracion/` hacia el proyecto Supabase **propio de producción** (sin tráfico). Claude Code solo vio recuentos y códigos.
- Resultados: esquema aplicado (`supabase db push`); carga de **9 184 filas en 44 tablas** en una transacción; recarga con `--vaciar --incluir=api_keys,webhook_endpoints` (decisión del usuario, ADR-012); **2 de 2 archivos** de `tenant-assets`; **`contar --comparar`: 49 iguales, 3 excluidas o no migrables a propósito, 0 distintas**; la **cuenta real del usuario entra con su contraseña y su 2FA (aal2)**. Evidencia: `.corpus/pruebas/s5-resultado.txt`.
- U-004 y U-007 resueltos (plan A: nadie tiene que restablecer contraseña ni 2FA).
- Ajustes de los scripts durante la ejecución: `contar.mjs` acepta el JSON y el markdown que descarga Lovable, ignora los buckets `database_export_*` de Lovable y avisa si el archivo no existe; `probar-acceso.mjs` reintenta si la conexión se cierra mientras se escribe el código 2FA.
- Tareas programadas del proyecto propio: `despachar-webhooks` y la cola de correo no actúan sin los secretos del vault (no creados en producción hasta S6); `marcar-cuotas-vencidas` solo cambia estados en la base propia. **Hasta S6: no crear los secretos del vault ni configurar el correo en el proyecto propio de producción.**

### 2026-12-24 — **S5 CERRADO (L3 aprobada por el usuario).**

### 2026-12-24 — Capa 4 · S6 Corte: preparación (S6a)
- Rama `migracion/s6-corte` (desde `main`, tras fusionar S5). Datos del usuario: DNS de `ingresaas.net` en **Cloudflare**; Resend con el dominio raíz y registros en subdominios nuevos; **solo el usuario usa la app** (la pausa de escrituras es no usarla durante la ventana).
- `docs/migration/22-guia-corte.md`: preparación (Resend, Auth del proyecto propio, entorno `produccion`, secretos del Worker, ensayo general en `workers.dev` con los datos de S5), ventana (~1 h: exportación final, carga con `--vaciar --incluir`, vault, dominio personalizado del Worker, webhook de Resend, pruebas de humo), **vuelta atrás** (quitar el dominio del Worker y restaurar los registros anotados) y después del corte.
- `desplegar.yml`: entorno `produccion` y comprobación de las variables (presentes, URL coherente con el proyecto, Worker `ingresaas-produccion`).
- `infra/migracion/humo-corte.mjs`: distingue desde fuera si el dominio lo sirve el sistema propio o Lovable, y comprueba rutas y el proyecto Supabase incrustado. Probado contra `ingresaas.net` (→ LOVABLE) y `ingresaas-pruebas` (→ propio; detectó que a pruebas le falta `RESEND_WEBHOOK_SECRET`, el webhook de Resend no se configuró allí en S4).
- U-008 resuelta.

### 2026-12-25 — Capa 4 · S6 Ventana de corte · **corte dado por bueno (B9)**
- Fase A hecha por el usuario: Resend verificado; Auth del proyecto propio (Site URL, TOTP, hook Send Email, sin captcha); entorno `produccion` y Worker `ingresaas-produccion` con sus secretos; ensayo general con los datos reales en `workers.dev`: todo igual que Lovable. Token de Cloudflare corregido (faltaban permisos de la plantilla).
- **B2 sin exportación nueva** (nadie usó la app): consulta de cambios desde la exportación del 24-12 → solo un inicio de sesión del usuario, 0 factores nuevos, ningún dato; confirmado por el usuario.
- **B3** recarga con `--vaciar --incluir=api_keys,webhook_endpoints`: 9 186 filas en 46 tablas, 0 diferencias; cuenta real con 2FA (aal2). **B4** vault. **B5** `ingresaas.net` como dominio personalizado del Worker y `www` → AAAA `100::` proxied + Redirect Rule. **B6** webhook de Resend. **B7** `humo-corte.mjs`: sistema propio, sin avisos.
- **B8** humo del usuario correcto. Incidencia corregida en la ventana: 403/401 de la base al Worker por secretos del vault distintos de los del Worker → mismo valor en ambos → 200; correos entregados (último estado: sent 2, dlq 1 por caducidad, pending 0).
- Observaciones del usuario que son comportamiento original → backlog **B-068** (firma en el PDF), **B-069** (QR), **B-070** (correos de Auth en inglés con «balanceactivo»), **B-071** (factura por correo sin PDF adjunto).
- Incidencias operativas: tras un reinicio, `V:` desmontado y Docker sin verlo (`wsl --shutdown`); el usuario pegó en el chat la contraseña de la BD y la clave secreta del proyecto propio → **rotadas** antes de continuar.
- B-049 queda resuelto en producción: el código propio ya incluía la corrección (#27). Evidencia: `.corpus/pruebas/s6-resultado.txt`.

### 2026-12-25 — **S6 CERRADO (L3 aprobada por el usuario)**
- Fase C: S6b fusionado (#45) y desplegado en `produccion` y `pruebas` desde `main` (el Worker declara `ingresaas.net` en su configuración; `humo-corte.mjs` correcto); URL de ensayo retirada de Auth; super admin con contraseña nueva y 2FA (B-049 cerrado en producción). C4 (vigilancia 48 h) en curso.

### 2026-12-25 — Capa 4 · S7a Cierre de la salida de Lovable en el código (en verificación)
- Rama `migracion/s7-cierre-lovable`. Correo: el procesador de la cola pasa a `src/lib/email/procesar-cola.server.ts` con ruta nueva `/api/email/queue/process`; `/lovable/email/queue/process` queda como **alias temporal** mientras el vault apunte a ella (se retira en S7b). `/lovable/email/transactional/send` → `/api/email/transactional/send` (cliente y e2e R2). Retiradas las rutas que solo usaba Lovable (webhook de Auth, supresiones, vistas previas). Resend es el único proveedor (sin `RESEND_API_KEY` no se envía); fuera `@lovable.dev/email-js` y `@lovable.dev/webhooks-js`.
- Retirado el intermediario de sesión de la vista previa de Lovable (`previewAuthStorage.ts` y su alias): el cliente usa `almacenamiento-sesion.ts`. Mensajes "Connect Supabase in Lovable Cloud" sustituidos. `.lovable/` archivado en `archivo/lovable/`. `/seguridad` ya no dice que la app se publica en Lovable. `API.md`: URL de producción `ingresaas.net` (quitadas las de Lovable y el identificador del proyecto). `.env.example`, `wrangler.jsonc` (`ingresaas`), README, `infra/README.md` y `CLAUDE.md` al día.
- Checklist de salida de la skill en `20-lovable-exit.md`.

### 2026-12-25 — **S7a aprobado por el usuario (L3)**; S7b pendiente del periodo estable.

### 2026-12-25 — Fase B · M1 Correos de autenticación en español (B-070, en verificación)
- Rama `mejora/b070-correos-espanol`. Las 6 plantillas de Auth (`src/lib/email-templates/`) y sus asuntos, en español (registro de tú, como la app) y con `lang="es"`; `SITE_NAME` = **IngreSaaS** en Auth y en los correos transaccionales. `renderizarCorreoAuth` separada de `encolarCorreoAuth` para poder probarla.
- Prueba nueva: renderiza los 6 correos y exige español, el nombre IngreSaaS y ninguna frase del original en inglés (43 pruebas en total). Construcción y tipos correctos.
- Inventario de «balanceactivo»: la **sal criptográfica** de `ecf/crypto.server.ts` se conserva a propósito (cambiarla impediría descifrar certificados guardados). Las direcciones de contacto `info@` / `pagos@balanceactivo.net` de la web pasan a **B-072**, pendiente de confirmar con el usuario.
- Contratos F-001, F-003 y F-008 con la sección del cambio aprobado.

### 2026-12-25 — **M1 aprobado por el usuario (L3)**; comprobación final: correo de recuperación real en español tras desplegar.

### 2026-12-25 — **M1 CERRADO**: el usuario recibió en producción el correo de recuperación en español.

### 2026-12-25 — Fase B · M2 PDF de la factura adjunto (B-071) y direcciones de contacto (B-072) (en verificación)
- Rama `mejora/b071-pdf-adjunto`. **B-072:** `info@` y `pagos@balanceactivo.net` → `info@ingresaas.net` (portada, Seguridad, Términos, Planes); el usuario no tiene acceso a `balanceactivo.net`. `ingresaas.net` recibe correo por la recepción de Resend (MX `receive.forge.rmta.net`): los mensajes se ven en el panel de Resend, no en un buzón.
- **B-071:** `factura-pdf-datos.ts` (datos compartidos por "Descargar PDF" y el adjunto), `imagen-bytes.ts` (logo PNG/JPEG sin APIs del navegador), `adjunto-factura.server.ts` (PDF con la sesión del usuario: RLS). La ruta `/api/email/transactional/send` acepta `adjuntarFacturaId` solo con la plantilla `factura`; el adjunto viaja en la cola y el procesador lo pasa a Resend. Plantilla con "Adjuntamos la factura en PDF.".
- Verificación: 48 pruebas unitarias (dimensiones de imagen, PDF válido con logo, factura sin acceso → sin adjunto, nombre seguro, adjunto en la petición a Resend). **E2E local con el Worker real** y Resend simulado: factura propia 200, ajena 404, otra plantilla 400; a Resend llega `B0100000001.pdf` válido. La E2E detectó que el procesador descartaba el adjunto (corregido).

### 2026-12-25 — **M2 aprobado por el usuario (L3)**; comprobación final: factura real por correo con el PDF adjunto tras desplegar.

### 2026-12-25 — Correo entrante de `info@ingresaas.net`
- Resend no reenvía los correos recibidos sin programar un servicio; se configuró **Cloudflare Email Routing** (sin código): MX de Cloudflare en la raíz, regla `info@ingresaas.net` → buzón del usuario. Probado por el usuario. Comprobado desde fuera: MX y SPF de Cloudflare en la raíz; MX/SPF de `send` y DKIM de Resend intactos; DMARC `p=none`.

### 2026-12-26 — Fase B · M3 Crear facturas por la API pública (B-067, en verificación)
- Rama `mejora/b067-api-facturas`. `/api/public/v1/facturas`: `tipo_ncf` se normaliza a mayúsculas y se valida contra `B01`, `B02`, `B15` (los de la pantalla). Se retira `b14`, que no existía en la base y fallaba siempre. `API.md` al día.
- R4 actualizado (deja de fijar el fallo): **11/11**; factura por la API con `b02` y `B02` → 201, `b14` → 400; la factura creada se lee y se cobra por la API. 48 pruebas unitarias y tipos correctos.
- Nuevo **B-073** (pedido por el usuario): cambio de contraseña para todos los roles en la sección Seguridad; se hará tras C1.

### 2026-12-26 — **M2 CERRADO** (el usuario recibió en producción una factura con el PDF adjunto) · **M3 aprobado (L3)**.

### 2026-12-26 — Fase B · C1a Correo de facturas y recibos seguro (B-025) y límites de frecuencia (B-074) (en verificación)
- Rama `seguridad/c1a-correo-facturas`. `/api/email/transactional/send` solo acepta `factura` y `recibo-cobro` con `documentoId` y un destinatario válido; el contenido lo monta el servidor (`datos-correo.server.ts`, sesión del usuario y RLS) y se ignora el `templateData` del navegador; la clave de idempotencia la calcula el servidor; la factura lleva siempre su PDF. Pantallas de facturas y cobros simplificadas (solo envían plantilla, documento y destinatario).
- Migración `20261226120000_limites_frecuencia.sql`: tabla `limites_frecuencia` y `consumir_limite` (solo `service_role`); `check_api_rate_limit` sobre ella. Límites de correo por usuario/hora y empresa/día (falla cerrado). **Hallazgo B-074:** la función de límite de la API nunca existió en producción (su migración de Lovable no se aplicó) → la API no tenía límite; queda activo (120/min).
- Verificación: 52 pruebas unitarias; prueba SQL `limites-frecuencia` (3 permitidas y la 4.ª rechazada, clave separada, API limitada, solo `service_role`); **E2E local con el Worker real**: factura y recibo propios 200, ajena 404, plantilla no permitida 403, sin documento 400, destino no válido 400, límite 5/h → 429, contenido inyectado ignorado y PDF adjunto. Evidencia: `.corpus/pruebas/c1a-correo-seguro.txt`.
- Despliegue: **aplicar la migración antes de desplegar el Worker** (si no, los correos se rechazan con 503 porque el límite no se puede comprobar).

### 2026-12-26 — **C1a aprobado por el usuario (L3)**.

### 2026-12-26 — **C1a CERRADO**: migración de límites aplicada en producción (usuario) y en pruebas (Claude Code, `db push --linked`), despliegue y factura real con PDF; `humo-corte` correcto.

### 2026-12-26 — Fase B · C1b Permisos en las funciones de escritura (B-052, B-014, B-020) (en verificación)
- Rama `seguridad/c1b-permisos-rpc`. Mapa de las 33 funciones de escritura desde la base local migrada: 17 leían la empresa del perfil y casi ninguna comprobaba el rol. La interfaz no restringe acciones por rol, solo módulos del menú.
- Decisiones del usuario (ADR-017): anular/cerrar facturas → administrador y contador; anular/editar cobros → administrador, agente y contador.
- Migración `20261226140000_permisos_rpc.sql` **generada** a partir de las definiciones vigentes (21 funciones): empresa desde `current_tenant_id()` y comprobación de rol al inicio; `generar_facturas_recurrentes` limitado a la empresa del usuario (**B-020**: procesaba todas las empresas); `is_super_admin()` exige aal2 al consultarse por el propio super admin.
- Pruebas: nueva `prueba-c1b-permisos` (19 casos, todos OK); V03 (recurrentes ya no tocan Beta) y X03 (aal1 no escribe ni el super admin lee; aal2 sí) con las salidas nuevas; resto de pruebas de base de datos sin cambios. Corrección de B-073: solo al super admin le falta dónde cambiar la contraseña.
- E2E: R1 23/23, R3 18/18, R4 11/11; R2 19/19 tras invertir los dos casos que fijaban el comportamiento corregido (F016: el agente recibe "Sin permiso" y el contador anula y cierra; F020: la plantilla de Beta ya no avanza). B-075 retirado: era B-020, ya en el backlog. Evidencia: `.corpus/pruebas/c1b-permisos.txt`.

### 2026-12-26 — **C1b aprobado por el usuario (L3)**.

### 2026-12-28 — **C1b CERRADO**: migración aplicada en producción (usuario) y en pruebas (Claude Code); la app funciona con normalidad (usuario); comprobado en pruebas que las funciones usan la empresa con 2FA y el rol.

### 2026-12-26 — Fase B · C1c Correcciones puntuales de seguridad (B-053, B-051, B-057, B-050) (en verificación)
- Rama `seguridad/c1c-correcciones`. **B-053:** `team.functions.ts` comprueba el administrador con `has_role` (empresa actual y 2FA). **B-050:** tabla `invitaciones_miembro` (solo `service_role`) que `addMember` rellena antes de crear la cuenta y `handle_new_user()` consume por el correo (vigencia 10 min): sin empresa huérfana. **B-051:** `profiles` solo permite a los usuarios actualizar `nombre` y `email`; el cambio obligatorio usa `cambiarPasswordObligatoria` (servidor: contraseña + indicador). **B-057:** `url_webhook_permitida()` y disparador en `webhook_endpoints` (al crear o cambiar la URL), validación en `createWebhookEndpoint` y en el despacho (`src/lib/webhook-url.ts`). En el entorno local de pruebas se permite la red local con `app.webhooks_red_local` y `WEBHOOK_PERMITIR_RED_LOCAL` (nunca en producción).
- Migración `20261226160000_correcciones_c1c.sql`. Pruebas: `prueba-c1c` (invitado en su empresa sin empresa nueva, caducada y autorregistro como antes; indicador "permission denied" y nombre permitido; 7 URL comprobadas), X01/X02 con las salidas nuevas, 55 pruebas unitarias. R1 y R4 adaptados (F004 por la función de servidor y comprobación de la contraseña nueva; F008 sin empresa huérfana).
- Resultados: **R1 23/23, R2 19/19, R4 11/11**. Efectos observados: (1) cambiar la contraseña desde el servidor cierra las sesiones abiertas → la página vuelve a iniciar sesión con la contraseña nueva, sin cambio visible; (2) al quitar el acceso a un miembro **su cuenta ya se borra** (sin empresa huérfana desaparece el registro de auditoría que la bloqueaba: B-064 resuelto para miembros). La opción de red local solo la puede activar `supabase_admin` (el usuario `postgres` recibe "permission denied"). Evidencia: `.corpus/pruebas/c1c-correcciones.txt`.

### 2026-12-28 — **C1c aprobado por el usuario (L3)**.

### 2026-12-28 — **C1c CERRADO**: migración en producción (usuario) y en pruebas (Claude Code), Workers desplegados; recuento en producción: **0 empresas sin usuarios** (no hubo empresas huérfanas que limpiar).

### 2026-12-28 — Fase B · C1d Guardas de ruta (B-011) (en verificación)
- Rama `seguridad/c1d-guardas-ruta`. `src/lib/permisos-rutas.ts`: la entrada del menú más específica que cubre la ruta decide (`/nomina/periodos/…` → Nómina); el super admin solo accede a lo que su menú le muestra; rutas fuera del menú no se bloquean (las protege la RLS o son 404). `AppShell` muestra "No tienes acceso a esta sección" con enlace al inicio en lugar de la página.
- Pruebas: 5 unitarias nuevas (60 en total). E2E: R2 19/19 sin cambios; los 5 casos que fijaban el acceso por URL a páginas de otros roles (R1 F009, R3 F026-F029, F031, F041, R4 F042-F046) se invierten para esperar el aviso. Resultados: **R1 23/23, R2 19/19, R3 18/18** (F037 falló una vez por un clic que no apareció a tiempo y pasó aislado: intermitente), **R4 11/11**. Evidencia: `.corpus/pruebas/c1d-guardas.txt`.

### 2026-12-28 — **C1d aprobado por el usuario (L3)**. Con C1d termina C1.
- **CI del PR de C1d en rojo por el ensayo de migración (S5), causado por C1c:** `cargar.mjs` vaciaba solo las 45 tablas del esquema base y `invitaciones_miembro` (C1c) referencia a `tenants` → TRUNCATE 0A000. Ahora vacía todas las tablas reales de `public` del destino. Ensayo local completo correcto. Lección: ejecutar el ensayo de migración en la verificación de todo slice que añada tablas.

### 2026-12-28 — **C1d CERRADO** (desplegado por el usuario). **C1 completa** (C1a–C1d).

### 2026-12-28 — Fase B · M4 Sección «Seguridad» para todos los roles (B-073, en verificación)
- Rama `mejora/b073-seguridad-usuarios`. El menú «Verificación en dos pasos» (`/mfa`, todos los roles) pasa a «Seguridad» con `CambiarPasswordCard` (compartido con Perfil de Empresa → Seguridad) y la 2FA. La contraseña actual la comprueba `verificarPasswordActual` en el servidor (token de Auth aparte, descartado; límite 5/15 min con `consumir_limite`); el cambio lo hace el navegador con `updateUser`, así la sesión (aal2) se mantiene.
- Pruebas: R1 **24/24** con el caso nuevo `B073-seguridad` (super admin: actual incorrecta rechazada, cambio correcto, sigue con sesión, entra con la nueva) y el menú renombrado; 60 unitarias; tipos.

### 2026-12-28 — **M4 aprobado por el usuario (L3)**.

### 2026-12-28 — **M4 CERRADO** (desplegado por el usuario).

### 2026-12-28 — Fase B · C2a Facturas y cobros (B-024, B-032, B-021) (en verificación)
- Plan de C2 aprobado por el usuario: C2a facturas y cobros → C2b claves foráneas → C2c cotizaciones y NCF → C2d recurrentes (decisión: **implementarlas de verdad**).
- Rama `correccion/c2a-facturas-cobros`. Migración `20261228120000_facturas_cobros.sql` generada a partir de las definiciones vigentes: `actualizar_factura` (suelta `facturas.asiento_id` antes de borrar el asiento, cuenta 4.1.01, líneas con total, reglas del usuario: sin cobros y mismo mes, cliente de la empresa); `registrar_cobro` con una sola versión, validaciones y cuenta según el método; `editar_cobro` con los códigos reales y validación del saldo; `registrar_cobro_api` con las mismas reglas; `reparar_asientos_cobros()` (solo `service_role`, idempotente, auditada), ejecutada por la migración.
- Recuento en producción (usuario, solo números): **15 cobros activos sin asiento** de 652 (46 editados alguna vez). Decisión: repararlos según su método (ADR-018).
- Pruebas: `prueba-c2a` (10 reglas, API, reparación a Banco cuadrada y auditada, segunda pasada 0); V01 (editar funciona), V08 (no se cobra una anulada), V09 (asiento recreado y cuadrado); ensayo de migración correcto; R2 19/19 tras invertir F013 (pago inicial registrado), F014 (editar funciona) y F022 (asiento recreado); R3 18/18; R4 11/11 (cobros por la API). Evidencia: `.corpus/pruebas/c2a-facturas-cobros.txt`.

### 2026-12-28 — **C2a aprobado por el usuario (L3)**.

### 2026-12-28 — **C2a CERRADO**: migración en producción (usuario) y en pruebas, Workers desplegados; recuento: 0 cobros activos sin asiento y 15 asientos recreados; el usuario comprobó editar factura, crédito con pago inicial y cobro por transferencia.

### 2026-12-28 — Fase B · C2b Claves foráneas (B-016) (en verificación)
- Rama `correccion/c2b-claves-foraneas`. Comparación con el historial: las migraciones de Lovable **tampoco** definían las claves de las 22 tablas sin `tenant_id` → `tenants` ni las de empleado, producto, cliente, asientos y cuentas (la nota original de B-016 se corrige). Se diseñaron 38 claves con las reglas de borrado de las existentes: tenant → CASCADE; asientos → SET NULL; cuentas, clientes y empleados → NO ACTION; producto en líneas y factura de un movimiento → SET NULL; producto de un movimiento y gasto de un pago → CASCADE. Sin clave: columnas polimórficas y `created_by`. Índices en las 16 columnas de relación; `NOTIFY pgrst`.
- Recuento de huérfanos en producción (usuario, solo números): 0 salvo **25 filas** de `isr_escalas` (20) y `tss_tasas` (5) de **5 empresas eliminadas**; decisión del usuario: la migración las borra antes de crear las claves.
- Pruebas: `prueba-c2b` (90 claves en public; ninguna tabla sin clave a la empresa; borrar empresa borra su ISR/TSS; borrar producto borra sus movimientos y deja las líneas sin producto; borrar empleado con ausencias se impide; no se crean ausencias de empleados inexistentes); ensayo de migración; **R2 19/19** (recurrentes con plantillas), **R3 18/18** (préstamos, ausencias y terminaciones con datos), **R4 11/11** (eliminar empresa).

### 2026-12-28 — **C2b aprobado por el usuario (L3)**.

### 2026-12-28 — **C2b CERRADO**: migración en producción (aviso: 20 y 5 filas borradas; recuento posterior 0 y 0) y en pruebas (90 claves); facturas recurrentes visibles (préstamos y ausencias sin datos en producción).

### 2026-12-28 — Fase B · C2c Cotizaciones y NCF (B-029, B-054) (en verificación)
- Rama `correccion/c2c-cotizaciones-ncf`. Decisiones del usuario: facturar cotizaciones enviadas o aprobadas, una vez; al convertir, tipo NCF y condición (crédito a 30 días, sin cuotas); bloquear la emisión con secuencia agotada o vencida y avisar antes (menos de 50 números o 30 días).
- Migración `20261228160000_cotizaciones_ncf.sql` generada de las definiciones vigentes: `crear_cotizacion` y `actualizar_cotizacion` guardan `producto_id` y validan cliente y productos; `convertir_cotizacion_a_factura` con `FOR UPDATE`, estado y vencimiento a 30 días; `siguiente_ncf_libre` comprueba tope y vencimiento; `crear_factura_api` usa el mismo asignador; `fn_descontar_stock_factura` rechaza productos de otra empresa (antes una factura podía descontar el stock de otra empresa); RPC nueva `estado_ncf`. UI: diálogo de conversión y componente `AvisoNcf`.
- Hallazgo registrado: B-076 (`crear_factura` no valida que el cliente sea de la empresa).
- Pruebas: `prueba-c2c` 10/10; V02 (stock 196→193, segunda conversión rechazada) y X04 (tope rechazado) invertidos; movimientos de inventario de los datos sintéticos 12→13 por la conversión que ahora descuenta stock. **R2 19/19** (conversión B01 a crédito por el diálogo, vence a 30 días, stock −3), **R1 24/24**. Recuento en producción (usuario): 0 secuencias agotadas, vencidas, por agotarse o por vencer (12 activas) → nadie queda bloqueado.

### 2026-12-29 — **C2c aprobado por el usuario (L3)**.

### 2026-12-29 — **C2c CERRADO**: migración en producción y en pruebas, Worker desplegado; el usuario comprobó la conversión de cotizaciones.

### 2026-12-29 — Fase B · C2d Facturas recurrentes (B-031) (en verificación)
- Rama `correccion/c2d-recurrentes`. Decisiones del usuario: emisión automática diaria (6:00 RD) más el botón; una sola factura por plantilla atrasada; sin correo automático.
- Migración `20261229120000_facturas_recurrentes.sql`: columnas `ultima_emision`, `ultima_factura_id` (FK SET NULL) y `ultimo_error`; generador reescrito sobre `crear_factura_api` con `FOR UPDATE SKIP LOCKED`, subtransacción por plantilla y auditoría `emitir_factura_recurrente`; cron `emitir-facturas-recurrentes` (`0 10 * * *`). UI: aviso de facturas emitidas, columna de última emisión con el error, botón desactivado mientras corre, errores al guardar líneas o eliminar ya no se ignoran.
- Recuento en producción (usuario): 1 plantilla activa, de 1 empresa, atrasada más de un mes, a crédito en cuotas. Decisión del usuario: **desactivarla antes de aplicar la migración** para que no emita sola. Hecho por el usuario el 2026-12-29 (desactivadas: 1).
- Pruebas: `prueba-c2d` 11/11 (emite y salta de periodo, cuotas 333,33+333,33+333,34, NCF agotado guarda el error y no avanza, sin líneas, otra empresa intacta, segunda ejecución 0, cron emite todas); V03 invertido; cron-trabajos y recuento de claves actualizados. Ensayo de migración completo; **R2 19/19** (el botón emite la factura de la plantilla de Alfa, próxima al mes siguiente; Beta intacta).

### 2026-12-29 — **C2d aprobado por el usuario (L3)**.

### 2026-12-29 — **C2d CERRADO** y con él **C2**: migración en producción y en pruebas, Worker desplegado; recuento 1 trabajo programado y 0 plantillas activas.

### 2026-12-29 — Fase B · C3 Gastos, contabilidad y nómina (B-048, B-012, B-013, B-060) (en verificación)
- Rama `correccion/c3`. Decisiones del usuario: cuenta 1.1.02.02 Préstamos a Empleados con asiento al prestar; preaviso y cesantía según los arts. 76 y 80. Recuento en producción: 0 asientos de nómina descuadrados, 0 préstamos, 0 terminaciones, 0 gastos a crédito pagados de más; escala ISR del año en las 3 empresas.
- Migración `20261229140000_gastos_nomina.sql` (de las definiciones vigentes): cuenta 1.1.02.02 en todas las empresas y en `seed_tenant_defaults`; `registrar_prestamo_empleado` con asiento y `REVOKE INSERT` en `prestamos_empleado`; `cerrar_nomina` acredita las cuotas; `calcular_prestaciones` con días, tramos legales, rol y 2FA; `registrar_terminacion` no duplica; `registrar_pago_gasto` y `registrar_gasto` al neto; `anio_escala_isr`, `calcular_isr_mensual(_tenant, _gravable, _anio)` y `nominas.aviso_isr`. UI: «Sale de» en préstamos, saldo neto en gastos, aviso ISR en el período.
- Hallazgo registrado: B-077 (cancelar un préstamo no salda la cuenta).
- Pruebas: `prueba-c3` 15/15; W08 invertido (7 800 rechazado, 10 800 → pagado); datos sintéticos: el préstamo se crea con la función y los asientos descuadrados pasan de 1 a 0. **R3 18/18** (pago del total rechazado y del neto aceptado, préstamo con asiento, nómina con asiento cuadrado, terminación calculada y registrada).

### 2026-12-29 — **C3 aprobado por el usuario (L3)**.

### 2026-12-29 — **C3 CERRADO**: migración en producción y en pruebas, Worker desplegado; 3 de 3 empresas con la cuenta 1.1.02.02.

### 2026-12-29 — Fase B · C4 Correcciones pequeñas (B-076, B-055, B-078) (en verificación)
- Rama `correccion/c4`. Decisión del usuario: C4 solo con las correcciones pequeñas; B-059, B-064, B-065, B-017, B-007 y B-077 pasan a C4b. B-055: cambiar el texto (sin correo), una solicitud pendiente por empresa en la base. Hallazgo B-078 (el administrador podía insertar su suscripción activa y con cualquier precio): corregido en C4 por decisión del usuario. B-006 ya estaba hecho en C1a: se marca.
- Recuento en producción (usuario): 0 empresas con varias solicitudes pendientes, 0 pendientes, 0 suscripciones activas sin activador, 0 facturas con cliente de otra empresa: el índice se puede crear y nadie aprovechó los fallos.
- Migración `20261229160000_planes_facturas.sql`: `crear_factura` valida el cliente; `precio_plan` y `solicitar_plan` (administrador, estado pendiente, precios del servidor, auditoría `solicitar_plan`); se quita `susc_insert_admin`; índice único parcial `uq_suscripciones_pendiente_tenant`. UI de planes con la RPC, texto nuevo y botones «Solicitud pendiente».
- Pruebas: `prueba-c4` 10/10; datos sintéticos con la RPC (registros de auditoría +2); `planes.test.ts` compara los precios de `planes.ts` con los de la migración; vitest 61/61; `tsc` limpio; **R4 11/11** (F042-solicitar por la RPC, total 3 190, botones bloqueados); **R2 19/19** (una primera ronda tuvo 2 fallos de red del equipo, `ERR_NETWORK_IO_SUSPENDED`; repetida limpia).

### 2026-12-29 — **C4 aprobado por el usuario (L3)**.

### 2026-12-29 — **C4 CERRADO**: migración en producción y en pruebas, Worker desplegado; RPC `solicitar_plan`, índice de pendientes y sin `susc_insert_admin` (1, 1, 0).

### 2026-12-29 — Fase B · C4b Cuentas, accesos y préstamos (B-059, B-064, B-065, B-017, B-007, B-077) (en verificación)
- Rama `correccion/c4b`. Decisiones del usuario: autor en blanco al borrar una cuenta (con el correo guardado en la auditoría); e-CF «Próximamente»; al cancelar un préstamo se elige devuelto (Caja o Banco) o condonado (6.1.02.01).
- Recuento en producción (usuario): 0 certificados digitales (la subida se puede cerrar sin perder nada), 0 préstamos cancelados con saldo, 18 registros de auditoría sin autor (acciones sin usuario, p. ej. del servidor o del cron: hasta ahora no se podía borrar ninguna cuenta con auditoría, así que no vienen de cuentas borradas); se verán con «—».
- Migración `20261229180000_cuentas_prestamos.sql`: 5 claves a `auth.users` con `ON DELETE SET NULL`; `logs_auditoria.usuario_email` con disparador y relleno de los existentes; RPC `cancelar_prestamo_empleado`; `REVOKE UPDATE, DELETE` en `prestamos_empleado`.
- App: tarjeta de contraseña en el panel del super admin; `removeMember` informa del error de borrado; `cambiar-password` sin recarga; `<Navigate>` en `AppShell`; «Nómina no encontrada»; sección e-CF «Próximamente» y subida de certificados en 503; columna «Usuario» en Auditoría; diálogo de cancelación de préstamos.
- Pruebas: `prueba-c4b` 10/10 (devuelto y condonado con asiento cuadrado, sin UPDATE directo, otra empresa, borrar la cuenta del admin de Alfa conserva facturas y auditoría); `prueba-c2c` caso 7 ya no depende de la fecha del día; vitest 61/61; `tsc` limpio; **R1 24/24** (F004 con aviso visible; `F001-alta` esperaba 35 cuentas: son 36 desde C3, prueba corregida); **R3 19/19** (nuevo `F034-cancelar`); **R4 11/11**.

### 2026-12-29 — **C4b aprobado por el usuario (L3)**.

### 2026-12-29 — **C4b CERRADO**: migración en producción y en pruebas, Worker desplegado; comprobación 1, 1, 5, 0.

### 2026-12-30 — Fase B · C5a Dependencias con avisos (B-009, B-010, U-018) (en verificación)
- Rama `calidad/c5a-dependencias`. Decisión del usuario: `xlsx` 0.20.3 desde la distribución oficial de SheetJS.
- `bun audit fix` dentro de los rangos (78 avisos); `seroval`/`seroval-plugins` 1.9.11/1.9.4 por override (el bot los había dejado en 1.5.x); `zod` 4.6.7; `@react-email/render` 2.3.2 (y override para la copia de `@react-email/components`); `vitest` 4.1.12; se retira `react-email` (servidor de vista previa sin uso; U-018 resuelta). `bunfig.toml` impide versiones de menos de 24 h: se eligieron las anteriores (`seroval` 1.9.12 era del mismo día).
- `@cloudflare/vite-plugin` 1.72.4 (miniflare 5) hacía caer el runtime local en Windows (2 caídas por ronda R2 tras enviar un correo); con 1.33.1, 0 caídas: se fija en 1.33.1 y `undici`/`ws`/`sharp`/`esbuild` quedan como riesgo aceptado (solo `wrangler dev`).
- Incidencia de pruebas: el script de rondas dejaba vivos los `node` de `wrangler dev` (22 procesos acumulados en el día) y el sistema se quedó sin memoria; corregido en el script.
- Resultado: `bun audit` 132 → 44, 0 críticos. Pruebas: `tsc` limpio; vitest 62/62 (nueva `xlsx.test.ts`: escribe y relee un libro); **R1 24/24, R2 19/19, R3 19/19, R4 11/11** (funciones de servidor con `seroval` nuevo, correos con `@react-email/render` nuevo, API con zod 4).

### 2026-12-30 — **C5a aprobado por el usuario (L3)**.

### 2026-12-30 — **C5a CERRADO**: Worker desplegado; el usuario comprobó en producción sesión, funciones de servidor y exportación a Excel.

### 2026-12-30 — Fase B · C5b Formato y lint bloqueante (en verificación)
- Rama `calidad/c5b-formato`. Lint de partida: 6 999 errores en 149 archivos (6 632 de Prettier, 366 `no-explicit-any`, 1 `no-non-null-asserted-optional-chain`) y 12 avisos.
- Prettier en `src/`, `e2e/` y configuración (131 archivos). Fuera: `*.md`, `docs/`, `archivo/`, `infra/` (Prettier rellenaría las tablas de Markdown y reescribiría el historial). Nuevo script `format:check`; en CI el formato y el lint **bloquean**; `no-explicit-any` es aviso hasta C5c. Resultado: 0 errores, 378 avisos (366 `any`, 12 `react-refresh`).
- Único cambio de código: `removeMember` exige la empresa del administrador (`profile?.tenant_id!` podía ser `undefined` y coincidir con un miembro inexistente).
- Verificación de que el formateo no cambia el comportamiento: build antes y después comparado sin hashes ni espacios; solo difieren `team.functions` (el arreglo), claves de objeto sin comillas, el espacio final de textos JSX separado en su propio nodo (mismo texto) y la lista de archivos públicos (cambia en cada build). `tsc` limpio; vitest 62/62; **R1 24/24**.
- Pendiente tras la fusión: añadir el commit del formateo a `.git-blame-ignore-revs` (su hash solo se conoce después del squash).

### 2026-12-30 — **C5b aprobado por el usuario (L3)**.

### 2026-12-30 — **C5b CERRADO**: fusionado (`e2d9044`), CI en verde con formato y lint bloqueantes. Se añade `.git-blame-ignore-revs` con ese commit (GitHub lo aplica solo; en local, `git config blame.ignoreRevsFile .git-blame-ignore-revs`).

### 2026-12-30 — Fase B · C5c Tipos de la base y `any` (en verificación)
- Rama `calidad/c5c-tipos`. `src/integrations/supabase/types.ts` regenerado del esquema propio (`supabase gen types --local`, conservando la cabecera de PostgREST): faltaban 2 tablas (`invitaciones_miembro`, `limites_frecuencia`) y 9 funciones de las correcciones. Nuevo `infra/supabase/tests/tipos.sh` y paso «Tipos de la base al día» en el CI: falla si `types.ts` no coincide con las migraciones.
- Fuera los 59 `(supabase as any)` y 100 `: any` en callbacks; tipados la cola de correo (`PayloadCola` sobre `CorreoEnCola`), la respuesta de `generar_ir3`, los grupos de cobros y los detalles de la actividad del super admin. El tipado destapó `null` sin tratar: filtros de búsqueda con `filter(Boolean)` (clientes, productos, correos del super admin) y la etiqueta del método de cobro. Argumentos opcionales de RPC: `undefined` en lugar de `null` (mismo efecto: valor por defecto NULL).
- `any`: 366 → 200 (decisión del usuario: el resto, con el código muerto, en C5c2). `tsc` y lint sin errores.
- Verificación: build comparado con `main` con las mismas variables: solo cambian los archivos tocados, un renombre de variable en la cola de correo y las rutas del manifiesto. vitest 62/62; **R1 24/24, R2 19/19, R3 19/19, R4 11/11**.

### 2026-12-30 — **C5c aprobado por el usuario (L3)**.

### 2026-12-30 — **C5c CERRADO** (fusionado como `205dff1`). Incidencia en CI tras la fusión: el paso nuevo «Tipos de la base al día» falló porque `public.ecr.aws` rechazó la descarga de `postgres-meta` («Data limit exceeded»); no era un desfase de tipos (en local coinciden). Corrección: `tipos.sh` reintenta con `SUPABASE_INTERNAL_IMAGE_REGISTRY=ghcr.io` (la imagen existe allí; comprobado).

### 2026-12-30 — Fase B · C5d Índices (B-062) (en verificación)
- Rama `calidad/c5d-indices`. Esquema local: 25 tablas con `tenant_id` sin índice por esa columna y unas 50 claves foráneas sin índice; `user_roles` y `profiles` ya cubiertos (índice único por `user_id`; clave primaria).
- Estadísticas de producción (usuario, solo números de `pg_stat_user_tables`): `asiento_lineas` 2 483 filas y 1 205 lecturas completas (casi una por asiento), `facturas` 1 350, `cobros` 1 230, `factura_cuotas` 834, `factura_lineas` 66 sin ninguna por índice. Datos todavía pequeños: los índices son para el crecimiento.
- Migración `20261230120000_indices.sql`: 37 índices (7 por empresa y fecha, 18 de claves foráneas, 9 de `tenant_id`, 3 de autores para el borrado de cuentas de C4b). Sin `CONCURRENTLY` (va en transacción; tablas pequeñas).
- Efecto en las pruebas: `prueba-c2a` elegía un cobro con `LIMIT 1` sin `ORDER BY` y con los índices salía otro; ahora ordena por NCF. Revisadas las funciones con `LIMIT 1`: todas ordenan o buscan por una clave única. Riesgo registrado como B-079: las líneas no tienen orden explícito.
- Pruebas: `prueba-c5d` 3/3; pruebas de BD coinciden (dos ejecuciones seguidas); `tipos.sh` al día; **R2 19/19** (facturas con sus líneas, cotizaciones, conduces y cobros).

### 2026-12-30 — **C5d aprobado por el usuario (L3)**.

### 2026-12-30 — **C5d CERRADO**: migración en producción (comprobación 8 de 8) y en pruebas.

### 2026-12-30 — Fase B · C5c2 Resto de `any` y código muerto (en verificación)
- Rama `calidad/c5c2-any`. Código muerto calculado con el grafo de importaciones (entradas: rutas, router, servidor, pruebas): 38 archivos sin uso, que coinciden con la Capa 2 (33 componentes de `components/ui`, `hooks/use-mobile`, 4 módulos e-CF: `build-xml`, `dgii-client`, `sign-xml`, `types`; ADR-004, quedan en el historial de git). Se retiran 25 dependencias que solo usaban ellos (18 de Radix, `react-hook-form`, `@hookform/resolvers`, `cmdk`, `date-fns`, `embla-carousel-react`, `react-day-picker`, `react-resizable-panels`, `vaul`). Se conserva `@cloudflare/vite-plugin` (aporta el `wrangler` del despliegue) y `/mfa-challenge`. B-005 marcado (drizzle ya archivado).
- `any`: 200 → 0 en la app. Clientes de Supabase tipados con `Database` (correo, PDF, cola); estados de formularios con `Tables`/`TablesInsert`/`Enums`; respuestas jsonb tipadas (`calcular_prestaciones`); cuerpo del envío de correo y evento de Resend como datos sin validar (`unknown` y comprobación); `mensajeError(e)` para los `catch`; `NULO` para enviar `null` explícito a las RPC (los tipos generados no lo admiten y omitir la clave podría elegir otra versión de la función, B-032). Única excepción justificada: el mapa de plantillas de autenticación (`eslint-disable` con motivo). En pruebas unitarias la regla está desactivada (simulaciones de Supabase).
- `no-explicit-any` pasa a **error** en el lint. `tsc` y lint sin errores; vitest 62/62; **R1 24/24, R2 19/19, R3 19/19, R4 11/11**.

### 2026-12-30 — **C5c2 aprobado por el usuario (L3)**.

### 2026-12-30 — **C5c2 CERRADO**: Worker desplegado; el usuario comprobó cobros, gastos, empleados y los PDF de factura y recibo.

### 2026-12-30 — Fase B · C5e Cobertura de pruebas (en verificación)
- Rama `calidad/c5e-cobertura`. Medición con `@vitest/coverage-v8` 4.1.12 (misma versión que vitest; más de 24 h publicada). Punto de partida en `src/lib`: **33,6 % de líneas** (437 de 1 300); la cola de correo, los recordatorios de cuotas, la autenticación de la API y de las rutas internas, el cifrado del certificado, el PDF del recibo y las plantillas de correo, sin ninguna prueba.
- Pruebas nuevas (60): `procesar-cola` (11: autorización, espera por límite, envío y prioridad, adjuntos, duplicados, caducidad, máximo de reintentos, 429, 403, error genérico), `recordatorios-cuotas` (5: día exacto, pagadas/avisadas/empresa apagada, mora una sola vez con días, factura anulada o cliente sin correo, fallo de envío), `autenticacion` (10: Bearer, clave inválida, límite 120/60 s y fail-open, `generateApiKey`, CORS, sesión, empresa y rol de administrador en la propia empresa), `utilidades` (7: cifrado AES-GCM ida y vuelta, IV distinto, clave o datos alterados, `mensajeError`, `NULO`, validaciones), `documentos` (8: PDF de recibo y conduce, asunto y cuerpo de las 4 plantillas transaccionales), `envio-interno` (5: encolado con token de baja, reutilización del token, suprimidos y bajas, fail-closed, plantilla desconocida o cola caída).
- Resultado: **108 pruebas; cobertura de líneas 71,2 %** (sentencias 68,6 %, ramas 62,6 %, funciones 62,5 %). Sin probar a nivel unitario, a propósito: las funciones de servidor de equipo, super admin, contraseña y claves (dependen del middleware de sesión; las cubren R1 y R4).
- CI: el paso de pruebas corre con cobertura y falla por debajo de los umbrales (70/67/60/60). No cambia código de la app (sin rondas e2e).

### 2026-12-30 — **C5e aprobado por el usuario (L3)**.

### 2026-12-30 — **C5e CERRADO** (fusionado, CI en verde con el umbral de cobertura) y con él **C5**. **Fase B completada**: C1–C4b (correcciones) y C5a–C5e (calidad).
- Estado final: `bun audit` sin críticos (44 avisos con riesgo aceptado, `15-security-review.md` §8.1); formato y lint bloqueantes; 0 `any` en la app; `types.ts` comprobado contra el esquema en CI; 37 índices nuevos; cobertura de `src/lib` 71,2 % con umbral; pruebas SQL, R1–R4 y ensayo de migración en verde.
- Incertidumbres cerradas al revisar: U-020 (producción la construye el CI propio) y U-025 (resuelta en C2d).

### Siguiente
- **S7b** tras el periodo estable: retirar `/lovable/email/queue/process`, el NS `notify` y el TXT `_lovable-email` del DNS, y despublicar la app en Lovable.
- **Backlog abierto** (requiere priorizar con el usuario): B-054 (configuración fiscal guardada sin uso), B-060 (pantalla de escalas ISR y escala 2028), B-079 (orden de las líneas), B-008, B-022/B-023, B-026…B-047 y B-055…B-069 de cada pantalla.
- **Incertidumbres abiertas que necesitan al usuario:** U-021 (¿el super admin debe leer datos de negocio?), U-023 (ITBIS antes o después del descuento), U-027 (formato DGII de 606/607/608 con su contador), U-010 (webhooks hacia Academia: conteo), U-013 y U-016 (comprobaciones de catálogo y de restauración), U-029 (enlace de baja visible en los correos).
- **A1** (Academia Ceapsi): solo cuando el usuario lo decida.

### 2026-12-30 — Decisiones del usuario sobre las incertidumbres abiertas
- **U-021:** no; el super admin no debe leer datos de negocio de las empresas → slice D2.
- **U-023:** el ITBIS va **después del descuento** → slice D1. Las facturas y cotizaciones ya emitidas se dejan como están (tienen NCF y se reportaron); el ITBIS se guarda repartido por línea.
- **U-027:** los TXT 606/607/608 cumplen la especificación (revisados por su contador) → resuelta.

### 2026-12-30 — Fase C · D1 ITBIS después del descuento (U-023) (en verificación)
- Rama `decision/d1-itbis`. Migración `20261230140000_itbis_despues_descuento.sql`, generada de las definiciones vigentes: `crear_factura`, `actualizar_factura`, `crear_factura_api`, `crear_cotizacion` y `actualizar_cotizacion` multiplican el ITBIS (del documento y de cada línea) por `(subtotal − descuento) / subtotal`; `generar_facturas_recurrentes` calcula el total igual para que las cuotas cuadren. Sin descuento el factor es 1: mismo resultado que antes, céntimo a céntimo. `convertir_cotizacion_a_factura` usa `crear_factura`.
- Recuento en producción (usuario): 2 facturas emitidas con descuento e ITBIS (ninguna pendiente; se quedan como están), 0 cotizaciones abiertas con descuento, 0 recurrentes activas con descuento.
- App: `src/lib/totales.ts` (`calcularTotales`) sustituye el cálculo repetido de factura nueva y cotización nueva; el descuento en porcentaje se redondea como `calcular_descuento_abs`.
- Pruebas: `prueba-d1` 8/8 (sin descuento igual; 10 % → ITBIS 97,20 y total 997,20 con 600 gravado y 400 exento; ITBIS por línea; asiento cuadrado; edición por monto; API; cotización; recurrente en 3 cuotas que suman el total); `totales.test.ts` 5/5; el resto de pruebas de BD sin cambios; **R2 19/19**.

### 2026-12-30 — **D1 aprobado por el usuario (L3)**.

### 2026-12-30 — **D1 CERRADO**: migración en producción y en pruebas, Worker desplegado; el usuario comprobó ITBIS 162 y total 1 062 en una factura nueva con 10 % de descuento.

### 2026-12-30 — Fase C · D2 El super admin sin datos de negocio (U-021) (en verificación)
- Rama `decision/d2-superadmin`. Decisiones del usuario: el panel conserva totales por empresa (número de facturas, volumen total y del mes); de la auditoría, solo eventos de plataforma.
- Migración `20261230160000_superadmin_sin_negocio.sql`: fuera `super_admin_select_all_{facturas,cobros,clientes,asientos,alineas}`; `super_admin_select_all_logs` sustituida por `super_admin_select_logs_plataforma` (`registro_empresa`, `empresa_eliminada`, `miembro_agregado`, `solicitar_plan`); nueva `resumen_empresas_superadmin()` (solo super admin; agrega por empresa). Se conservan empresas, perfiles, roles y suscripciones.
- Revisado de paso: `get_super_admin_emails()` tenía `GRANT` a `anon` en el esquema base, pero ya se retiró el 2026-12-21 (hoy solo `postgres` y `service_role`).
- App: el panel usa la función en lugar de leer las facturas; muestra el volumen del mes por empresa. `types.ts` regenerado.
- Pruebas: `prueba-d2` 10/10; `verificacion` (columna del super admin a 0 en datos de negocio; auditoría 25 → 5) y X03 (super admin con 2FA: 12 → 0 facturas) actualizadas; **R4 11/11**.

### 2026-12-30 — **D2 aprobado por el usuario (L3)**.

### 2026-12-30 — **D2 CERRADO**: migración en producción (comprobación 3, 1, 1) y en pruebas, Worker desplegado. Con D1 y D2 quedan resueltas U-021, U-023 y U-027.
- Pregunta del usuario sobre qué es indispensable: solo confirmar las copias de seguridad de la base propia de producción (no constaba ningún plan); el usuario las revisó en el panel de Supabase. Lo demás puede esperar; S7b, tras un mes de uso estable (propuesta: hacia el 2027-01-25).

### 2026-12-30 — Fase C · M5 Configuración fiscal en uso (B-054) (en verificación)
- Rama `mejora/b054-fiscal`. Decisiones del usuario: usar las tasas de ITBIS en las líneas; proponer las retenciones de ISR a personas físicas; régimen fiscal informativo.
- `src/lib/fiscal.ts` (`opcionesItbis`, `retencionIsrSugerida`, `esPersonaFisica`) y `src/hooks/use-config-fiscal.ts`. Facturas, cotizaciones y productos ofrecen las tasas de Configuración (más la de la línea si es otra) y la principal por defecto, también en la línea vacía inicial. Gastos propone el ISR retenido (02 servicios, 03 arrendamientos, persona física) mientras el usuario no lo escriba; al editar se respeta lo guardado. Configuración explica dónde se usa cada valor y refresca la caché al guardar. Sin cambios en la base.
- Pruebas: `fiscal.test.ts` 7/7 (vitest 120/120); **R2 19/19**; **R3 20/20** con el caso nuevo `F027-retencion-sugerida` (persona física y servicios → 100 sobre 1 000; empresa → 0; lo escrito a mano se respeta). Una primera ronda R3 tuvo un corte de red del equipo en F031; repetida limpia.

### 2026-12-30 — **M5 aprobado por el usuario (L3)**.

### 2026-12-30 — **M5 CERRADO**: fusionado y Worker desplegado.

### 2026-12-31 — Copias de seguridad de producción activadas
- El usuario comprobó que el proyecto de producción, en una organización Free, **no tenía copias**. Lo transfirió a su organización de pago de la misma cuenta, siguiendo la guía oficial (sin mover datos, sin corte, mismas claves y cadenas de conexión). Ahora hay **copia diaria**. Detalle y restauración: `22-guia-corte.md` §D.

### 2026-12-31 — Fase C · M6 Buscador de clientes y proveedores (B-080, pedido por el usuario) (en verificación)
- Rama `mejora/buscador-terceros`. Decisión del usuario: en el proveedor de Gastos y en el cliente de facturas, cotizaciones, conduces y recurrentes.
- `src/lib/buscar-terceros.ts` (nombre sin acentos ni mayúsculas; RNC o cédula por dígitos, desde 3; primero los que empiezan por el texto) y `src/components/BuscadorTercero.tsx` (combobox accesible, teclado, sin dependencias nuevas). `DialogContent`: Escape con la lista abierta solo cierra la lista (antes cerraba el diálogo y se perdía lo escrito; detectado en la prueba).
- Pruebas: `buscar-terceros.test.ts` 8/8 (vitest 128/128); **R2 19/19**; **R3 21/21** con el caso nuevo `F027-buscador-proveedor` (por nombre, por RNC con guion, Enter, sin coincidencias, Escape).

### 2026-12-31 — **M6 aprobado por el usuario (L3)**.

### Siguiente
- **Fase B:** C2 (facturación y cobros: B-024, B-032, B-029, B-031, B-020 ya hecho, B-021, B-016, B-054, B-048). **S7b** tras el periodo estable.
- B-015, B-018/B-019 y B-041 **aplicadas en producción** (2026-12-21). B-061 también aplicada y probada en la app.

### Incertidumbres abiertas tocadas
U-001 … U-012 (todas nuevas).

### Nuevos elementos en cuarentena
B-001 … B-005.
