// Comprueba que una cuenta (la tuya) entra en el proyecto PROPIO con su contraseña de siempre y,
// si tiene 2FA, con el código de su app de autenticación. Pide el correo, la contraseña y el código
// en la terminal (la contraseña no se ve al escribirla). Solo imprime códigos de estado y el nivel
// de la sesión (aal1/aal2); no imprime datos de la cuenta.
//
// Uso: DESTINO_URL=https://<ref>.supabase.co DESTINO_ANON_KEY=… node infra/migracion/probar-acceso.mjs
import readline from "node:readline";
import { fallar } from "./lib.mjs";

const URL_ = process.env.DESTINO_URL?.replace(/\/$/, ""); const ANON = process.env.DESTINO_ANON_KEY;
if (!URL_ || !ANON) fallar("faltan DESTINO_URL y DESTINO_ANON_KEY (clave publicable o anon del proyecto PROPIO).");
if (/lovable/i.test(URL_)) fallar("DESTINO_URL parece de Lovable Cloud: el destino debe ser el proyecto propio.");

const rl = readline.createInterface({ input: process.stdin, output: process.stdout, terminal: process.stdin.isTTY });
let oculto = false;
const escribir = rl._writeToOutput?.bind(rl);
rl._writeToOutput = (t) => { if (!oculto) escribir?.(t); };
const cola = []; const esperando = [];
rl.on("line", (l) => { const r = esperando.shift(); if (r) r(l.trim()); else cola.push(l.trim()); });
function preguntar(texto, ocultar = false) {
  process.stdout.write(texto); oculto = ocultar;
  return new Promise((ok) => {
    const fin = (v) => { oculto = false; if (ocultar) process.stdout.write("\n"); ok(v); };
    if (cola.length) fin(cola.shift()); else esperando.push(fin);
  });
}
// Reintenta ante cortes de red (p. ej. ECONNRESET si la conexión quedó inactiva mientras se escribía el código).
async function post(p, body, tok = ANON) {
  for (let intento = 1; ; intento++) {
    try {
      const r = await fetch(`${URL_}${p}`, { method: "POST", headers: { apikey: ANON, authorization: `Bearer ${tok}`, "content-type": "application/json", connection: "close" }, body: JSON.stringify(body) });
      return { status: r.status, body: await r.json().catch(() => ({})) };
    } catch (e) {
      if (intento >= 3) { console.log(`Error de red: ${e.cause?.code || e.code || "desconocido"}. Revisa la conexión y vuelve a intentarlo.`); return { status: 0, body: {} }; }
      await new Promise((ok) => setTimeout(ok, 1500 * intento));
    }
  }
}
const aal = (tok) => JSON.parse(Buffer.from(tok.split(".")[1], "base64url").toString()).aal;

// Sin process.exit: en Windows, salir con peticiones o la terminal abiertas provoca una aserción de libuv.
async function main() {
  const email = await preguntar("Correo de la cuenta: ");
  const password = await preguntar("Contraseña (no se muestra): ", true);
  const s = await post("/auth/v1/token?grant_type=password", { email, password });
  if (s.status !== 200) { console.log(`Inicio de sesión: HTTP ${s.status} (${s.body.error_code || s.body.error || "error"})`); return 1; }
  console.log(`Inicio de sesión con la contraseña de siempre: OK (sesión ${aal(s.body.access_token)})`);

  const factores = (s.body.user?.factors || []).filter((f) => f.status === "verified" && f.factor_type === "totp");
  if (!factores.length) { console.log("La cuenta no tiene 2FA activada. Comprobación terminada."); return 0; }
  console.log(`La cuenta conserva ${factores.length} factor(es) 2FA verificado(s).`);
  const codigo = await preguntar("Código de 6 dígitos de tu app de autenticación: ");
  const ch = await post(`/auth/v1/factors/${factores[0].id}/challenge`, {}, s.body.access_token);
  const v = await post(`/auth/v1/factors/${factores[0].id}/verify`, { challenge_id: ch.body.id, code: codigo }, s.body.access_token);
  console.log(v.status === 200 ? `2FA: OK (sesión ${aal(v.body.access_token)})` : `2FA: HTTP ${v.status} (${v.body.error_code || "error"})`);
  return v.status === 200 ? 0 : 1;
}
process.exitCode = await main();
rl.close();
