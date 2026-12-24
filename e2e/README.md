# e2e/ — Pruebas de extremo a extremo de la réplica

Capa 4, slices R1–R4 (`docs/migration/08-migration-plan.md`). Cada caso verifica una afirmación de un contrato
(`docs/migration/04-behavioral-contracts/`) contra la app real: interfaz con Playwright, respuestas reales del servidor y
efectos en la base. **Solo datos sintéticos** (`@ingresaas-sintetico.test`).

Las suites fijan el comportamiento **actual**, incluidos los fallos conocidos: el detalle de cada caso los marca como
`conocido: B-xxx` y se invierten cuando la fase B los corrija.

Paquete aparte (no toca el `bun.lock` de la app, ADR-014). Requiere Chrome instalado (Playwright usa `channel: "chrome"`).

## Suites
| Suite | Slice | Contratos |
|---|---|---|
| `r1-acceso-empresa.mjs` | R1 | F-001…F-009 |
| `r2-ventas-cobros.mjs` | R2 | F-011…F-025, F-039, F-040 |
| `r3-gastos-nomina.mjs` | R3 | F-026…F-038, F-041 |
| `r4-planes-api.mjs` | R4 | F-042…F-049 (necesita `DISPATCH_SECRET` para F-049) |

Opciones comunes: `SOLO=F013,F016` ejecuta solo los casos que empiezan así; `DIR_FALLOS=<carpeta>` guarda una captura de la
página de cada caso que falla (fuera del repo).

## Uso
```bash
cd e2e && npm install
# entorno local (completo): Supabase de infra/ con Mailpit + fixtures + Worker propio en 127.0.0.1:8788
BASE=http://127.0.0.1:8788 API=http://127.0.0.1:55421 ANON=… SR=… FIXTURES_PW=… MAILPIT=http://127.0.0.1:55424 \
  MODO=completo node r1-acceso-empresa.mjs
# entorno de pruebas (humo: lectura, inicios de sesión y guardas; sin clave de servicio)
BASE=https://ingresaas-pruebas.… API=https://….supabase.co ANON=… FIXTURES_PW=… MODO=humo node r1-acceso-empresa.mjs
```
- `MODO=completo` crea usuarios, empresas, factores TOTP y archivos: usar solo en un entorno que se reinicia
  (`supabase db reset` + fixtures, ver `infra/supabase/tests/run.sh`).
- `SR` (clave de servicio) solo se usa para comprobar efectos en la base de un entorno sintético. Nunca contra producción.
- La contraseña de los usuarios sintéticos (`FIXTURES_PW`) no está en el repo.
- El navegador solo deja salir peticiones hacia `BASE` y `API`; cualquier otro host se bloquea.
