# 22 — Guía del corte (S6)

Cómo pasar `ingresaas.net` de Lovable al sistema propio (Supabase + Cloudflare Worker + Resend) y cómo volver
atrás. La ejecuta **el usuario**; Claude Code prepara, revisa y diagnostica solo con salidas sin datos
(recuentos, códigos HTTP y SQLSTATE). Decisiones: ADR-009…016; datos: ADR-012 y `infra/migracion/README.md`.

**Supuestos (usuario, 2026-12-24):** el DNS de `ingresaas.net` está en **Cloudflare**; los correos salen por
**Resend** con el dominio `ingresaas.net` (registros en subdominios nuevos, sin tocar `notify.ingresaas.net`,
que sigue delegado a Lovable); **solo el usuario usa la app**, así que la pausa de escrituras consiste en no
usarla durante la ventana.

| Fase | Cuándo | ¿Afecta a producción? |
|---|---|---|
| A. Preparación | Días u horas antes | No: Lovable sigue sirviendo `ingresaas.net` |
| B. Ventana de corte | ~1 h, a una hora sin uso | Sí: carga final y cambio de dominio |
| C. Después del corte | Mismo día y días siguientes | Limpieza del repositorio y vigilancia |
| Vuelta atrás | Si falla algo grave en B o justo después | Devuelve el dominio a Lovable |

Nombres usados: proyecto Supabase **propio de producción** (`<ref>`, el de S5); Worker **`ingresaas-produccion`**.

---

## A. Preparación (sin afectar a producción)

### A1. Resend: dominio de envío
1. En Resend: *Domains → Add domain* → `ingresaas.net` (región más cercana, p. ej. `us-east-1`).
2. Resend muestra los registros (DKIM `resend._domainkey`, y MX + TXT SPF en el subdominio `send`). En Cloudflare,
   *DNS → Records*, créalos **tal cual**, con el proxy **desactivado** (nube gris). No toques el resto de registros.
3. *Verify DNS records* hasta que el dominio esté **Verified**.
4. *API Keys → Create*: nombre `ingresaas-produccion`, permiso **Sending access**, dominio `ingresaas.net`.
   Guárdala para A4 (`RESEND_API_KEY`); Resend no la vuelve a mostrar.
5. (Recomendado) Si `ingresaas.net` no tiene registro DMARC (`_dmarc`), crea uno TXT: `v=DMARC1; p=none;`.

> El webhook de Resend (supresiones) se crea en la ventana (B6): necesita que `ingresaas.net` ya sea el sistema propio.

### A2. Supabase propio de producción: Auth
En el panel del proyecto `<ref>`:
1. *Authentication → URL Configuration*: **Site URL** `https://ingresaas.net`; **Redirect URLs** `https://ingresaas.net/**`
   y, solo hasta el final del corte, `https://ingresaas-produccion.<subdominio>.workers.dev/**` (el de A5).
2. *Authentication → Sign In / Providers*: correo y contraseña activos; los demás, como en Lovable Cloud.
3. *Authentication → Multi-Factor*: **TOTP activado** (sin él, los 4 usuarios con 2FA no podrían entrar).
4. Compara con Lovable Cloud (*More → Users → Auth settings* o equivalente) y deja **igual**: confirmación de
   correo obligatoria, longitud y requisitos de contraseña, protección de contraseñas filtradas, captcha.
   Si el inicio de sesión de `ingresaas.net` muestra hoy un captcha de Cloudflare (Turnstile), avísame antes de
   seguir: habría que configurar `VITE_TURNSTILE_SITE_KEY` y el secreto en Supabase.
5. *Authentication → Rate Limits*: sube "emails sent per hour" a un valor holgado (p. ej. 30). En S4 este
   límite cortó los correos de pruebas.
6. *Authentication → Hooks → Send Email hook*: tipo **HTTPS**, URL `https://ingresaas.net/api/auth/email-hook`,
   **Generate secret**. Guarda el secreto (empieza por `v1,whsec_`) para A4 (`SEND_EMAIL_HOOK_SECRET`).
   Actívalo. Mientras `ingresaas.net` sea Lovable, cualquier correo de Auth de este proyecto fallaría, pero nadie
   lo usa todavía.

**No** crees aún los secretos del vault: con ellos, la base empezaría a llamar a `ingresaas.net` (B4).

### A3. GitHub: entorno `produccion`
*Settings → Environments → New environment* → `produccion`:
- **Deployment protection rules:** *Required reviewers* → tú, si tu plan de GitHub lo ofrece para este repositorio (así ningún despliegue a producción sale sin tu aprobación). Si no aparece, el flujo solo se lanza a mano y desde `main`, y comprueba que el Worker se llame `ingresaas-produccion`.
- **Variables:** `VITE_SUPABASE_URL` = `https://<ref>.supabase.co`; `VITE_SUPABASE_PUBLISHABLE_KEY` = clave
  publicable (anon) de `<ref>`; `VITE_SUPABASE_PROJECT_ID` = `<ref>`; `CF_WORKER_NAME` = `ingresaas-produccion`.
- **Secrets:** `CLOUDFLARE_API_TOKEN` y `CLOUDFLARE_ACCOUNT_ID` (los mismos que en `pruebas` sirven).

### A4. Primer despliegue y secretos del Worker
1. *Actions → Desplegar (Cloudflare propio) → Run workflow* → rama `main`, entorno **`produccion`** → aprueba.
2. En Cloudflare: *Workers & Pages → ingresaas-produccion → Settings → Variables and Secrets*. Crea como
   **Secret** (o con `wrangler secret put <NOMBRE> --name ingresaas-produccion`):

| Nombre | Valor |
|---|---|
| `SUPABASE_URL` | `https://<ref>.supabase.co` |
| `SUPABASE_PUBLISHABLE_KEY` | clave publicable (anon) de `<ref>` |
| `SUPABASE_SERVICE_ROLE_KEY` | clave secreta (service_role) de `<ref>` |
| `WEBHOOK_DISPATCH_SECRET` | una cadena aleatoria nueva (p. ej. `openssl rand -hex 32`); guárdala para B4 |
| `RESEND_API_KEY` | la de A1 |
| `EMAIL_FROM` | `IngreSaaS <noreply@ingresaas.net>` |
| `EMAIL_UNSUBSCRIBE_BASE_URL` | `https://ingresaas.net` |
| `SEND_EMAIL_HOOK_SECRET` | el de A2.6 |

   `RESEND_WEBHOOK_SECRET` se añade en B6. **No** crees `LOVABLE_API_KEY` ni `LOVABLE_SEND_URL`.
   `CERT_ENCRYPTION_KEY` no hace falta (e-CF fuera de la réplica; no hay certificados).
3. Comprobación (desde la carpeta del repositorio):
   ```powershell
   $env:DESTINO_URL = 'https://<ref>.supabase.co'
   node infra\migracion\humo-corte.mjs https://ingresaas-produccion.<subdominio>.workers.dev
   ```
   Debe decir **SISTEMA PROPIO**, que la app usa `<ref>` y todo `ok` salvo el aviso de `RESEND_WEBHOOK_SECRET`.

### A5. Ensayo general con tus datos (S5) en la dirección `workers.dev`
Abre `https://ingresaas-produccion.<subdominio>.workers.dev` e inicia sesión con tu cuenta real (contraseña + 2FA).
Recorre, **sin crear documentos fiscales** (consumen NCF): panel, facturas y una factura con su PDF (logo y firma),
clientes, cobros, gastos, asientos, reportes DGII de un mes pasado, nómina, perfil de empresa y, con la cuenta de
super admin, el panel de empresas. Anota cualquier diferencia con `ingresaas.net`. Lo que cambies aquí se borra
en la carga final (B3).

### A6. Lo que hay que tener anotado antes de la ventana
- En Cloudflare, *DNS → Records*: **captura o anota** los registros de `ingresaas.net` (raíz) y `www` que apuntan a
  Lovable (tipo, nombre, contenido, proxy). Son lo que se restaura si hay que volver atrás. Anota también si
  `www → ingresaas.net` es un registro o una *Redirect Rule* de Cloudflare.
- La última exportación de Lovable fue el 2026-12-24: **Lovable solo permite una cada 24 h**. La ventana debe
  empezar al menos 24 h después de la anterior exportación.
- Rama de salida del código (C1) preparada y con el CI en verde, **sin fusionar**.

---

## B. Ventana de corte (~1 h)

> Lecciones del corte del 2026-12-25: (1) monta `V:` **antes** de abrir Docker Desktop; si se montó después, `wsl --shutdown` y abrir Docker de nuevo. (2) Los secretos del vault deben ser **idénticos** a los del Worker (`email_queue_service_role_key` = `SUPABASE_SERVICE_ROLE_KEY`; `webhook_dispatch_secret` = `WEBHOOK_DISPATCH_SECRET`): si no, `net._http_response` muestra 403 / 401 y los correos se quedan en cola. (3) Si nadie ha usado la app desde la última exportación, puede reutilizarse comprobando los cambios desde esa hora (solo recuentos) en lugar de exportar de nuevo.

> A partir de B1, no uses la app en Lovable. Si algo falla antes de B5, basta con parar: producción no ha cambiado.

| Paso | Qué | Cómo / comprobación |
|---|---|---|
| B1 | Inicio | Anota la hora. Deja de usar `ingresaas.net`. |
| B2 | Exportación final | Lovable: *Export data* → espera el correo → descarga el `.backup` a `V:\migracion\`. Descarga de nuevo `tenant-assets` si cambiaste el logo o la firma. Ejecuta `infra/migracion/conteos.sql` en el editor SQL de Lovable y guarda el resultado. |
| B3 | Carga final | Con `DESTINO_DB_URL`, `DESTINO_URL`, `DESTINO_ANON_KEY` y `DESTINO_SERVICE_ROLE_KEY` de `<ref>`: `cargar.mjs <backup> --vaciar --incluir=api_keys,webhook_endpoints` → `subir-archivos.mjs` → `contar.mjs --comparar=…` (**0 distintas**) → `probar-acceso.mjs` (**aal2**). |
| B4 | Secretos del vault | En el editor SQL de `<ref>` (ver bloque siguiente). Activa la cola de correo y el despacho de webhooks. |
| B5 | Cambio de dominio | Cloudflare, *DNS → Records*: borra los registros de `ingresaas.net` (raíz) que apuntan a Lovable. Después, *Workers & Pages → ingresaas-produccion → Settings → Domains & Routes → Add → Custom domain* → `ingresaas.net`. Si `www` era un registro hacia Lovable, bórralo y añade `www.ingresaas.net` igual (o una *Redirect Rule* `www → ingresaas.net`). Espera a que el certificado esté activo (minutos). |
| B6 | Webhook de Resend | Resend: *Webhooks → Add endpoint* → `https://ingresaas.net/api/email/resend-webhook`, eventos `email.bounced` y `email.complained` (los únicos que procesa). Copia el *signing secret* y créalo en el Worker como `RESEND_WEBHOOK_SECRET`. |
| B7 | Comprobación externa | `node infra\migracion\humo-corte.mjs https://ingresaas.net` (con `DESTINO_URL`): **SISTEMA PROPIO**, proyecto `<ref>` y todo `ok`, sin avisos. |
| B8 | Pruebas de humo | Lista de B8, abajo. |
| B9 | Decisión | Todo bien → fin de la ventana (C). Fallo de acceso o de datos → **vuelta atrás**. Fallo de correo o de cron → se corrige sin volver atrás. |

**B4 — secretos del vault** (en el editor SQL del proyecto `<ref>`; sustituye los valores entre `<…>`):
```sql
select vault.create_secret('https://ingresaas.net/lovable/email/queue/process', 'email_queue_process_url');
select vault.create_secret('<clave secreta service_role de <ref>>', 'email_queue_service_role_key');
select vault.create_secret('https://ingresaas.net/api/public/v1/deliver', 'webhook_dispatch_url');
select vault.create_secret('<el mismo WEBHOOK_DISPATCH_SECRET del Worker>', 'webhook_dispatch_secret');
-- comprobación (solo nombres):
select name from vault.decrypted_secrets order by name;
```
La ruta del procesador conserva el prefijo `/lovable/` del código original; se renombra en S7.

**B8 — pruebas de humo** (con tu cuenta real; sin crear documentos fiscales hasta decidir en B9):
1. `https://ingresaas.net` → inicio de sesión con contraseña y 2FA → panel con tus datos.
2. Una factura existente → PDF con el logo (el PDF nunca incluyó la firma, B-068).
3. Reporte 606 o 607 de un mes pasado → mismo número de registros que en Lovable.
4. Cuenta de super admin → panel con las 3 empresas.
5. *¿Olvidaste tu contraseña?* con tu correo → llega el correo **desde `noreply@ingresaas.net`** y el enlace abre
   `https://ingresaas.net`. No hace falta completar el cambio.
6. Enviar por correo una factura existente a tu propia dirección → llega el resumen de la factura (el original no adjunta el PDF, B-071).
7. En el editor SQL de `<ref>`, tras 2–3 minutos (solo recuentos):
   ```sql
   select j.jobname, d.status, count(*) from cron.job_run_details d join cron.job j using (jobid)
   where d.start_time > now() - interval '10 minutes' group by 1, 2 order by 1;
   select status_code, count(*) from net._http_response where created > now() - interval '10 minutes' group by 1;
   ```
   `despachar-webhooks` en `succeeded` y respuestas `200` (o ninguna si no hubo nada que enviar).

---

## Vuelta atrás

Cuándo: no se puede iniciar sesión, faltan datos o la app falla de forma general. Lovable Cloud no se ha tocado
en ningún momento.
1. Cloudflare: *Workers & Pages → ingresaas-produccion → Domains & Routes*: quita `ingresaas.net` (y `www`).
2. *DNS → Records*: vuelve a crear los registros anotados en A6, idénticos.
3. Comprueba: `node infra\migracion\humo-corte.mjs https://ingresaas.net` → **LOVABLE**.
4. En el proyecto `<ref>`, borra los secretos del vault (`delete from vault.secrets where name in (…)`) para que
   no salga nada desde la base propia.
- Se pierde lo que se haya escrito en el sistema propio después de B5 (por eso B8 evita documentos fiscales).
- Comparte conmigo las salidas y el síntoma; se corrige y se repite la ventana (otra exportación: 24 h después).

---

## C. Después del corte

| Paso | Qué |
|---|---|
| C1 | Fusionar la **rama de salida del código** (que además declara `ingresaas.net` como dominio del Worker en su configuración, para que ningún despliegue posterior lo suelte) (`vite.config.ts` propio sin claves de respaldo ni `@lovable.dev/*`, `infra/` como único proyecto Supabase, `supabase/` y `drizzle/` retirados) y desplegar `produccion` y `pruebas` desde `main`; `humo-corte.mjs` de nuevo. |
| C2 | Quitar la URL `workers.dev` de las *Redirect URLs* de Auth (A2.1). |
| C3 | Super admin: cambiar su contraseña y activar la 2FA (pendiente desde B-049). |
| C4 | Vigilar 48 h: Resend (entregas, rebotes), *Workers → Logs*, `cron.job_run_details`, `email_send_log` (recuentos por estado). |
| C5 | No usar la app desde la dirección de Lovable (`*.lovable.app`): sigue conectada a Lovable Cloud. Lovable queda congelado y sin despublicar hasta S7. |
| C6 | Guardar `V:\migracion\` cifrado; decidir cuánto tiempo conservarlo. |

## D. Copias de seguridad de producción (desde 2026-12-31)

- El proyecto Supabase de producción estaba en una organización del plan Free, **sin copias automáticas**. El 2026-12-31 el usuario lo transfirió a su organización de pago de la misma cuenta (*Project Settings → General → Transfer project*). La transferencia no mueve datos ni cambia la URL, las claves ni las cadenas de conexión: la app, el Worker y `supabase db push` siguen igual, sin corte.
- Desde entonces hay **copia diaria** (*Database → Backups*; plan Pro: 7 días). Point in Time Recovery no está activado (add-on aparte).
- El proyecto de **pruebas** se queda en la organización Free: solo tiene datos sintéticos.
- Pendiente opcional: subir el cómputo de Nano a Micro (sin coste extra en el plan de pago; reinicia la base un par de minutos, fuera del horario de uso).
- Restaurar: *Database → Backups → Restore* sobre la copia del día elegido (sustituye la base entera; los datos posteriores a la copia se pierden). Antes, avisar a los usuarios y anotar la hora.
