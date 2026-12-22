# 13 — No se migra (Capa 3)

Estado: borrador para la aprobación L3 (2026-12-21). Lo que queda fuera de la réplica, con su motivo. Nada se borra del historial de git.

| Elemento | Tipo | Motivo | Decisión | Qué pasa con ello |
|---|---|---|---|---|
| **F-010** Facturación electrónica e-CF (estado, certificado, secuencias e-NCF, `POST /api/internal/ecf-certificado`) | Funcionalidad | No funciona en producción: sus tablas y funciones nunca se aplicaron (B-007); el certificado y la firma requieren un proyecto propio | ADR-004 (usuario) | El código se conserva fuera del flujo hasta un proyecto e-CF aparte; la UI de e-CF se oculta o queda como está (a decidir en S3 sin cambiar comportamiento: hoy ya falla); la tabla `tenant_certificados_digitales` y el bucket `certificados-digitales` se migran vacíos o como estén |
| Migraciones históricas (`supabase/migrations`, 58) | Código SQL | No reproducen la base viva | ADR-008 | Se archivan en una carpeta histórica; la base parte de una migración única |
| `drizzle/` y `drizzle-orm`/`drizzle-kit` | Código y dependencias | Sin uso en ejecución; duplican definiciones (B-005) | ADR-008 | Se retiran en S2 |
| Rutas `/lovable/email/*`, `@lovable.dev/email-js`, `@lovable.dev/webhooks-js` | Integración | Sustituidas por Resend | ADR-010 | Se retiran en S4 |
| `@lovable.dev/vite-tanstack-config`, `previewAuthStorage.ts` | Construcción / sesión | Dependencias de Lovable | ADR-009 | Se sustituyen en S3 |
| Conexión y transferencia con Academia Ceapsi (rama `feat/webhooks-academia`, `supabase/manual/…academia…`) | Funcionalidad nueva | No funciona en producción; pendiente por decisión del usuario | `21-shared-data.md`, B-001 | Slice A1 tras migrar ambos proyectos, con aprobación |
| Componentes de `components/ui` sin uso (28), `hooks/use-mobile`, `/mfa-challenge`, módulos e-CF sin importar | Código muerto | Sin uso (`02-architecture.md`, auditoría) | Capa 3 (propuesta) | Se mantienen en la réplica (no cambian comportamiento) y se retiran en C5 |
