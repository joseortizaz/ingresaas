// R1 — Réplica verificada: acceso y empresa (F-001…F-009). Solo datos sintéticos.
// Fija el comportamiento ACTUAL, incluidos los fallos conocidos (marcados "conocido: B-xxx"), que se
// invertirán en la fase B.
//
// Uso:  BASE=… API=… ANON=… SR=… FIXTURES_PW=… [MAILPIT=…] [MODO=completo|humo] node r1-acceso-empresa.mjs
//   completo: entorno local reiniciable (crea usuarios, empresas, factores TOTP, archivos…).
//   humo:     solo lectura + inicios de sesión + guardas (apto para el entorno de pruebas).
import fs from "node:fs";
import {
  cfg,
  exigir,
  caso,
  resumen,
  contexto,
  cerrarNavegador,
  ir,
  esperarToast,
  iniciarSesion,
  correo,
  unico,
  db,
  adminAuth,
  usuarioPorCorreo,
  ultimoCorreo,
  totp,
  escribirOtp,
} from "./lib.mjs";

/** C1d (B-011): ¿muestra la guarda de ruta el aviso de "sin acceso"? */
async function sinAcceso(page) {
  return page
    .getByText("No tienes acceso a esta sección")
    .first()
    .waitFor({ timeout: 15000 })
    .then(() => true)
    .catch(() => false);
}

exigir("BASE", "API", "ANON", "PW");
const MODO = process.env.MODO || "completo";
const COMPLETO = MODO === "completo";
if (COMPLETO) exigir("SR");

// Reglas del menú, copiadas de AppShell (NAV + filtro) para calcular lo esperado por rol.
const NAV = [
  ["Super Admin", ["super_admin"]],
  ["Suscripciones", ["super_admin"]],
  ["Dashboard", null],
  ["Facturas", ["administrador", "agente_facturacion", "contador"]],
  ["Cotizaciones", ["administrador", "agente_facturacion", "contador"]],
  ["Conduces", ["administrador", "agente_facturacion", "contador"]],
  ["Facturas Recurrentes", ["administrador", "agente_facturacion"]],
  ["Cobros", ["administrador", "agente_facturacion"]],
  ["Cuentas por Cobrar", ["administrador", "contador"]],
  ["Clientes", ["administrador", "agente_facturacion", "contador"]],
  ["Productos", ["administrador", "agente_facturacion", "contador"]],
  ["Proveedores", ["administrador", "contador"]],
  ["Gastos", ["administrador", "contador"]],
  ["Catálogo de Cuentas", ["administrador", "contador"]],
  ["Asientos", ["administrador", "contador"]],
  ["Nómina", ["administrador", "contador"]],
  ["Reportes DGII", null],
  ["Ingresos y Gastos", ["administrador"]],
  ["Configuración Fiscal", ["administrador"]],
  ["API & Webhooks", ["administrador"]],
  ["Perfil de Empresa", ["administrador", "contador", "agente_facturacion"]],
  ["Auditoría", ["administrador"]],
  ["Planes", ["administrador"]],
  ["Mi Suscripción", ["administrador"]],
  ["Seguridad", ["super_admin", "administrador", "contador", "agente_facturacion"]],
];
const menuEsperado = (roles) =>
  roles.includes("super_admin")
    ? NAV.filter(([, r]) => r?.includes("super_admin")).map(([l]) => l)
    : NAV.filter(([, r]) => !r || r.some((x) => roles.includes(x))).map(([l]) => l);

const USUARIOS = [
  ["admin.alfa", "/dashboard"],
  ["contador.alfa", "/dashboard"],
  ["agente.alfa", "/dashboard"],
  ["admin.beta", "/dashboard"],
  ["super.admin", "/superadmin"],
];

// ============================== F-002 inicio de sesión ==============================
for (const [u, destino] of USUARIOS) {
  await caso(`F002-${u}`, "F-002", async () => {
    const ctx = await contexto();
    const page = await ctx.newPage();
    let final = await iniciarSesion(page, correo(u));
    // El super admin llega primero a /dashboard y la página lo redirige a /superadmin al cargar sus roles (F-039).
    if (final !== destino) {
      await page.waitForURL((x) => x.pathname === destino, { timeout: 10000 }).catch(() => {});
      final = new URL(page.url()).pathname;
    }
    await ctx.close();
    return { ok: final === destino, detalle: `${u} → ${final} (esperado ${destino})` };
  });
}
await caso("F002-error", "F-002", async () => {
  const ctx = await contexto();
  const page = await ctx.newPage();
  await ir(page, "/login");
  await page.fill("#email", correo("admin.alfa"));
  await page.fill("#password", "contraseña-incorrecta");
  const resp = page.waitForResponse((r) => r.url().includes("/auth/v1/token"));
  await page.locator('form button[type="submit"]').last().click();
  const r = await resp;
  const toast = await esperarToast(page, "Invalid login credentials").catch(() => false);
  await ctx.close();
  return {
    ok: r.status() === 400 && toast && true,
    detalle: `token → HTTP ${r.status()}; aviso "Invalid login credentials": ${toast}`,
  };
});

// ============================== F-006 sesión y guardas ==============================
await caso("F006-anon", "F-006", async () => {
  const ctx = await contexto();
  const page = await ctx.newPage();
  const out = [];
  for (const r of ["/dashboard", "/facturas", "/perfil-empresa", "/configuracion", "/superadmin"]) {
    await ir(page, r);
    await page.waitForTimeout(700);
    out.push(`${r}→${new URL(page.url()).pathname}`);
  }
  await ctx.close();
  return { ok: out.every((x) => x.endsWith("→/login")), detalle: out.join(" ") };
});
for (const [u] of USUARIOS) {
  await caso(`F006-menu-${u}`, "F-006", async () => {
    const ctx = await contexto();
    const page = await ctx.newPage();
    await iniciarSesion(page, correo(u));
    // El menú se dibuja cuando useAuth termina de leer perfil y roles: esperar a que aparezca y se estabilice.
    await page.getByText("Cerrar sesión").first().waitFor({ timeout: 15000 });
    let previo = -1;
    for (let i = 0; i < 20; i++) {
      const n = await page.locator("nav a, aside a").count();
      if (n > 1 && n === previo) break;
      previo = n;
      await page.waitForTimeout(500);
    }
    const visibles = await page.locator("nav a, aside a").allInnerTexts();
    // Algunos enlaces llevan un contador (p. ej. solicitudes pendientes): se compara solo la etiqueta.
    const textos = new Set(
      visibles
        .map((t) =>
          t
            .split("\n")[0]
            .trim()
            .replace(/\s*\d+$/, ""),
        )
        .filter(Boolean),
    );
    let roles;
    if (cfg.SR) {
      const usr = await usuarioPorCorreo(correo(u));
      roles = (await db(`user_roles?select=role&user_id=eq.${usr.id}`)).map((x) => x.role);
    } else
      roles = {
        "admin.alfa": ["administrador"],
        "contador.alfa": ["contador"],
        "agente.alfa": ["agente_facturacion"],
        "admin.beta": ["administrador"],
        "super.admin": ["super_admin"],
      }[u];
    const esperado = menuEsperado(roles);
    const faltan = esperado.filter((l) => !textos.has(l));
    const sobran = NAV.map(([l]) => l).filter((l) => textos.has(l) && !esperado.includes(l));
    await ctx.close();
    return {
      ok: !faltan.length && !sobran.length,
      detalle: `roles ${roles.join(",")}; ${esperado.length} enlaces${faltan.length ? "; faltan " + faltan.join("|") : ""}${sobran.length ? "; sobran " + sobran.join("|") : ""}`,
    };
  });
}
await caso("F006-salir", "F-006", async () => {
  const ctx = await contexto();
  const page = await ctx.newPage();
  await iniciarSesion(page, correo("contador.alfa"));
  await page.getByText("Cerrar sesión").first().click();
  await page
    .waitForURL((u) => !u.pathname.startsWith("/dashboard"), { timeout: 15000 })
    .catch(() => {});
  await page.waitForTimeout(800);
  const final = new URL(page.url()).pathname;
  await ir(page, "/dashboard");
  await page.waitForTimeout(700);
  const tras = new URL(page.url()).pathname;
  await ctx.close();
  return {
    ok: final === "/" && tras === "/login",
    detalle: `cerrar sesión → ${final}; luego /dashboard → ${tras}`,
  };
});

// ============================== F-009 configuración fiscal (lectura) ==============================
await caso("F009-solo-admin", "F-009", async () => {
  const ctx = await contexto();
  const page = await ctx.newPage();
  await iniciarSesion(page, correo("contador.alfa"));
  await ir(page, "/configuracion");
  const aviso = await sinAcceso(page);
  await ctx.close();
  return {
    ok: aviso,
    detalle: `contador en /configuracion → "No tienes acceso a esta sección" ${aviso} (guarda de ruta, C1d)`,
  };
});

// ============================== F-007 perfil (lectura) ==============================
await caso("F007-contador-lectura", "F-007", async () => {
  const ctx = await contexto();
  const page = await ctx.newPage();
  await iniciarSesion(page, correo("contador.alfa"));
  await ir(page, "/perfil-empresa");
  await page.getByText("Información fiscal").first().waitFor({ timeout: 15000 });
  const inputs = page.locator("form input, input[type=text]");
  const n = await inputs.count();
  let deshabilitados = 0;
  for (let i = 0; i < n; i++) if (await inputs.nth(i).isDisabled()) deshabilitados++;
  const guardar = page.getByRole("button", { name: "Guardar" });
  const g = (await guardar.count()) ? await guardar.first().isDisabled() : true;
  await ctx.close();
  return {
    ok: n > 0 && deshabilitados === n && g,
    detalle: `campos ${n}, deshabilitados ${deshabilitados}; Guardar deshabilitado/ausente: ${g}`,
  };
});

if (COMPLETO) {
  // ============================== F-001 alta de empresa ==============================
  await caso("F001-alta", "F-001", async () => {
    const email = unico("r1.alta");
    const ctx = await contexto();
    const page = await ctx.newPage();
    await ir(page, "/signup");
    await page.fill("#razon-social", "[SINT] Alta R1 SRL");
    await page.fill("#nombre", "[SINT] Persona R1");
    await page.fill("#email", email);
    await page.fill("#password", cfg.PW);
    await page.locator('form button[type="submit"]').last().click();
    const toast = await esperarToast(page, "Empresa creada. Bienvenido.").catch(() => false);
    await page.waitForURL((u) => u.pathname === "/dashboard", { timeout: 20000 }).catch(() => {});
    const destino = new URL(page.url()).pathname;
    await ctx.close();
    const usr = await usuarioPorCorreo(email);
    const [perfil] = await db(`profiles?select=tenant_id&id=eq.${usr.id}`);
    const t = perfil.tenant_id;
    const [ten] = await db(`tenants?select=razon_social,origen&id=eq.${t}`);
    const roles = (await db(`user_roles?select=role&user_id=eq.${usr.id}&tenant_id=eq.${t}`)).map(
      (x) => x.role,
    );
    const logs = await db(`logs_auditoria?select=accion&tenant_id=eq.${t}`);
    const cuentas = await db(`cuentas_contables?select=id&tenant_id=eq.${t}`);
    const ncf = (await db(`ncf_secuencias?select=tipo&tenant_id=eq.${t}&order=tipo`))
      .map((x) => x.tipo)
      .join(",");
    const tss = await db(`tss_tasas?select=id&tenant_id=eq.${t}`);
    const isr = await db(`isr_escalas?select=anio&tenant_id=eq.${t}`);
    const isrPorAnio = isr.reduce((a, x) => ((a[x.anio] = (a[x.anio] || 0) + 1), a), {});
    const sus = await db(`suscripciones?select=id&tenant_id=eq.${t}`);
    const ok =
      toast &&
      destino === "/dashboard" &&
      ten.razon_social === "[SINT] Alta R1 SRL" &&
      ten.origen === "autoregistro" &&
      roles.join() === "administrador" &&
      logs.some((l) => l.accion === "registro_empresa") &&
      cuentas.length === 36 /* C3: + 1.1.02.02 */ &&
      ncf === "B01,B02,B04,B15" &&
      tss.length === 1 &&
      isrPorAnio[2026] === 4 &&
      isrPorAnio[2027] === 5 &&
      sus.length === 0;
    return {
      ok,
      detalle: `aviso ${toast}, ${destino}; empresa "${ten.razon_social}" (${ten.origen}); rol ${roles}; registro_empresa ${logs.length}; cuentas ${cuentas.length}; NCF ${ncf}; TSS ${tss.length}; ISR ${JSON.stringify(isrPorAnio)}; suscripciones ${sus.length}`,
    };
  });
  await caso("F001-sin-razon", "F-001", async () => {
    // En la UI la razón social es obligatoria (atributo required); "Mi Empresa" sale cuando la cuenta se crea
    // sin esos metadatos (API, o "Agregar miembro" de F-008 → empresa huérfana B-050).
    const ctx = await contexto();
    const page = await ctx.newPage();
    await ir(page, "/signup");
    const requerido = await page.locator("#razon-social").evaluate((e) => e.required);
    await ctx.close();
    const email = unico("r1.mi");
    const r = await fetch(`${cfg.API}/auth/v1/signup`, {
      method: "POST",
      headers: { apikey: cfg.ANON, "content-type": "application/json" },
      body: JSON.stringify({ email, password: cfg.PW }),
    });
    const usr = await usuarioPorCorreo(email);
    const [p] = await db(`profiles?select=tenant_id&id=eq.${usr.id}`);
    const [t] = await db(`tenants?select=razon_social&id=eq.${p.tenant_id}`);
    return {
      ok: requerido && r.status === 200 && t.razon_social === "Mi Empresa",
      detalle: `razón social obligatoria en la UI ${requerido}; alta sin metadatos → HTTP ${r.status}, empresa "${t.razon_social}"`,
    };
  });

  // ============================== F-003 recuperar contraseña ==============================
  await caso("F003-recuperar", "F-003", async () => {
    const email = unico("r1.rec");
    const nueva = "Nueva-" + cfg.PW;
    // usuario propio para no tocar las contraseñas de los fixtures
    await fetch(`${cfg.API}/auth/v1/signup`, {
      method: "POST",
      headers: { apikey: cfg.ANON, "content-type": "application/json" },
      body: JSON.stringify({ email, password: cfg.PW }),
    });
    const ctx = await contexto();
    const page = await ctx.newPage();
    await ir(page, "/login");
    await page.getByText("¿Olvidaste tu contraseña?").click();
    await page.fill("#forgot-email", email);
    await page.getByRole("button", { name: "Enviar enlace" }).click();
    const msg = await ultimoCorreo(email, "");
    const enlace =
      msg &&
      (msg.HTML || msg.Text)
        .match(/https?:\/\/[^"'\s<>]+\/auth\/v1\/verify[^"'\s<>]+/)?.[0]
        ?.replace(/&amp;/g, "&");
    if (!enlace) {
      await ctx.close();
      return { ok: false, detalle: "sin correo o sin enlace de recuperación" };
    }
    await page.goto(enlace, { waitUntil: "domcontentloaded" });
    await page
      .waitForURL((u) => u.pathname === "/reset-password", { timeout: 20000 })
      .catch(() => {});
    const enReset = new URL(page.url()).pathname === "/reset-password";
    await page.fill("#pwd", "corta");
    await page.fill("#pwd2", "corta");
    await page.locator('form button[type="submit"]').last().click();
    const v1 = await esperarToast(page, "La contraseña debe tener al menos 8 caracteres").catch(
      () => false,
    );
    await page.fill("#pwd", nueva);
    await page.fill("#pwd2", nueva + "x");
    await page.locator('form button[type="submit"]').last().click();
    const v2 = await esperarToast(page, "Las contraseñas no coinciden").catch(() => false);
    await page.fill("#pwd2", nueva);
    await page.locator('form button[type="submit"]').last().click();
    const v3 = await esperarToast(page, "Contraseña actualizada").catch(() => false);
    await page.waitForURL((u) => u.pathname === "/login", { timeout: 15000 }).catch(() => {});
    const aLogin = new URL(page.url()).pathname === "/login";
    await ctx.close();
    const login = await fetch(`${cfg.API}/auth/v1/token?grant_type=password`, {
      method: "POST",
      headers: { apikey: cfg.ANON, "content-type": "application/json" },
      body: JSON.stringify({ email, password: nueva }),
    });
    return {
      ok: enReset && v1 && v2 && v3 && aLogin && login.status === 200,
      detalle: `correo con enlace; /reset-password ${enReset}; <8 ${v1}; no coinciden ${v2}; actualizada ${v3}; → /login ${aLogin}; entra con la nueva → HTTP ${login.status}`,
    };
  });

  // ============================== F-004 cambio obligatorio ==============================
  await caso("F004-obligatorio", "F-004", async () => {
    const ctx = await contexto();
    const page = await ctx.newPage();
    await iniciarSesion(page, correo("nuevo.alfa"));
    await page.waitForTimeout(1000);
    const entrada = new URL(page.url()).pathname;
    await ir(page, "/facturas");
    await page.waitForTimeout(1000);
    const forzado = new URL(page.url()).pathname;
    await page.fill("#pwd", "corta");
    await page.fill("#pwd2", "corta");
    await page.locator('form button[type="submit"]').last().click();
    const v1 = await esperarToast(page, "La contraseña debe tener al menos 8 caracteres").catch(
      () => false,
    );
    await page.fill("#pwd", "Otra-" + cfg.PW);
    await page.fill("#pwd2", "Distinta-" + cfg.PW);
    await page.locator('form button[type="submit"]').last().click();
    const v2 = await esperarToast(page, "Las contraseñas no coinciden").catch(() => false);
    await page.fill("#pwd2", "Otra-" + cfg.PW);
    // C4b (B-065): sin recarga completa; el aviso "Contraseña actualizada" se ve al llegar al panel.
    // C1c (B-051): el cambio lo hace una función de servidor (cambia la contraseña y quita el indicador a la vez)
    const ru = page.waitForResponse(
      (r) => r.url().includes("_serverFn") && r.request().method() === "POST",
    );
    await page.locator('form button[type="submit"]').last().click();
    const upd = await ru;
    const aviso = await esperarToast(page, "Contraseña actualizada").catch(() => false);
    await page.waitForURL((u) => u.pathname === "/dashboard", { timeout: 20000 }).catch(() => {});
    const v3 = upd.status() === 200 && aviso && new URL(page.url()).pathname === "/dashboard";
    await page.waitForTimeout(1000);
    await ir(page, "/facturas");
    await page.waitForTimeout(800);
    const libre = new URL(page.url()).pathname;
    await ctx.close();
    const usr = await usuarioPorCorreo(correo("nuevo.alfa"));
    const [p] = await db(`profiles?select=debe_cambiar_password&id=eq.${usr.id}`);
    const nueva = await fetch(`${cfg.API}/auth/v1/token?grant_type=password`, {
      method: "POST",
      headers: { apikey: cfg.ANON, "content-type": "application/json" },
      body: JSON.stringify({ email: correo("nuevo.alfa"), password: "Otra-" + cfg.PW }),
    });
    return {
      ok:
        forzado === "/cambiar-password" &&
        v1 &&
        v2 &&
        v3 &&
        libre === "/facturas" &&
        p.debe_cambiar_password === false &&
        nueva.status === 200,
      detalle: `entrada ${entrada}; /facturas → ${forzado}; <8 ${v1}; no coinciden ${v2}; función de servidor 200, aviso visible y → /dashboard ${v3}; después /facturas → ${libre}; indicador ${p.debe_cambiar_password}; la contraseña nueva vale ${nueva.status}`,
    };
  });

  // ============================== F-005 verificación en dos pasos ==============================
  await caso("F005-totp", "F-005", async () => {
    const email = unico("r1.mfa");
    await fetch(`${cfg.API}/auth/v1/signup`, {
      method: "POST",
      headers: { apikey: cfg.ANON, "content-type": "application/json" },
      body: JSON.stringify({
        email,
        password: cfg.PW,
        data: { razon_social: "[SINT] MFA R1", nombre: "[SINT] MFA" },
      }),
    });
    const ctx = await contexto();
    const page = await ctx.newPage();
    await iniciarSesion(page, email);
    await ir(page, "/mfa");
    await page.getByRole("button", { name: /Activar verificación en dos pasos/ }).click();
    await page.getByText("Clave manual", { exact: true }).waitFor({ timeout: 15000 });
    const secreto = (await page.locator("code").first().innerText()).trim().replace(/\s/g, "");
    await escribirOtp(page, totp(secreto));
    const act = await esperarToast(page, "Verificación en dos pasos activada").catch(() => false);
    const usr = await usuarioPorCorreo(email);
    const lista = await adminAuth(`users/${usr.id}/factors`);
    const factores = (Array.isArray(lista) ? lista : lista.factors || []).filter(
      (f) => f.status === "verified",
    ).length;
    await page.getByText("Cerrar sesión").first().click();
    await page.waitForTimeout(1500);
    // nuevo inicio de sesión: pide el código; uno incorrecto se rechaza, el correcto entra
    await ir(page, "/login");
    await page.fill("#email", email);
    await page.fill("#password", cfg.PW);
    await page.locator('form button[type="submit"]').last().click();
    const pide = await page
      .getByText("Verificación en dos pasos")
      .first()
      .waitFor({ timeout: 15000 })
      .then(() => true)
      .catch(() => false);
    // El InputOTP verifica solo al completar los 6 dígitos (onComplete).
    await escribirOtp(page, "000000");
    const malo = await esperarToast(page, "Código incorrecto. Inténtalo de nuevo.").catch(
      () => false,
    );
    await page.waitForTimeout(31000 - (Date.now() % 30000)); // ventana nueva para no reutilizar el código
    await page.locator("input[data-input-otp]").first().fill("");
    await escribirOtp(page, totp(secreto));
    const bien = await esperarToast(page, "Bienvenido").catch(() => false);
    await page.waitForURL((u) => u.pathname === "/dashboard", { timeout: 15000 }).catch(() => {});
    const dentro = new URL(page.url()).pathname === "/dashboard";
    await ir(page, "/mfa");
    page.once("dialog", (d) => d.accept());
    await page.getByRole("button", { name: /Desactivar/ }).click();
    const des = await esperarToast(page, "Verificación en dos pasos desactivada").catch(
      () => false,
    );
    await ctx.close();
    return {
      ok: act && factores === 1 && pide && malo && bien && dentro && des,
      detalle: `activada ${act} (factores verificados ${factores}); pide código ${pide}; código malo rechazado ${malo}; correcto ${bien} → dashboard ${dentro}; desactivada ${des}`,
    };
  });

  // ============================== F-007 perfil de empresa (edición, logo) ==============================
  await caso("F007-editar-logo", "F-007", async () => {
    const ctx = await contexto();
    const page = await ctx.newPage();
    await iniciarSesion(page, correo("admin.alfa"));
    await ir(page, "/perfil-empresa");
    await page.getByText("Información fiscal").first().waitFor({ timeout: 15000 });
    const campo = page.getByLabel(/Nombre comercial/i).first();
    const nuevo = "[SINT] Alfa Comercial R1";
    await campo.fill(nuevo);
    const resp = page.waitForResponse(
      (r) => r.url().includes("/rest/v1/tenants") && r.request().method() === "PATCH",
    );
    await page.getByRole("button", { name: "Guardar" }).first().click();
    const r = await resp;
    const toast = await esperarToast(page, "Datos guardados").catch(() => false);
    const usr = await usuarioPorCorreo(correo("admin.alfa"));
    const [p] = await db(`profiles?select=tenant_id&id=eq.${usr.id}`);
    const [t] = await db(`tenants?select=nombre_comercial,logo_url&id=eq.${p.tenant_id}`);
    // logo: PNG de 1×1 generado en memoria
    const png = Buffer.from(
      "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==",
      "base64",
    );
    fs.writeFileSync("logo-r1.png", png);
    const sub = page
      .waitForResponse((x) => x.url().includes("/storage/v1/object/tenant-assets"), {
        timeout: 20000,
      })
      .catch(() => null);
    await page.locator('input[type="file"]').first().setInputFiles("logo-r1.png");
    const rs = await sub;
    const tl = await esperarToast(page, "Logo actualizada").catch(() => false);
    const [t2] = await db(`tenants?select=logo_url&id=eq.${p.tenant_id}`);
    fs.unlinkSync("logo-r1.png");
    await ctx.close();
    return {
      ok:
        r.status() < 300 &&
        toast &&
        t.nombre_comercial === nuevo &&
        rs?.status() < 300 &&
        tl &&
        !!t2.logo_url &&
        t2.logo_url.startsWith(p.tenant_id),
      detalle: `PATCH tenants → ${r.status()}; "Datos guardados" ${toast}; en base "${t.nombre_comercial}"; subida → ${rs?.status()}; "Logo actualizada" ${tl}; logo_url en la carpeta de la empresa ${!!t2.logo_url && t2.logo_url.startsWith(p.tenant_id)}`,
    };
  });

  // ============================== F-008 gestión del equipo ==============================
  await caso("F008-equipo", "F-008", async () => {
    const nuevo = unico("r1.miembro");
    const ctx = await contexto();
    const page = await ctx.newPage();
    await iniciarSesion(page, correo("admin.alfa"));
    await ir(page, "/perfil-empresa");
    await page.getByRole("tab", { name: "Equipo" }).click();
    await page.getByText("Agregar miembro").first().waitFor();
    const huerfanasAntes = (await db(`tenants?select=id&razon_social=eq.Mi%20Empresa`)).length;
    const form = page.locator("form").filter({ hasText: "Crear usuario" });
    await form.locator("input").nth(0).fill("[SINT] Miembro R1");
    await form.locator("input").nth(1).fill(nuevo);
    await form.getByRole("button", { name: "Generar" }).click();
    const resp = page.waitForResponse(
      (r) => r.url().includes("_serverFn") && r.request().method() === "POST",
    );
    await form.getByRole("button", { name: "Crear usuario" }).click();
    const r = await resp;
    const t1 = await esperarToast(
      page,
      "Miembro creado. Comparte la contraseña provisional.",
    ).catch(() => false);
    const usr = await usuarioPorCorreo(nuevo);
    const admin = await usuarioPorCorreo(correo("admin.alfa"));
    const [pa] = await db(`profiles?select=tenant_id&id=eq.${admin.id}`);
    const [pm] = await db(`profiles?select=tenant_id,debe_cambiar_password&id=eq.${usr.id}`);
    const rolesM = await db(`user_roles?select=role,tenant_id&user_id=eq.${usr.id}`);
    const huerfanasDespues = (await db(`tenants?select=id&razon_social=eq.Mi%20Empresa`)).length;
    // correo existente → rechazo (ADR-006)
    await form.locator("input").nth(0).fill("[SINT] Intento");
    await form.locator("input").nth(1).fill(correo("contador.alfa"));
    await form.getByRole("button", { name: "Generar" }).click();
    await form.getByRole("button", { name: "Crear usuario" }).click();
    const t2 = await esperarToast(page, "Ese correo ya tiene una cuenta en IngreSaaS").catch(
      () => false,
    );
    // cambiar rol, restablecer contraseña, quitar acceso (fila del miembro)
    await page.reload({ waitUntil: "domcontentloaded" });
    await page.getByRole("tab", { name: "Equipo" }).click();
    const fila = page.locator("div.flex.flex-wrap").filter({ hasText: nuevo }).first();
    await fila.waitFor({ timeout: 15000 });
    await fila.getByRole("combobox").click();
    await page.getByRole("option", { name: "Contador" }).click();
    const t3 = await esperarToast(page, "Rol actualizado").catch(() => false);
    const rolNuevo = (
      await db(`user_roles?select=role&user_id=eq.${usr.id}&tenant_id=eq.${pa.tenant_id}`)
    )
      .map((x) => x.role)
      .join();
    page.on("dialog", (d) => d.accept());
    await fila.locator('button[title="Restablecer contraseña provisional"]').click();
    const t4 = await esperarToast(page, "Contraseña provisional restablecida").catch(() => false);
    await fila.locator("button").last().click();
    const t5 = await esperarToast(page, "Acceso revocado").catch(() => false);
    await page.waitForTimeout(1500);
    const sigue = await usuarioPorCorreo(nuevo);
    const perfilTras = await db(`profiles?select=id&id=eq.${usr.id}`);
    const rolesTras = await db(`user_roles?select=role&user_id=eq.${usr.id}`);
    await ctx.close();
    // Rol por defecto del formulario: Agente de Facturación. Al quitar el acceso se borran perfil, roles y la cuenta de
    // Auth: desde C1c no hay empresa huérfana ni su registro de auditoría, que antes bloqueaba el borrado (B-064).
    const ok =
      r.status() === 200 &&
      t1 &&
      pm.tenant_id === pa.tenant_id &&
      pm.debe_cambiar_password === true &&
      rolesM.length === 1 &&
      rolesM[0].role === "agente_facturacion" &&
      huerfanasDespues === huerfanasAntes &&
      t2 &&
      t3 &&
      rolNuevo === "contador" &&
      t4 &&
      t5 &&
      perfilTras.length === 0 &&
      rolesTras.length === 0 &&
      !sigue;
    return {
      ok,
      detalle: `alta → ${r.status()} ${t1}; empresa = la del admin ${pm.tenant_id === pa.tenant_id}; debe_cambiar ${pm.debe_cambiar_password}; rol inicial ${JSON.stringify(rolesM.map((x) => x.role))}; empresas "Mi Empresa" ${huerfanasAntes}→${huerfanasDespues} (B-050 corregido en C1c: ninguna nueva); correo existente rechazado ${t2}; rol → ${rolNuevo} ${t3}; contraseña restablecida ${t4}; acceso revocado ${t5}; perfil y roles borrados ${perfilTras.length === 0 && rolesTras.length === 0}; la cuenta se borra ${!sigue} (sin empresa huérfana ya no la bloquea la auditoría: B-064 resuelto para miembros, C1c)`,
    };
  });

  // ============================== F-009 configuración fiscal (edición) ==============================
  await caso("F009-editar", "F-009", async () => {
    const ctx = await contexto();
    const page = await ctx.newPage();
    await iniciarSesion(page, correo("admin.alfa"));
    await ir(page, "/configuracion");
    await page.fill("#cfg-rnc", "123");
    await page.getByRole("button", { name: "Guardar cambios" }).first().click();
    const v1 = await esperarToast(page, "RNC inválido").catch(() => false);
    await page.fill("#cfg-rnc", "131000001");
    await page.fill("#cfg-itbis-principal", "17");
    const resp = page.waitForResponse(
      (r) => r.url().includes("/rest/v1/tenants") && r.request().method() === "PATCH",
    );
    await page.getByRole("button", { name: "Guardar cambios" }).first().click();
    const r = await resp;
    const v2 = await esperarToast(page, "Configuración guardada").catch(() => false);
    const admin = await usuarioPorCorreo(correo("admin.alfa"));
    const [p] = await db(`profiles?select=tenant_id&id=eq.${admin.id}`);
    const [t] = await db(`tenants?select=rnc,itbis_tasa_principal&id=eq.${p.tenant_id}`);
    // secuencia NCF: tope de B02 (se guarda al salir del campo)
    const tarjeta = page
      .locator("div.rounded-md.border")
      .filter({ has: page.locator("div.font-semibold", { hasText: /^B02$/ }) })
      .first();
    const hasta = tarjeta.locator('input[type="number"]').nth(1);
    await hasta.fill("500");
    const rn = page.waitForResponse(
      (x) => x.url().includes("/rest/v1/ncf_secuencias") && x.request().method() === "PATCH",
    );
    await hasta.blur();
    const rr = await rn;
    const v3 = await esperarToast(page, "Secuencia NCF actualizada").catch(() => false);
    const [b02] = await db(
      `ncf_secuencias?select=secuencia_hasta&tenant_id=eq.${p.tenant_id}&tipo=eq.B02`,
    );
    // banco: alta y desactivar
    const nombre = "[SINT] Banco R1 " + Date.now().toString(36);
    await page.fill("#cfg-nuevo-banco", nombre);
    await page.getByRole("button", { name: "Agregar" }).click();
    await page.getByText(nombre).waitFor({ timeout: 15000 });
    const filaB = page.locator("div.flex").filter({ hasText: nombre }).last();
    await filaB.getByRole("button", { name: "Desactivar" }).click();
    await page.waitForTimeout(1500);
    const [banco] = await db(
      `bancos?select=activo&tenant_id=eq.${p.tenant_id}&nombre=eq.${encodeURIComponent(nombre)}`,
    );
    await ctx.close();
    return {
      ok:
        v1 &&
        r.status() < 300 &&
        v2 &&
        t.rnc === "131000001" &&
        Number(t.itbis_tasa_principal) === 17 &&
        rr.status() < 300 &&
        v3 &&
        b02.secuencia_hasta === 500 &&
        banco?.activo === false,
      detalle: `RNC "123" rechazado ${v1}; guardar → ${r.status()} ${v2}; base rnc ${t.rnc} itbis ${t.itbis_tasa_principal} (conocido: B-054, sin efecto); NCF B02 hasta → ${rr.status()} ${v3} = ${b02.secuencia_hasta}; banco creado y desactivado ${banco?.activo === false}`,
    };
  });

  // ============================== B-073 sección Seguridad para todos los roles ==============================
  await caso("B073-seguridad", "F-004", async () => {
    // el super admin (antes sin sitio para cambiar su contraseña) la cambia desde Seguridad sin perder la sesión
    const ctx = await contexto();
    const page = await ctx.newPage();
    await iniciarSesion(page, correo("super.admin"));
    await page.getByRole("link", { name: "Seguridad", exact: true }).first().click();
    await page.getByText("Cambiar contraseña").first().waitFor({ timeout: 15000 });
    const nueva = "Nueva-" + cfg.PW;
    await page.fill("#pwd-actual", "incorrecta-" + cfg.PW);
    await page.fill("#pwd-nueva", nueva);
    await page.fill("#pwd-nueva2", nueva);
    await page.getByRole("button", { name: "Actualizar contraseña" }).click();
    const mala = await esperarToast(page, "La contraseña actual no es correcta").catch(() => false);
    await page.fill("#pwd-actual", cfg.PW);
    await page.getByRole("button", { name: "Actualizar contraseña" }).click();
    const ok1 = await esperarToast(page, "Contraseña actualizada").catch(() => false);
    await page.waitForTimeout(800);
    await ir(page, "/superadmin");
    const sigue = await page
      .getByText("Panel Super Administrador")
      .first()
      .isVisible()
      .catch(() => false);
    await ctx.close();
    const entra = await fetch(`${cfg.API}/auth/v1/token?grant_type=password`, {
      method: "POST",
      headers: { apikey: cfg.ANON, "content-type": "application/json" },
      body: JSON.stringify({ email: correo("super.admin"), password: nueva }),
    });
    // se restaura la contraseña sintética para no afectar a otros casos
    const su = await usuarioPorCorreo(correo("super.admin"));
    await adminAuth(`users/${su.id}`, {
      method: "PUT",
      body: JSON.stringify({ password: cfg.PW }),
    });
    return {
      ok: mala && ok1 && sigue && entra.status === 200,
      detalle: `super admin en Seguridad: actual incorrecta rechazada ${mala}; cambio → "Contraseña actualizada" ${ok1}; sigue con sesión en su panel ${sigue}; entra con la nueva ${entra.status}`,
    };
  });
}

const { fallos } = resumen(`R1 (${MODO}) contra ${cfg.BASE}`);
await cerrarNavegador();
process.exit(fallos ? 1 : 0);
