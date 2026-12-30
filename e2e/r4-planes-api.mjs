// R4 — Réplica verificada: planes, super admin, auditoría y API (F-042…F-049). Solo datos sintéticos.
// Fija el comportamiento ACTUAL, incluidos los fallos conocidos ("conocido: B-xxx"), que se invertirán en la fase B.
//
// Uso: BASE=… API=… ANON=… SR=… FIXTURES_PW=… [DISPATCH_SECRET=…] [MODO=completo|humo] node r4-planes-api.mjs
//   DISPATCH_SECRET: el WEBHOOK_DISPATCH_SECRET del Worker (para probar /api/public/v1/deliver en local).
import http from "node:http";
import crypto from "node:crypto";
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
  usuarioPorCorreo,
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
const v1 = (p) => `${cfg.BASE}/api/public/v1${p}`;
const api = (tok, p, init = {}) =>
  fetch(v1(p), {
    ...init,
    headers: {
      authorization: `Bearer ${tok}`,
      "content-type": "application/json",
      ...(init.headers || {}),
    },
  });
async function tenantDe(u) {
  const x = await usuarioPorCorreo(correo(u));
  const [p] = await db(`profiles?select=tenant_id&id=eq.${x.id}`);
  return p.tenant_id;
}

// ============================== Lectura (también en modo humo) ==============================
await caso("F048-sin-clave", "F-048", async () => {
  const a = await fetch(v1("/me"));
  const ja = await a.json();
  const b = await fetch(v1("/me"), {
    headers: { authorization: "Bearer ba_live_clave_inexistente" },
  });
  const jb = await b.json();
  const o = await fetch(v1("/clientes"), { method: "OPTIONS" });
  return {
    ok: a.status === 401 && b.status === 401 && o.status < 300,
    detalle: `sin token → ${a.status} ${JSON.stringify(ja).slice(0, 70)}; token inválido → ${b.status} ${JSON.stringify(jb).slice(0, 70)}; OPTIONS (CORS) → ${o.status}`,
  };
});
await caso("F042-F043-admin", "F-042", async () => {
  const ctx = await contexto();
  const page = await ctx.newPage();
  await iniciarSesion(page, correo("admin.alfa"));
  await ir(page, "/planes");
  const botones = await page.getByRole("button", { name: /Solicitar este plan/ }).count();
  const rs = page
    .waitForResponse(
      (r) => r.url().includes("/rest/v1/suscripciones") && r.request().method() === "GET",
      { timeout: 20000 },
    )
    .catch(() => null);
  await ir(page, "/suscripcion");
  const s = await rs;
  const subs = s ? await s.json() : [];
  const cambiar = await page
    .getByRole("button", { name: "Cambiar de plan" })
    .first()
    .isVisible()
    .catch(() => false);
  await ctx.close();
  return {
    ok: botones === 3 && s?.status() === 200 && subs.length > 0 && cambiar,
    detalle: `3 planes con "Solicitar este plan" (${botones}); /suscripcion → ${s?.status()}, ${subs.length} suscripción(es), estado ${subs[0]?.estado}; "Cambiar de plan" ${cambiar}`,
  };
});
await caso("F042-F046-contador", "F-046", async () => {
  const ctx = await contexto();
  const page = await ctx.newPage();
  await iniciarSesion(page, correo("contador.alfa"));
  // C1d (B-011): auditoría y planes son solo del administrador en el menú → "sin acceso" al escribir la URL
  await ir(page, "/auditoria");
  const aud = await sinAcceso(page);
  await ir(page, "/planes");
  const pl = await sinAcceso(page);
  await ctx.close();
  return {
    ok: aud && pl,
    detalle: `contador: auditoría → sin acceso ${aud}; planes → sin acceso ${pl} (guarda de ruta, C1d)`,
  };
});
await caso("F046-auditoria", "F-046", async () => {
  const ctx = await contexto();
  const page = await ctx.newPage();
  await iniciarSesion(page, correo("admin.alfa"));
  const r = page
    .waitForResponse((x) => x.url().includes("/rest/v1/logs_auditoria"), { timeout: 20000 })
    .catch(() => null);
  await ir(page, "/auditoria");
  const resp = await r;
  const filas = resp ? await resp.json() : [];
  await ctx.close();
  return {
    ok:
      resp?.status() === 200 &&
      filas.length > 0 &&
      filas.length <= 200 &&
      resp.url().includes("limit=200"),
    detalle: `logs_auditoria → ${resp?.status()}, ${filas.length} registros (límite 200 en la consulta)`,
  };
});
await caso("F044-F045-superadmin", "F-044", async () => {
  const ctx = await contexto();
  const page = await ctx.newPage();
  const rt = page
    .waitForResponse(
      (x) => x.url().includes("/rest/v1/tenants") && x.request().method() === "GET",
      { timeout: 30000 },
    )
    .catch(() => null);
  await iniciarSesion(page, correo("super.admin"));
  await page.waitForURL((u) => u.pathname === "/superadmin", { timeout: 15000 }).catch(() => {});
  const t = await rt;
  const tenants = t ? await t.json() : [];
  await page.getByText("Panel Super Administrador").first().waitFor({ timeout: 15000 });
  const eliminar = page.getByRole("button", { name: /Eliminar/ });
  const n = await eliminar.count();
  let deshab = 0;
  for (let i = 0; i < n; i++) if (await eliminar.nth(i).isDisabled()) deshab++;
  const rs = page
    .waitForResponse(
      (x) => x.url().includes("/rest/v1/suscripciones") && x.request().method() === "GET",
      { timeout: 20000 },
    )
    .catch(() => null);
  await ir(page, "/superadmin/suscripciones");
  const s = await rs;
  const subs = s ? await s.json() : [];
  await ctx.close();
  return {
    ok:
      t?.status() === 200 &&
      tenants.length >= 3 &&
      n >= 3 &&
      deshab >= 2 &&
      s?.status() === 200 &&
      subs.length >= 2,
    detalle: `super admin ve ${tenants.length} empresas (todas, U-021); botones Eliminar ${n}, deshabilitados ${deshab} (plataforma y con datos); suscripciones de todas las empresas ${subs.length}`,
  };
});

if (COMPLETO) {
  const SUF = Date.now().toString(36);
  // empresa nueva propia para planes, activación y borrado
  const emailN = unico("r4.empresa");
  await fetch(`${cfg.API}/auth/v1/signup`, {
    method: "POST",
    headers: { apikey: cfg.ANON, "content-type": "application/json" },
    body: JSON.stringify({
      email: emailN,
      password: cfg.PW,
      data: { razon_social: "[SINT] Empresa R4 " + SUF, nombre: "[SINT] Admin R4" },
    }),
  });
  const usrN = await usuarioPorCorreo(emailN);
  const [pN] = await db(`profiles?select=tenant_id&id=eq.${usrN.id}`);
  const TN = pN.tenant_id;

  // ============================== F-042 solicitar plan ==============================
  await caso("F042-solicitar", "F-042", async () => {
    // C4 (B-055): por la RPC solicitar_plan; precios del servidor; texto sin "fue notificado"; una sola pendiente.
    const ctx = await contexto();
    const page = await ctx.newPage();
    await iniciarSesion(page, emailN);
    await ir(page, "/planes");
    const ri = page.waitForResponse(
      (r) => r.url().includes("/rest/v1/rpc/solicitar_plan") && r.request().method() === "POST",
    );
    await page
      .getByRole("button", { name: /Solicitar este plan/ })
      .nth(1)
      .click();
    const r = await ri;
    const t = await esperarToast(page, "Solicitud registrada").catch(() => false);
    await ir(page, "/planes");
    const bloqueados = await page.getByRole("button", { name: /Solicitud pendiente/ }).count();
    await ctx.close();
    const subs = await db(
      `suscripciones?select=plan,estado,nomina_estado,precio_total&tenant_id=eq.${TN}`,
    );
    const [s] = subs;
    const correos = await db(
      `email_send_log?select=id&created_at=gte.${new Date(Date.now() - 120000).toISOString()}`,
    );
    return {
      ok:
        r.status() === 200 &&
        t &&
        subs.length === 1 &&
        s?.estado === "pendiente" &&
        Number(s?.precio_total) === 3190 &&
        bloqueados === 3 &&
        correos.length === 0,
      detalle: `solicitar → ${r.status()} "Solicitud registrada…" ${t}; suscripciones ${subs.length}: ${s?.plan} ${s?.estado}, total ${s?.precio_total}, nómina ${s?.nomina_estado}; botones "Solicitud pendiente" ${bloqueados}; correos ${correos.length} (no se envía ninguno: el texto ya no lo promete)`,
    };
  });

  // ============================== F-044 activar suscripción y nómina, eliminar empresa ==============================
  await caso("F044-acciones", "F-044", async () => {
    const ctx = await contexto();
    const page = await ctx.newPage();
    await iniciarSesion(page, correo("super.admin"));
    await page.waitForURL((u) => u.pathname === "/superadmin", { timeout: 15000 }).catch(() => {});
    await page.getByText("Panel Super Administrador").first().waitFor({ timeout: 15000 });
    const fila = page
      .locator("tr")
      .filter({ hasText: "Empresa R4 " + SUF })
      .first();
    await fila.waitFor({ timeout: 15000 });
    await fila
      .getByRole("button", { name: /Activar/ })
      .first()
      .click();
    const t1 = await esperarToast(page, "Suscripción activada").catch(() => false);
    await page.waitForTimeout(800);
    await fila.getByRole("button", { name: "Activar nómina" }).click();
    const t2 = await esperarToast(page, "Nómina activada").catch(() => false);
    await page.waitForTimeout(800);
    const [s] = await db(`suscripciones?select=estado,nomina_estado&tenant_id=eq.${TN}`);
    // eliminar (sin datos): borra la empresa y las cuentas que quedan sin perfil
    await fila.getByRole("button", { name: /Eliminar/ }).click();
    const rd = page.waitForResponse(
      (r) => r.url().includes("_serverFn") && r.request().method() === "POST",
    );
    await page
      .getByRole("alertdialog")
      .getByRole("button", { name: /Eliminar/ })
      .click();
    const d = await rd;
    const t3 = await esperarToast(page, "Empresa eliminada").catch(() => false);
    await page.waitForTimeout(1500);
    await ctx.close();
    const queda = await db(`tenants?select=id&id=eq.${TN}`);
    const cuenta = await usuarioPorCorreo(emailN);
    return {
      ok:
        t1 &&
        t2 &&
        s.estado === "activa" &&
        s.nomina_estado === "activa" &&
        d.status() === 200 &&
        t3 &&
        queda.length === 0 &&
        !cuenta,
      detalle: `activar suscripción ${t1} y nómina ${t2} → ${s.estado}/${s.nomina_estado}; eliminar empresa sin datos → ${d.status()} ${t3}; empresa borrada ${queda.length === 0}; cuenta sin perfil borrada ${!cuenta}`,
    };
  });

  // ============================== F-047 API key y webhook; F-048 API pública ==============================
  let TOKEN = null;
  const TA = await tenantDe("admin.alfa");
  await caso("F047-claves", "F-047", async () => {
    const ctx = await contexto();
    const page = await ctx.newPage();
    await iniciarSesion(page, correo("admin.alfa"));
    await ir(page, "/api-integraciones");
    await page.getByPlaceholder("Nombre (ej. Ceapsi)").fill("[SINT] Clave R4 " + SUF);
    const rk = page.waitForResponse(
      (r) => r.url().includes("_serverFn") && r.request().method() === "POST",
    );
    await page.getByRole("button", { name: "Crear", exact: true }).click();
    const k = await rk;
    const t1 = await esperarToast(
      page,
      "API key creada. Cópiala ahora, no se mostrará de nuevo.",
    ).catch(() => false);
    TOKEN = await page
      .locator("input[readonly]")
      .first()
      .inputValue()
      .catch(() => null);
    await page
      .getByRole("button", { name: "Cerrar", exact: true })
      .first()
      .click()
      .catch(() => {});
    const [key] = await db(
      `api_keys?select=key_prefix,key_hash&tenant_id=eq.${TA}&name=eq.${encodeURIComponent("[SINT] Clave R4 " + SUF)}`,
    ).catch(() => [null]);
    const hashOk =
      key && TOKEN
        ? crypto.createHash("sha256").update(TOKEN).digest("hex") === key.key_hash
        : false;
    // webhook
    await page
      .getByPlaceholder("https://ceapsi.example.com/webhooks/ba")
      .fill("http://127.0.0.1:8798/wh-r4");
    const rw = page.waitForResponse(
      async (r) =>
        r.url().includes("_serverFn") &&
        r.request().method() === "POST" &&
        (r.request().postData() || "").includes("wh-r4"),
    );
    await page.getByRole("button", { name: "Crear webhook" }).click();
    const w = await rw;
    const t2 = await esperarToast(page, "Webhook creado").catch(() => false);
    await ctx.close();
    const [ep] = await db(
      `webhook_endpoints?select=secret,events,active&tenant_id=eq.${TA}&url=eq.${encodeURIComponent("http://127.0.0.1:8798/wh-r4")}`,
    );
    return {
      ok:
        k.status() === 200 &&
        t1 &&
        !!TOKEN &&
        hashOk &&
        w.status() === 200 &&
        t2 &&
        ep?.secret?.startsWith("whsec_") &&
        ep.active,
      detalle: `clave → ${k.status()} ${t1}; token mostrado una vez ${!!TOKEN}; en base solo hash SHA-256 (coincide ${hashOk}) y prefijo ${key?.key_prefix}; webhook → ${w.status()} ${t2}, secreto whsec_ ${ep?.secret?.startsWith("whsec_")}, eventos ${JSON.stringify(ep?.events)} (URL validada desde C1c, B-057; en local se permite la red local)`,
    };
  });
  await caso("F048-api", "F-048", async () => {
    if (!TOKEN) return { ok: false, detalle: "sin token de F047" };
    const me = await api(TOKEN, "/me");
    const jme = await me.json();
    const doc = "5" + String(Date.now()).slice(-8);
    const c = await api(TOKEN, "/clientes", {
      method: "POST",
      body: JSON.stringify({
        razon_social: "[SINT] Cliente API R4",
        documento: doc,
        tipo_documento: "rnc_empresa",
        email: "api.r4@ingresaas-sintetico.test",
      }),
    });
    const jc = await c.json();
    const cid = jc?.data?.id ?? jc?.id;
    const pc = await api(TOKEN, `/clientes/${cid}`, {
      method: "PATCH",
      body: JSON.stringify({ telefono: "809-555-0101" }),
    });
    const lc = await api(TOKEN, "/clientes?page=1");
    const jlc = await lc.json();
    // B-067 corregido: tipo_ncf documentado en minúsculas ("b02") y también en mayúsculas; "b14" ya no se acepta
    const f = await api(TOKEN, "/facturas", {
      method: "POST",
      body: JSON.stringify({
        cliente_id: cid,
        tipo_ncf: "b02",
        condicion_pago: "credito",
        lineas: [{ descripcion: "[SINT] Servicio API", cantidad: 1, precio: 1000, tasa_itbis: 18 }],
      }),
    });
    const jf = await f.json();
    const fMay = await api(TOKEN, "/facturas", {
      method: "POST",
      body: JSON.stringify({
        cliente_id: cid,
        tipo_ncf: "B02",
        lineas: [{ descripcion: "[SINT] Contado API", cantidad: 1, precio: 100 }],
      }),
    });
    const jfMay = await fMay.json();
    const f14 = await api(TOKEN, "/facturas", {
      method: "POST",
      body: JSON.stringify({
        cliente_id: cid,
        tipo_ncf: "b14",
        lineas: [{ descripcion: "x", cantidad: 1, precio: 1 }],
      }),
    });
    const nueva = jf?.data;
    const lf = await api(TOKEN, "/facturas?limit=5");
    const jlf = await lf.json();
    // la factura creada por la API: lectura, base y cobro sobre ella
    const gf = nueva ? await api(TOKEN, `/facturas/${nueva.id}`) : { status: 0 };
    const [enBase] = nueva
      ? await db(`facturas?select=ncf,tenant_id,total,estado&id=eq.${nueva.id}`)
      : [{}];
    const cb = nueva
      ? await api(TOKEN, "/cobros", {
          method: "POST",
          body: JSON.stringify({ factura_id: nueva.id, monto: 100, metodo: "efectivo" }),
        })
      : { status: 0 };
    const [tras] = nueva ? await db(`facturas?select=monto_pagado&id=eq.${nueva.id}`) : [{}];
    const lcb = await api(TOKEN, "/cobros");
    // otra empresa: la clave de Alfa no ve un cliente de Beta
    const tB = await tenantDe("admin.beta");
    const [cB] = await db(`clientes?select=id&tenant_id=eq.${tB}&limit=1`);
    const ajeno = await api(TOKEN, `/clientes/${cB.id}`);
    return {
      ok:
        me.status === 200 &&
        jme?.tenant?.id === TA &&
        c.status === 201 &&
        pc.status === 200 &&
        lc.status === 200 &&
        jlc.data?.length > 0 &&
        f.status === 201 &&
        /^B02\d{8}$/.test(nueva?.ncf || "") &&
        enBase?.tenant_id === TA &&
        Number(enBase?.total) === 1180 &&
        fMay.status === 201 &&
        /^B02/.test(jfMay?.data?.ncf || "") &&
        f14.status === 400 &&
        lf.status === 200 &&
        gf.status === 200 &&
        cb.status === 201 &&
        Number(tras?.monto_pagado) === 100 &&
        lcb.status === 200 &&
        ajeno.status === 404,
      detalle: `/me ${me.status} (${jme?.tenant?.razon_social}); clientes POST ${c.status}, PATCH ${pc.status}, GET ${lc.status} (${jlc.data?.length}); POST factura "b02" → ${f.status} ${nueva?.ncf} total ${enBase?.total} ${enBase?.estado}, "B02" → ${fMay.status} ${jfMay?.data?.ncf}, "b14" → ${f14.status} (B-067 corregido); GET facturas ${lf.status} (${jlf.data?.length}), GET factura nueva ${gf.status}; POST cobro sobre ella ${cb.status}, pagado ${tras?.monto_pagado}; GET cobros ${lcb.status}; cliente de otra empresa → ${ajeno.status}`,
    };
  });

  // ============================== F-049 despacho de webhooks ==============================
  await caso("F049-despacho", "F-049", async () => {
    const SECRETO = process.env.DISPATCH_SECRET;
    if (!SECRETO) return { ok: false, detalle: "falta DISPATCH_SECRET" };
    const [ep] = await db(
      `webhook_endpoints?select=id,secret&tenant_id=eq.${TA}&url=eq.${encodeURIComponent("http://127.0.0.1:8798/wh-r4")}`,
    );
    const recibidos = [];
    const srv = http.createServer((req, res) => {
      let b = "";
      req.on("data", (x) => (b += x));
      req.on("end", () => {
        recibidos.push({
          sig: req.headers["x-ba-signature"],
          ev: req.headers["x-ba-event"],
          body: b,
        });
        res.writeHead(200);
        res.end("ok");
      });
    });
    await new Promise((ok) => srv.listen(8798, "127.0.0.1", ok));
    try {
      const pend = await db(
        `webhook_deliveries?select=id&endpoint_id=eq.${ep.id}&delivered_at=is.null`,
      );
      const malo = await fetch(v1("/deliver"), {
        method: "POST",
        headers: { "x-dispatch-secret": "incorrecto" },
      });
      const r = await fetch(v1("/deliver"), {
        method: "POST",
        headers: { "x-dispatch-secret": SECRETO },
      });
      const jr = await r.json().catch(() => ({}));
      await new Promise((s) => setTimeout(s, 1500));
      const firmasOk =
        recibidos.length > 0 &&
        recibidos.every(
          (m) =>
            m.sig ===
            "sha256=" + crypto.createHmac("sha256", ep.secret).update(m.body).digest("hex"),
        );
      const tras = await db(
        `webhook_deliveries?select=delivered_at,status_code&endpoint_id=eq.${ep.id}`,
      );
      const entregadas = tras.filter((x) => x.delivered_at && x.status_code === 200).length;
      return {
        ok:
          malo.status === 401 &&
          r.status === 200 &&
          pend.length > 0 &&
          recibidos.length === pend.length &&
          firmasOk &&
          entregadas === pend.length,
        detalle: `secreto incorrecto → ${malo.status}; despacho → ${r.status} ${JSON.stringify(jr).slice(0, 60)}; pendientes ${pend.length}, recibidos ${recibidos.length} (${[...new Set(recibidos.map((m) => m.ev))].join(",")}); firmas HMAC válidas ${firmasOk}; marcadas entregadas ${entregadas}`,
      };
    } finally {
      srv.close();
    }
  });

  // ============================== F-047 revocar ==============================
  await caso("F047-revocar", "F-047", async () => {
    if (!TOKEN) return { ok: false, detalle: "sin token" };
    const antes = await api(TOKEN, "/me");
    const ctx = await contexto();
    const page = await ctx.newPage();
    await iniciarSesion(page, correo("admin.alfa"));
    await ir(page, "/api-integraciones");
    await page
      .locator("div, tr")
      .filter({ hasText: "[SINT] Clave R4 " + SUF })
      .getByRole("button", { name: "Revocar" })
      .last()
      .click();
    const t = await esperarToast(page, "API key revocada").catch(() => false);
    await page.waitForTimeout(800);
    await ctx.close();
    const r = await api(TOKEN, "/me");
    return {
      ok: antes.status === 200 && t && r.status === 401,
      detalle: `antes /me ${antes.status}; revocar ${t}; la clave revocada → /me ${r.status}`,
    };
  });
}

const { fallos } = resumen(`R4 (${MODO}) contra ${cfg.BASE}`);
await cerrarNavegador();
process.exit(fallos ? 1 : 0);
