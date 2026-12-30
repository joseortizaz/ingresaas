# 08 — Plan de migración (Capa 3)

Estado: **aprobado (L3, 2026-12-21)**. Decisiones de base: ADR-008 (esquema vivo), ADR-009 (Cloudflare propio), ADR-010 (Resend), ADR-011 (salir primero), ADR-012 (migración ejecutada por el usuario), ADR-013 (entornos).

Orden según la skill: dependencias primero → criticidad → sencillez → riesgo (el corte, al final de la fase A).
**Fase A** = réplica en infraestructura propia y corte con Lovable (sin cambios de comportamiento). **Fase B** = correcciones del backlog, ya fuera de Lovable. Cada slice se cierra con la checklist de abajo y aprobación L3 del usuario.

## Orden de slices

### Fase A — Salida de Lovable (réplica)

| # | Slice | Alcance | Contratos | Verificación | Vuelta atrás | Estado |
|---|---|---|---|---|---|---|
| S1 | Fundaciones del repo | Arreglar el CI existente (fallaba siempre en lint y nunca llegaba a pruebas ni build): instalación estricta con `bun.lock`, `tsc`, `vitest` y `vite build` bloqueantes, lint informativo hasta C5; `.gitattributes` (LF). Ajustes (ADR-014 y dependencias): claves de respaldo y `.env` → S6; fixtures y pruebas SQL → S2; formateo de Prettier → C5 | — (infraestructura) | pasos del CI reproducidos en una copia limpia con LF; CI verde en el PR (#34) | revertir el PR | **cerrado** (L3, 2026-12-21) |
| S2 | Base de datos propia | En `infra/supabase/` (ADR-015): migración base única desde el esquema vivo (ADR-008) seguida de B-015, B-018/B-019, B-041 y B-061; cola de correo sin la URL de Lovable; trabajos pg_cron de la lista viva (`despachar-webhooks` en una migración aparte, PR #35 ya fusionado); (archivar migraciones históricas y retirar `drizzle/` → S6); fixtures sintéticos y pruebas SQL de contratos al repo (`supabase/tests/`, contraseña local por variable) y al CI (desde S1); el usuario crea el proyecto Supabase de **pruebas**; aplicar y cargar fixtures | — (base de los contratos R1–R4) | `supabase db reset` local = esquema vivo (diff de esquema vacío salvo objetos de plataforma); verificaciones en lote P1–P3 con el mismo resultado que hoy | borrar y recrear el proyecto de pruebas; revertir el PR | **cerrado** (L3, 2026-12-22) |
| S3 | Construcción y despliegue propios | `vite.config.propio.ts` sin `@lovable.dev/vite-tanstack-config` (convive con `vite.config.ts` hasta S6, ADR-014); `previewAuthStorage.ts` sustituido por alias en la construcción propia; `wrangler` propio (`ingresaas`) con el cron `0 10 * * *`; despliegue a **pruebas** desde Actions con secretos del usuario | F-006, F-052, F-053, F-054 | despliegue en pruebas; inicio de sesión y guardas por rol (Playwright); páginas públicas; respuesta real de cada ruta | producción sigue en Lovable; revertir el PR | **cerrado** (L3, 2026-12-22) |
| S4 | Correo con Resend | Correos de autenticación por SMTP/hook de Resend; procesador de la cola `pgmq` con la API de Resend y las plantillas actuales; baja de correos; dominio de envío del usuario (DNS) | F-050, F-051 | envío real en pruebas a buzones de prueba para cada plantilla; baja y supresión; registro en `email_send_log` | pruebas únicamente; producción sigue con Lovable hasta S6 | **cerrado** (L3, 2026-12-23) |
| R1 | Réplica verificada: acceso y empresa | Suite `e2e/r1-acceso-empresa.mjs`; sin cambiar comportamiento | F-001…F-009 | 23/23 con la construcción propia y con la de Lovable (local), 15/15 humo en pruebas; respuestas reales del servidor y efectos en la base | no toca producción | **cerrado** (L3, 2026-12-23) |
| R2 | Réplica verificada: ventas, cobros y DGII (P1) | Suite `e2e/r2-ventas-cobros.mjs`; sin cambiar comportamiento | F-011…F-025, F-039, F-040 | 19/19 con la construcción propia y con la de Lovable (local), 6/6 humo en pruebas; reportes comparados con la base; F-025 por base de datos y S3 | no toca producción | **cerrado** (L3, 2026-12-23) |
| R3 | Réplica verificada: gastos, contabilidad y nómina (P2) | Suite `e2e/r3-gastos-nomina.mjs`; sin cambiar comportamiento | F-026…F-038, F-041 | 18/18 con la construcción propia y con la de Lovable (local), 6/6 humo en pruebas; ciclo completo de nómina, ISR 2026/2027, gastos y asientos | no toca producción | **cerrado** (L3, 2026-12-23) |
| R4 | Réplica verificada: planes, super admin, auditoría y API | Suite `e2e/r4-planes-api.mjs`; sin cambiar comportamiento | F-042…F-049 | 11/11 con la construcción propia y con la de Lovable (local), 5/5 humo en pruebas; API pública v1 y despacho de webhooks firmado contra un receptor local | no toca producción | **cerrado** (L3, 2026-12-23) |
| S5 | Ensayo de migración de datos | Scripts de exportación/carga (usuarios con hash y TOTP o plan B; 45 tablas por orden de FK; buckets), probados con datos sintéticos; **el usuario** los ejecuta con los datos reales hacia el proyecto de **producción propio** todavía sin tráfico | F-001…F-009 (acceso de usuarios existentes) | conteos por tabla comparados por el usuario; inicio de sesión de una cuenta real del usuario; archivos presentes | vaciar el proyecto de producción propio y repetir | **cerrado** (L3, 2026-12-24): ensayo sintético (local y CI) y ejecución real del usuario hacia el proyecto propio de producción — 49 conteos iguales, 0 distintos; 2 de 2 archivos; cuenta real con contraseña y 2FA (aal2) |
| S6 | Corte | Antes de la ventana (desde S4 y R1): dominio de envío verificado en Resend (DNS, U-008), webhook de Resend y `RESEND_WEBHOOK_SECRET`, `EMAIL_FROM` y `EMAIL_UNSUBSCRIBE_BASE_URL` de producción, Site URL y URL permitidas de Auth (`https://ingresaas.net`), límite de correos de Auth, TOTP activado, secretos del vault (`email_queue_*`, `webhook_dispatch_*`) iguales a los del Worker. Quitar las claves de respaldo de `vite.config.ts` y sacar `.env` de git (desde S1, ADR-014); `infra/` pasa a ser el único proyecto de Supabase: archivar `supabase/migrations` y retirar `drizzle/` (desde S2, ADR-015); respaldo nuevo; volcado del esquema y diff; pausa de escrituras (aviso de mantenimiento); carga final; secretos; DNS de `ingresaas.net` y del dominio de correo al sistema propio; pruebas de humo del usuario | todos (humo) | lista de humo por rol; conteos; correos; cron | DNS de vuelta a Lovable (Lovable Cloud intacto y congelado); ventana corta: lo escrito tras el corte se perdería | **cerrado** (L3, 2026-12-25): corte hecho, fase C completa (S6b fusionado y desplegado, URL de ensayo retirada, super admin con 2FA) |
| S7 | Cierre de la salida de Lovable | Quitar referencias restantes (texto de `/seguridad`, `.lovable/`, URLs de `API.md`); checklist "Salida" de `20-lovable-exit.md`; despublicar en Lovable tras un periodo estable | F-053 | búsqueda de "lovable" solo en documentación histórica; instalación y build limpios en CI | republicar en Lovable mientras exista | **en curso**: S7a aprobado (2026-12-25) (código sin Lovable salvo la ruta temporal del procesador) · S7b tras un periodo estable (vault a la ruta nueva, retirar la temporal, DNS `notify` y `_lovable-email`, despublicar Lovable) |

### Fase B — Correcciones del backlog (tras el corte)

Cada una cambia comportamiento: antes de empezarla se actualizan los contratos afectados y se aprueba como slice (L3). Agrupación propuesta; el detalle se cierra al abrir cada slice.

| # | Slice | Backlog | Contratos afectados | Verificación | Vuelta atrás |
|---|---|---|---|---|---|
| M1 | Correos de autenticación en español | B-070 | F-001, F-003, F-008 (y magic link, cambio de correo, reautenticación) | prueba unitaria que renderiza los 6 correos (español, IngreSaaS, sin el texto en inglés) + correo real en producción | revertir PR | **cerrado** (2026-12-25; correo real de recuperación en español verificado por el usuario) |
| M2 | PDF de la factura adjunto al correo y direcciones de contacto | B-071, B-072 | F-015 (y portada, Seguridad, Términos, Planes) | pruebas unitarias + E2E local con el Worker real y Resend simulado + R2 + correo real en producción | revertir PR | **cerrado** (2026-12-26; factura real con PDF adjunto verificada por el usuario) |
| M3 | Crear facturas por la API pública | B-067 | F-048 | R4 11/11 (la factura creada por la API se lee y se cobra) | revertir PR | **aprobado** (L3, 2026-12-26) |
| M4 | Sección «Seguridad» para todos los roles | B-073 | F-004, F-005 | R1 24/24 (caso nuevo con el super admin), 60 unitarias | revertir PR | **cerrado** (2026-12-28, desplegado) |
| C1a | Correo de facturas y recibos seguro + límites de frecuencia | B-025, B-074 | F-015, F-023, F-048 | 52 pruebas unitarias, prueba SQL de límites, E2E local (contenido inyectado ignorado, 404/403/400, 429), R2 | revertir PR (la tabla de límites puede quedarse) | **cerrado** (2026-12-26: migración en producción y pruebas, despliegue y factura real con PDF) |
| C1b | Permisos en las funciones de escritura | B-052, B-014, B-020 | F-005, F-013…F-025 (F-016 anular/cerrar), F-020, F-026…F-038, F-044 | prueba SQL de la matriz (19 casos), contratos (V03, X03), R1–R4 | migración inversa (restaurar las definiciones de la base) | **cerrado** (2026-12-28: migración en producción y pruebas; app verificada por el usuario) |
| C1c | Correcciones puntuales de seguridad | B-053, B-051, B-057, B-050 | F-004, F-008, F-047, F-049 | prueba SQL `prueba-c1c`, X01/X02, 55 pruebas unitarias, R1, R2, R4 | migración inversa + revertir PR | **cerrado** (2026-12-28: migración en producción y pruebas, Workers desplegados, 0 empresas huérfanas en producción) |
| C1d | Guardas de ruta con la matriz del menú | B-011 | todas las rutas privadas | 60 pruebas unitarias (5 de la guarda), R1–R4 | revertir PR | **cerrado** (2026-12-28: desplegado; CI corregido, ver log) |
| C1 | Seguridad pendiente | B-052 (aal2 en RPC y super admin), B-053, B-051, B-025, B-057, B-011 (guardas en servidor), B-014, B-050 | F-004…F-008, F-044, F-047…F-050 | pruebas por rol y anónimas; IDOR (`idor-checklist`) | migración inversa / revertir PR |
| C2a | Facturas y cobros | B-024, B-032, B-021 (+ API de cobros y reparación de 15 cobros sin asiento) | F-013, F-014, F-021, F-022, F-048 | prueba `prueba-c2a` (reglas, API, reparación), V01/V08/V09, ensayo de migración, R2 19/19, R3 18/18, R4 | migración inversa (restaurar las definiciones; los asientos recreados se pueden borrar por su auditoría) | **cerrado** (2026-12-28: migración en producción y pruebas, despliegue; 15 asientos recreados y 0 cobros sin asiento; tres operaciones comprobadas por el usuario) |
| C2b | Claves foráneas | B-016 | listas de recurrentes, ausencias, préstamos y terminaciones; integridad | prueba `prueba-c2b`, ensayo de migración, R2 19/19, R3 18/18, R4 11/11; recuento de huérfanos en producción (25 filas de ISR/TSS de 5 empresas eliminadas, borradas en la migración) | migración inversa (quitar las claves) | **cerrado** (2026-12-28: migración en producción y pruebas; 25 filas huérfanas borradas, 0 y 0 tras aplicarla; recurrentes visibles) |
| C2c | Cotizaciones y NCF | B-029, B-054 (tope y vencimiento) | F-018, F-009, F-013 | prueba `prueba-c2c` 10/10, V02 y X04 invertidos, R2 19/19, R1 24/24; producción sin secuencias agotadas ni vencidas | migración inversa (definiciones anteriores) y revertir el PR | **cerrado** (2026-12-29: migración en producción y pruebas, despliegue; conversión comprobada por el usuario) |
| C2d | Facturas recurrentes de verdad | B-031 | F-020 | prueba `prueba-c2d` 11/11, V03 invertido, ensayo, R2 19/19 | migración inversa (generador anterior, quitar el cron) | **cerrado** (2026-12-29: migración en producción y pruebas, despliegue; cron presente y 0 plantillas activas) |
| C2 | Facturación y cobros (P1) | B-024, B-032, B-029, B-031, B-020, B-021, B-016 (FK), B-054, B-048 de cobros | F-013…F-025 | contratos actualizados + pruebas SQL y E2E | migración inversa |
| C3 | Gastos, contabilidad y nómina (P2) | B-048, B-012, B-013, B-060 (parte) | F-027, F-032…F-034, F-037 | prueba `prueba-c3` 15/15, W08 invertido, R3 18/18 | migración inversa (definiciones anteriores) y revertir el PR | **cerrado** (2026-12-29: migración en producción y pruebas, despliegue; 3 de 3 empresas con la cuenta 1.1.02.02) |
| C4 | Correcciones pequeñas (decisión del usuario: solo estas) | B-076, B-055, B-078 (nuevo); se marca B-006 (hecho en C1a) | F-013, F-042 | prueba `prueba-c4` 10/10, R4 11/11, R2 19/19, `planes.test.ts` | migración inversa (definición anterior de `crear_factura`, restaurar `susc_insert_admin`, quitar índice y RPC) y revertir el PR | **cerrado** (2026-12-29: migración en producción y pruebas, despliegue; RPC, índice y sin la política antigua: 1, 1, 0) |
| C4b | Cuentas, accesos y resto de P3 | B-059, B-064, B-065, B-017, B-007, B-077 | F-004, F-006, F-008, F-010, F-033, F-034, F-044, F-046 | prueba `prueba-c4b` 10/10, R1, R3 y R4 | migración inversa (claves sin ON DELETE, quitar `usuario_email`, el disparador y la RPC, devolver UPDATE/DELETE) y revertir el PR | **cerrado** (2026-12-29: migración en producción y pruebas, despliegue; comprobación 1, 1, 5, 0) |
| C5a | Dependencias con avisos | B-009, B-010, U-018 | — | `bun audit` 132 → 44 (0 críticos), R1–R4, vitest (+ prueba de xlsx) | revertir el PR (vuelve el `bun.lock` anterior) | **cerrado** (2026-12-30: Worker desplegado; el usuario comprobó sesión, funciones de servidor y exportación a Excel en producción) |
| C5b | Formato y lint bloqueante | Prettier en todo el código; lint y formato bloquean en CI; `no-explicit-any` como aviso hasta C5c | — | build antes y después comparado (solo cambian espacios y nodos de texto JSX equivalentes), `tsc`, vitest, R1 | revertir el PR | **aprobado** (L3, 2026-12-30); falta fusión y `.git-blame-ignore-revs` |
| C5 | Calidad y deuda técnica | Formateo de Prettier y lint bloqueante en CI (desde S1), B-062 (índices), código muerto (`02-architecture.md`), `no-explicit-any`, dependencias con avisos (`seroval`, `xlsx`, `zod`), cobertura de pruebas | — | CI, `bun audit`, medición con conteos reales | revertir PR |
| A1 | Conexión con Academia Ceapsi | B-001 | nuevo contrato de conexión | ensayo con datos sintéticos ejecutado por el usuario | `21-shared-data.md` |

**A1 no se abre** hasta que IngreSaaS y Academia Ceapsi estén migrados por separado y el usuario lo apruebe (`references/shared-data-projects.md`). La fuente de verdad por entidad se decide como ADR al abrirlo.

## Cobertura del inventario
- F-001…F-009 → R1 · F-011…F-025, F-039, F-040 → R2 · F-026…F-038, F-041 → R3 · F-042…F-049 → R4 · F-050, F-051 → S4 · F-006, F-052, F-053, F-054 → S3 (F-006 se verifica en S3; R1 lo usa).
- **F-010** (e-CF) → `13-not-migrated.md` (ADR-004).
- Cada funcionalidad tiene exactamente un slice de réplica; F-006 se asigna a S3.

## Criterios globales de terminado
Además de `references/checklists/slice-done-checklist.md` (todos los puntos, con evidencia):
- Solo datos sintéticos en pruebas, evidencias y repo; los datos reales los maneja el usuario (ADR-012).
- En la fase A, ningún cambio de comportamiento: si algo difiere del contrato, se corrige la réplica o se registra en el backlog, nunca se "mejora" en silencio.
- Cada escritura verificada por la respuesta real del servidor (estado y cuerpo).
- CI verde (tipos, pruebas, build) en la rama del slice.
- Contratos, inventario, `08-migration-plan.md` y `09-migration-log.md` con el mismo estado.
- Aprobación L3 del usuario.

## Estrategia de corte
1. **Antes:** S1–S5 cerrados; ensayo de migración con conteos coincidentes; correos verificados en el dominio propio; aviso a los usuarios con fecha y hora de mantenimiento (hora de baja actividad).
2. **Ventana:** respaldo nuevo de Lovable Cloud (el usuario) → volcado del esquema y diff con la base propia → pausa de escrituras (modo mantenimiento) → carga final → secretos y variables → DNS de `ingresaas.net` y del correo → pruebas de humo por rol → reanudar.
3. **Después:** vigilancia de errores y del cron; Lovable Cloud queda intacto y congelado como vuelta atrás durante el periodo estable (propuesta: 30 días); después, S7 y despublicar.
4. **Vuelta atrás:** apuntar de nuevo el DNS al Worker de Lovable. Solo es limpia en las primeras horas: lo escrito en el sistema nuevo tras el corte no vuelve solo a Lovable Cloud.

## Datos que hacen falta del usuario
| Dato | Para | Estado |
|---|---|---|
| Conteos por tabla y de usuarios / factores TOTP (consulta agregada) | dimensionar S5 y el plan de Supabase | pendiente |
| ¿Lovable Cloud deja leer `auth.users`, `auth.identities`, `auth.mfa_factors` desde su editor SQL? (solo sí/no y conteos) | ADR-012 (U-004) | pendiente |
| Políticas de storage y lista de buckets (estructura) | S2 (U-028) | pendiente |
| Trabajos de pg_cron en vivo (`select jobname, schedule from cron.job`) | S2 (U-005) | pendiente |
| Cuentas de Supabase (proyectos de pruebas y producción), Cloudflare y Resend | S2–S4 | pendiente |
| Control de la zona DNS de `ingresaas.net` | S4, S6 (U-008) | pendiente |
