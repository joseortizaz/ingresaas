# 14 — Plan de pruebas (Capa 3, estrategia)

Estado: borrador para la aprobación L3 (2026-12-21).

## Principios
- **Solo datos sintéticos** (`references/pii-and-sensitive-data.md`): fixtures con prefijo `[SINT]`, dominio `ingresaas-sintetico.test`, contraseñas locales por variable de entorno, nunca en el repo.
- **Los contratos son la especificación.** Cada afirmación [C] o [V] de un contrato tiene al menos una prueba en su slice de réplica (R1–R4, S3, S4).
- **Las escrituras se verifican en la respuesta real del servidor** (estado y cuerpo de PostgREST, RPC o ruta del Worker), no en el aviso de la pantalla.
- En la fase A las pruebas fijan el comportamiento **actual**, incluidos los fallos conocidos (p. ej. B-024 «editar factura falla»): se marcan como `conocido: B-xxx` y se invierten cuando la fase B los corrija.

## Niveles

| Nivel | Herramienta | Qué cubre | Dónde corre |
|---|---|---|---|
| Unitarias | Vitest (22 tests hoy: `dgii`, `format`, `cuotas-api`) | Cálculos y utilidades de `src/lib` (DGII, formatos, PDF, plantillas) | CI y local |
| Base de datos | Scripts SQL de contratos (`supabase/tests/`, a partir de las verificaciones en lote P1–P3 y las pruebas de seguridad del corpus, reescritas sin datos reales) sobre `supabase db reset` + fixtures | RLS por rol y anónimo, RPC, disparadores, ISR/TSS, asientos, aislamiento entre empresas, escritura directa (B-061), funciones cerradas a `anon` (B-018) | CI (Supabase CLI en Docker) y local |
| API | Pruebas HTTP contra la API local/pruebas | API pública v1, server functions, rutas del Worker, correo (cola) | CI y pruebas |
| Extremo a extremo | Playwright en `e2e/` (paquete aparte; R1: `r1-acceso-empresa.mjs`) por rol: administrador, contador, agente, nuevo, super admin | Flujos de cada contrato y guardas de rutas; comparación con las capturas del corpus | local y pruebas |
| Humo de corte | Lista manual por rol, ejecutada por el usuario | Inicio de sesión, factura, cobro, gasto, nómina, correo, cron | producción propia en S6 |

## Matriz por slice
| Slice | Unit | BD | API | E2E | Humo |
|---|---|---|---|---|---|
| S1 | ✔ | ✔ (en CI) | — | — | — |
| S2 | — | ✔ (diff de esquema + P1–P3) | — | — | — |
| S3 | ✔ | — | ✔ (rutas) | ✔ (sesión y guardas) | — |
| S4 | ✔ (plantillas) | ✔ (cola) | ✔ | ✔ (alta, recuperación) | — |
| R1–R4 | según contrato | ✔ | ✔ | ✔ | — |
| S5 | — | conteos (usuario) | — | inicio de sesión real (usuario) | — |
| S6 | — | conteos (usuario) | — | — | ✔ |
| C1–C5 | ✔ | ✔ | ✔ | ✔ | según impacto |

## CI (GitHub Actions)
`bun install --frozen-lockfile` → `tsc --noEmit` → `vitest run --coverage` (umbrales en `vitest.config.ts`: líneas 70 %, sentencias 67 %, ramas 60 %, funciones 60 %, desde C5e) → `vite build` → formato y lint (bloqueantes desde C5b) → `supabase start` + `db reset` + fixtures + pruebas SQL + tipos de la base al día (C5c) + ensayo de migración de datos. Las E2E corren a demanda y antes de cerrar cada slice. El despliegue a pruebas, solo desde `main` y con aprobación.

## Evidencias
Resultados de pruebas sintéticas en el repo o en el PR; capturas y cualquier cosa con apariencia de datos reales, en `.corpus/` (VeraCrypt, ADR-002).
