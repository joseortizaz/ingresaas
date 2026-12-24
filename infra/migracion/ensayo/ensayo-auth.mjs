// Ayudante del ensayo de S5 (solo datos sintéticos, Supabase local).
//   preparar  <dir>: crea una cuenta con 2FA TOTP y sube un archivo sintético a tenant-assets;
//                    guarda en <dir>/ensayo.json lo necesario para verificar y deja una copia del archivo
//                    en <dir>/bucket/tenant-assets/<ruta> (como si se hubiera descargado de Lovable).
//   verificar <dir>: tras la carga, comprueba contraseñas, 2FA, el archivo y que el alta de empresas sigue viva.
// Variables: API, ANON, SR, FIXTURES_PW.
import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";

const [modo, dir] = process.argv.slice(2);
const { API, ANON, SR, FIXTURES_PW: PW } = process.env;
if (!modo || !dir || !API || !ANON || !SR || !PW) { console.error("uso: API=… ANON=… SR=… FIXTURES_PW=… node ensayo-auth.mjs preparar|verificar <dir>"); process.exit(1); }
const DOM = "ingresaas-sintetico.test";
const FIXTURES = ["admin.alfa", "contador.alfa", "agente.alfa", "admin.beta", "super.admin"];

function base32(s) {
  const a = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567"; let bits = ""; const out = [];
  for (const c of s.replace(/=+$/, "").toUpperCase()) bits += a.indexOf(c).toString(2).padStart(5, "0");
  for (let i = 0; i + 8 <= bits.length; i += 8) out.push(parseInt(bits.slice(i, i + 8), 2));
  return Buffer.from(out);
}
function totp(secreto, t = Date.now()) {
  const c = Buffer.alloc(8); c.writeBigUInt64BE(BigInt(Math.floor(t / 30000)));
  const h = crypto.createHmac("sha1", base32(secreto)).update(c).digest(); const o = h[h.length - 1] & 0xf;
  return String((((h[o] & 0x7f) << 24) | (h[o + 1] << 16) | (h[o + 2] << 8) | h[o + 3]) % 1e6).padStart(6, "0");
}
const json = async (r) => ({ status: r.status, body: await r.json().catch(() => ({})) });
const post = (p, body, tok = ANON) => fetch(`${API}${p}`, { method: "POST", headers: { apikey: ANON, authorization: `Bearer ${tok}`, "content-type": "application/json" }, body: JSON.stringify(body) }).then(json);
const login = (email) => post("/auth/v1/token?grant_type=password", { email, password: PW });
const restPost = (p, body) => fetch(`${API}/rest/v1/${p}`, { method: "POST", headers: { apikey: SR, authorization: `Bearer ${SR}`, "content-type": "application/json", prefer: "return=minimal" }, body: JSON.stringify(body) });
const rest = (p) => fetch(`${API}/rest/v1/${p}`, { headers: { apikey: SR, authorization: `Bearer ${SR}` } }).then((r) => r.json());
const aal = (tok) => JSON.parse(Buffer.from(tok.split(".")[1], "base64url").toString()).aal;
async function verificarTotp(tok, factorId, secreto) {
  const ch = await post(`/auth/v1/factors/${factorId}/challenge`, {}, tok);
  return post(`/auth/v1/factors/${factorId}/verify`, { challenge_id: ch.body.id, code: totp(secreto) }, tok);
}

if (modo === "preparar") {
  const email = `s5.totp.${Date.now().toString(36)}@${DOM}`;
  const alta = await post("/auth/v1/signup", { email, password: PW, data: { razon_social: "[SINT] Empresa S5", nombre: "[SINT] Admin S5" } });
  if (alta.status !== 200) throw new Error(`alta ${alta.status}`);
  const s = await login(email); const tok = s.body.access_token;
  const f = await post("/auth/v1/factors", { factor_type: "totp", friendly_name: "s5" }, tok);
  const v = await verificarTotp(tok, f.body.id, f.body.totp.secret);
  if (v.status !== 200) throw new Error(`2FA ${v.status}`);
  const [perfil] = await rest(`profiles?select=tenant_id&id=eq.${s.body.user.id}`);
  const ruta = `${perfil.tenant_id}/logo-s5.png`;
  const cuerpo = crypto.randomBytes(2048);
  const up = await fetch(`${API}/storage/v1/object/tenant-assets/${ruta}`, { method: "POST", headers: { apikey: SR, authorization: `Bearer ${SR}`, "content-type": "image/png" }, body: cuerpo });
  if (up.status !== 200) throw new Error(`subida ${up.status}`);
  const copia = path.join(dir, "bucket", "tenant-assets", ...ruta.split("/"));
  fs.mkdirSync(path.dirname(copia), { recursive: true }); fs.writeFileSync(copia, cuerpo);
  // una clave de API y un webhook sintéticos: tablas excluidas por defecto (ADR-012)
  const k = await restPost("api_keys", { tenant_id: perfil.tenant_id, name: "[SINT] Clave S5", key_prefix: "ba_live_s5sint00", key_hash: crypto.randomBytes(32).toString("hex"), created_by: s.body.user.id });
  const w = await restPost("webhook_endpoints", { tenant_id: perfil.tenant_id, url: "https://receptor.ingresaas-sintetico.test/s5", events: ["*"], secret: "whsec_sintetico_s5" });
  if (k.status !== 201 || w.status !== 201) throw new Error(`clave ${k.status} webhook ${w.status}`);
  fs.writeFileSync(path.join(dir, "ensayo.json"), JSON.stringify({ email, factorId: f.body.id, secreto: f.body.totp.secret, ruta, sha: crypto.createHash("sha256").update(cuerpo).digest("hex") }));
  console.log(`   preparado: cuenta con 2FA verificada (aal ${aal(v.body.access_token)}) 1 archivo en tenant-assets, 1 clave de API y 1 webhook`);
}

if (modo === "verificar") {
  const e = JSON.parse(fs.readFileSync(path.join(dir, "ensayo.json"), "utf8")); let fallos = 0;
  const ver = (ok, txt) => { console.log(`   ${ok ? "ok   " : "FALLO"} ${txt}`); if (!ok) fallos++; };
  for (const u of FIXTURES) { const r = await login(`${u}@${DOM}`); ver(r.status === 200, `${u}: inicia sesión con su contraseña de siempre (${r.status})`); }
  const s = await login(e.email);
  ver(s.status === 200 && aal(s.body.access_token) === "aal1", `cuenta con 2FA: contraseña ok (${s.status}), sesión aal1 hasta el segundo factor`);
  const factores = (s.body.user?.factors || []).filter((f) => f.status === "verified");
  ver(factores.length === 1 && factores[0].id === e.factorId, `conserva su factor TOTP verificado (${factores.length})`);
  const v = await verificarTotp(s.body.access_token, e.factorId, e.secreto);
  ver(v.status === 200 && aal(v.body.access_token) === "aal2", `el código de su app de autenticación sigue valiendo → aal2 (${v.status})`);
  const r = await fetch(`${API}/storage/v1/object/tenant-assets/${e.ruta}`, { headers: { apikey: SR, authorization: `Bearer ${SR}` } });
  const sha = crypto.createHash("sha256").update(Buffer.from(await r.arrayBuffer())).digest("hex");
  ver(r.status === 200 && sha === e.sha, `el archivo subido es idéntico al original (${r.status})`);
  const nueva = `s5.nueva.${Date.now().toString(36)}@${DOM}`;
  const alta = await post("/auth/v1/signup", { email: nueva, password: PW, data: { razon_social: "[SINT] Empresa nueva S5", nombre: "[SINT] Nueva" } });
  const u = await rest(`profiles?select=tenant_id&id=eq.${alta.body.id ?? alta.body.user?.id}`);
  ver(alta.status === 200 && u.length === 1 && !!u[0].tenant_id, `tras la carga, un registro nuevo sigue creando su empresa (disparadores activos) (${alta.status})`);
  console.log(fallos ? `== ${fallos} comprobaciones fallidas` : "== todas las comprobaciones correctas");
  process.exit(fallos ? 1 : 0);
}
