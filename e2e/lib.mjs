// Utilidades comunes de las pruebas de extremo a extremo (solo datos sintéticos).
import crypto from "node:crypto";
import { chromium } from "playwright-core";

export const cfg = {
  BASE: (process.env.BASE || "http://127.0.0.1:8788").replace(/\/$/, ""),
  API: (process.env.API || "http://127.0.0.1:55421").replace(/\/$/, ""),
  ANON: process.env.ANON,
  SR: process.env.SR, // clave de servicio: solo para comprobar efectos en la base (entornos sintéticos)
  PW: process.env.FIXTURES_PW,
  MAILPIT: (process.env.MAILPIT || "http://127.0.0.1:55424").replace(/\/$/, ""),
  DOMINIO: "ingresaas-sintetico.test",
};

export function exigir(...vars) {
  const faltan = vars.filter((v) => !cfg[v]);
  if (faltan.length) throw new Error("Faltan variables: " + faltan.join(", "));
}

// Esperas de respuesta que quedan pendientes cuando un caso ya falló no deben tumbar la suite.
process.on("unhandledRejection", () => {});

// ---------- resultados ----------
const resultados = [];
export function registrar(id, contrato, ok, detalle) {
  resultados.push({ id, contrato, ok: !!ok, detalle: String(detalle ?? "") });
  process.stdout.write(ok ? "." : "F");
}
const SOLO = (process.env.SOLO || "")
  .split(",")
  .map((x) => x.trim())
  .filter(Boolean);
export async function caso(id, contrato, fn) {
  if (SOLO.length && !SOLO.some((p) => id.startsWith(p))) return;
  try {
    const r = await fn();
    registrar(id, contrato, r?.ok ?? true, r?.detalle ?? "");
  } catch (e) {
    const linea =
      (e?.stack || "")
        .split("\n")
        .find((l) => /r\d-[a-z-]+\.mjs:\d+/.test(l))
        ?.match(/(r\d-[a-z-]+\.mjs:\d+)/)?.[1] ?? "";
    if (process.env.DIR_FALLOS && ultimaPagina && !ultimaPagina.isClosed())
      await ultimaPagina
        .screenshot({ path: `${process.env.DIR_FALLOS}/${id}.png`, fullPage: true })
        .catch(() => {});
    registrar(
      id,
      contrato,
      false,
      `excepción (${linea}): ` + (e?.message || e).toString().split("\n")[0].slice(0, 200),
    );
  }
}
export function resumen(nombre) {
  const fallos = resultados.filter((r) => !r.ok);
  console.log(
    `\n\n${nombre}: ${resultados.length - fallos.length}/${resultados.length} correctas\n`,
  );
  for (const r of resultados)
    console.log(
      `${r.ok ? "OK   " : "FALLO"} ${r.id.padEnd(9)} ${r.contrato.padEnd(6)} ${r.detalle}`,
    );
  return { resultados, fallos: fallos.length };
}

// ---------- navegador ----------
let browser;
let ultimaPagina = null;
export async function navegador() {
  browser ??= await chromium.launch({ channel: "chrome", headless: true });
  return browser;
}
export async function cerrarNavegador() {
  await browser?.close();
}

/** Contexto que solo deja salir hacia la app y su Supabase; el resto se bloquea y se anota. */
export async function contexto() {
  const b = await navegador();
  const ctx = await b.newContext({
    viewport: { width: 1366, height: 900 },
    locale: "es-DO",
    timezoneId: "America/Santo_Domingo",
  });
  const permitidos = new Set([new URL(cfg.BASE).hostname, new URL(cfg.API).hostname]);
  ctx.bloqueados = new Set();
  ctx.on("page", (p) => {
    ultimaPagina = p;
  });
  await ctx.route("**/*", (r) => {
    const h = new URL(r.request().url()).hostname;
    if (permitidos.has(h)) return r.continue();
    ctx.bloqueados.add(h);
    return r.abort();
  });
  return ctx;
}

export async function ir(page, ruta) {
  await page.goto(cfg.BASE + ruta, { waitUntil: "domcontentloaded", timeout: 30000 });
  await page.waitForLoadState("networkidle", { timeout: 15000 }).catch(() => {});
}

export async function esperarToast(page, texto, ms = 15000) {
  await page.getByText(texto, { exact: false }).first().waitFor({ state: "visible", timeout: ms });
  return true;
}

export async function iniciarSesion(page, email, password = cfg.PW) {
  await ir(page, "/login");
  await page.fill("#email", email);
  await page.fill("#password", password);
  await page.locator('form button[type="submit"]').last().click();
  await page
    .waitForURL((u) => !u.pathname.startsWith("/login"), { timeout: 25000 })
    .catch(() => {});
  await page.waitForLoadState("networkidle", { timeout: 15000 }).catch(() => {});
  await page.waitForTimeout(800);
  return new URL(page.url()).pathname;
}

export const correo = (usuario) => `${usuario}@${cfg.DOMINIO}`;
export const unico = (prefijo) =>
  `${prefijo}.${Date.now().toString(36)}${crypto.randomBytes(2).toString("hex")}@${cfg.DOMINIO}`;

// ---------- base de datos (clave de servicio; solo entornos sintéticos) ----------
export async function db(path, init = {}) {
  const r = await fetch(`${cfg.API}/rest/v1/${path}`, {
    ...init,
    headers: {
      apikey: cfg.SR,
      authorization: `Bearer ${cfg.SR}`,
      "content-type": "application/json",
      ...(init.headers || {}),
    },
  });
  const t = await r.text();
  try {
    return JSON.parse(t);
  } catch {
    return t;
  }
}
export async function adminAuth(path, init = {}) {
  const r = await fetch(`${cfg.API}/auth/v1/admin/${path}`, {
    ...init,
    headers: {
      apikey: cfg.SR,
      authorization: `Bearer ${cfg.SR}`,
      "content-type": "application/json",
      ...(init.headers || {}),
    },
  });
  return r.json();
}
export async function usuarioPorCorreo(email) {
  const r = await adminAuth(`users?per_page=1000`);
  return (r.users || []).find((u) => u.email?.toLowerCase() === email.toLowerCase());
}

// ---------- Mailpit (correo local del stack de Supabase) ----------
export async function ultimoCorreo(para, asuntoContiene, ms = 30000) {
  const t = Date.now();
  while (Date.now() - t < ms) {
    const r = await fetch(`${cfg.MAILPIT}/api/v1/search?query=${encodeURIComponent("to:" + para)}`)
      .then((x) => x.json())
      .catch(() => null);
    const m = (r?.messages || []).find(
      (x) => !asuntoContiene || x.Subject.includes(asuntoContiene),
    );
    if (m) return fetch(`${cfg.MAILPIT}/api/v1/message/${m.ID}`).then((x) => x.json());
    await new Promise((s) => setTimeout(s, 1000));
  }
  return null;
}

// ---------- TOTP (RFC 6238) ----------
function base32(s) {
  const a = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";
  let bits = "";
  for (const c of s.replace(/=+$/, "").toUpperCase())
    bits += a.indexOf(c).toString(2).padStart(5, "0");
  const out = [];
  for (let i = 0; i + 8 <= bits.length; i += 8) out.push(parseInt(bits.slice(i, i + 8), 2));
  return Buffer.from(out);
}
export function totp(secreto, t = Date.now()) {
  const contador = Buffer.alloc(8);
  contador.writeBigUInt64BE(BigInt(Math.floor(t / 1000 / 30)));
  const h = crypto.createHmac("sha1", base32(secreto)).update(contador).digest();
  const o = h[h.length - 1] & 0xf;
  const n = ((h[o] & 0x7f) << 24) | (h[o + 1] << 16) | (h[o + 2] << 8) | h[o + 3];
  return String(n % 1e6).padStart(6, "0");
}
/** Escribe un código en el InputOTP (seis casillas). */
export async function escribirOtp(page, codigo) {
  const primera = page.locator("input[data-input-otp]").first();
  await primera.click();
  await page.keyboard.type(codigo, { delay: 40 });
}
