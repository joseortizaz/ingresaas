// Comprobación externa del corte (S6): ¿qué sistema sirve el dominio y responden sus rutas?
// No inicia sesión ni lee datos: solo peticiones anónimas y códigos HTTP.
//
// Uso: [DESTINO_URL=https://<ref>.supabase.co] node infra/migracion/humo-corte.mjs [https://ingresaas.net]
//   Con DESTINO_URL, comprueba además que la app del dominio usa ese proyecto Supabase (el propio).
const BASE = (process.argv[2] || "https://ingresaas.net").replace(/\/$/, "");
const DESTINO = process.env.DESTINO_URL?.replace(/\/$/, "");
let fallos = 0;
const ver = (ok, txt) => { console.log(`   ${ok ? "ok   " : "FALLO"} ${txt}`); if (!ok) fallos++; };
const pedir = (p, init) => fetch(BASE + p, { redirect: "manual", ...init }).catch((e) => ({ status: `red:${e.cause?.code || e.code || "error"}`, headers: new Headers(), text: async () => "" }));

console.log(`== ${BASE}`);
const raiz = await pedir("/");
const html = typeof raiz.status === "number" ? await raiz.text() : "";
ver(raiz.status === 200 && /<html/i.test(html), `la página principal responde (${raiz.status})`);

// Solo el sistema propio tiene esta ruta (S4): sin firma responde 401 (o 500 si falta su secreto); Lovable da 404.
const wh = await pedir("/api/email/resend-webhook", { method: "POST", headers: { "content-type": "application/json" }, body: "{}" });
const propio = wh.status === 401 || wh.status === 500;
console.log(`   → sirve el dominio: ${propio ? "SISTEMA PROPIO (Cloudflare Worker)" : wh.status === 404 ? "LOVABLE" : `desconocido (${wh.status})`}`);
if (wh.status === 500) console.log("     aviso: /api/email/resend-webhook responde 500: falta RESEND_WEBHOOK_SECRET en el Worker");

const api = await pedir("/api/public/v1/me");
ver(api.status === 401, `API pública sin clave → 401 (${api.status})`);
const hook = await pedir("/api/auth/email-hook", { method: "POST", headers: { "content-type": "application/json" }, body: "{}" });
if (propio) ver(hook.status === 401, `hook de correo de Auth sin firma → 401 (${hook.status}; 500 = falta SEND_EMAIL_HOOK_SECRET)`);
const cola = await pedir("/api/email/queue/process", { method: "POST" });
if (propio) ver(cola.status === 401 || cola.status === 404, `procesador de la cola sin clave → 401 (${cola.status}; 404 = versión anterior a S7)`);
const del = await pedir("/api/public/v1/deliver", { method: "POST" });
if (propio) ver(del.status === 401, `despacho de webhooks sin secreto → 401 (${del.status}; 500 = falta WEBHOOK_DISPATCH_SECRET)`);

if (DESTINO && propio) {
  // la URL del Supabase va incrustada en el JavaScript de la app: se busca en los módulos que enlaza la página
  const rutas = [...new Set([...html.matchAll(/(?:src|href)="(\/assets\/[^"]+\.js)"/g)].map((m) => m[1]))];
  let encontrado = false;
  for (const r of rutas.slice(0, 40)) {
    const js = await (await pedir(r)).text?.() ?? "";
    if (js.includes(DESTINO)) { encontrado = true; break; }
  }
  ver(encontrado, `la app usa el proyecto Supabase de DESTINO_URL (revisados ${Math.min(rutas.length, 40)} módulos)`);
}
const www = await fetch(BASE.replace("://", "://www."), { redirect: "manual" }).catch(() => null);
console.log(`   www: ${www ? `HTTP ${www.status}${www.headers.get("location") ? ` → ${www.headers.get("location")}` : ""}` : "sin respuesta (sin registro DNS)"}`);
console.log(fallos ? `== ${fallos} comprobaciones fallidas` : "== comprobaciones correctas");
process.exitCode = fallos ? 1 : 0;
