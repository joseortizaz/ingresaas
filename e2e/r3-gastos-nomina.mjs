// R3 — Réplica verificada: gastos, contabilidad y nómina (F-026…F-038, F-041). Solo datos sintéticos.
// Fija el comportamiento ACTUAL, incluidos los fallos conocidos ("conocido: B-xxx"), que se invertirán en la fase B.
// Los cálculos detallados (asientos, TSS, ISR) los cubren las pruebas de base de datos del CI (verificación P2).
//
// Uso: BASE=… API=… ANON=… SR=… FIXTURES_PW=… [MODO=completo|humo] node r3-gastos-nomina.mjs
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
let TENANT_ALFA;
async function tenantDe(u) {
  const x = await usuarioPorCorreo(correo(u));
  const [p] = await db(`profiles?select=tenant_id&id=eq.${x.id}`);
  return p.tenant_id;
}
async function elegir(page, trigger, opcion) {
  await trigger.click();
  await page.getByRole("option", { name: opcion }).first().click();
}
const campo = (raiz, etiqueta) =>
  raiz.getByText(etiqueta, { exact: true }).locator("xpath=following::input[1]");

/** Abre una ruta y devuelve la primera respuesta GET de PostgREST a la tabla indicada. */
async function cargar(page, ruta, tabla) {
  const r = page
    .waitForResponse(
      (x) => x.url().includes(`/rest/v1/${tabla}`) && x.request().method() === "GET",
      { timeout: 20000 },
    )
    .catch(() => null);
  await ir(page, ruta);
  const resp = await r;
  let filas = null;
  try {
    const j = await resp?.json();
    filas = Array.isArray(j) ? j.length : null;
  } catch {}
  return { status: resp?.status(), filas };
}

// ============================== Lectura (también en modo humo) ==============================
await caso("F026-F029-agente", "F-026", async () => {
  // C1d (B-011): el agente que escribe la URL de proveedores, gastos, cuentas, asientos o empleados ve "sin acceso"
  const ctx = await contexto();
  const page = await ctx.newPage();
  await iniciarSesion(page, correo("agente.alfa"));
  const out = {};
  for (const r of ["/proveedores", "/gastos", "/cuentas", "/asientos", "/nomina/empleados"]) {
    await ir(page, r);
    out[r] = await sinAcceso(page);
  }
  await ctx.close();
  return {
    ok: Object.values(out).every(Boolean),
    detalle:
      Object.entries(out)
        .map(([r, x]) => `${r} sin acceso ${x}`)
        .join(" · ") + " (guarda de ruta, C1d; además la RLS no le devuelve datos)",
  };
});
await caso("F028-F029-admin", "F-028", async () => {
  const ctx = await contexto();
  const page = await ctx.newPage();
  await iniciarSesion(page, correo("admin.alfa"));
  const c = await cargar(page, "/cuentas", "cuentas_contables");
  const a = await cargar(page, "/asientos", "asientos_contables");
  const textoA = await page.locator("main").innerText();
  await ctx.close();
  return {
    ok: c.status === 200 && c.filas >= 35 && a.status === 200 && a.filas > 0 && a.filas <= 50,
    detalle: `catálogo ${c.status}, ${c.filas} cuentas; asientos ${a.status}, ${a.filas} (últimos 50, solo lectura); orígenes visibles ${["factura", "cobro", "gasto"].filter((o) => textoA.includes(o)).join(",")}`,
  };
});
await caso("F030-resumen", "F-030", async () => {
  const ctx = await contexto();
  const page = await ctx.newPage();
  await iniciarSesion(page, correo("contador.alfa"));
  // el indicador de empleados usa una petición HEAD con count=exact (total en Content-Range)
  const rh = page
    .waitForResponse(
      (x) => x.url().includes("/rest/v1/empleados") && x.request().method() === "HEAD",
      { timeout: 20000 },
    )
    .catch(() => null);
  const rn = page
    .waitForResponse(
      (x) => x.url().includes("/rest/v1/nominas") && x.request().method() === "GET",
      { timeout: 20000 },
    )
    .catch(() => null);
  await ir(page, "/nomina");
  const h = await rh;
  const n = await rn;
  const activos = Number((h?.headers()["content-range"] || "").split("/")[1]);
  const nominas = n ? (await n.json()).length : null;
  const boton = await page
    .getByRole("button", { name: "Nueva nómina" })
    .first()
    .isVisible()
    .catch(() => false);
  await ctx.close();
  return {
    ok: h?.status() < 300 && activos > 0 && n?.status() === 200 && nominas > 0 && boton,
    detalle: `contador en /nomina: empleados activos ${activos} (HEAD ${h?.status()}); últimas nóminas ${nominas}; "Nueva nómina" ${boton}`,
  };
});
await caso("F032-escalas", "F-032", async () => {
  const ctx = await contexto();
  const page = await ctx.newPage();
  await iniciarSesion(page, correo("admin.alfa"));
  const r = page
    .waitForResponse((x) => x.url().includes("/rest/v1/isr_escalas"), { timeout: 20000 })
    .catch(() => null);
  await ir(page, "/nomina/configuracion");
  const resp = await r;
  const filas = resp ? await resp.json() : [];
  const anios = filas.reduce((a, x) => ((a[x.anio] = (a[x.anio] || 0) + 1), a), {});
  await page.getByRole("tab", { name: "Escala ISR" }).click();
  await page.waitForTimeout(500);
  const visible2027 = await page
    .locator("td", { hasText: "2027" })
    .first()
    .isVisible()
    .catch(() => false);
  const sinEdicion = (await page.locator("table input").count()) === 0;
  await ctx.close();
  return {
    ok:
      resp?.status() === 200 && anios[2026] === 4 && anios[2027] === 5 && visible2027 && sinEdicion,
    detalle: `escalas ${JSON.stringify(anios)} (2027 desde B-041); visibles en la tabla ${visible2027}; tabla de solo lectura ${sinEdicion}`,
  };
});
await caso("F034-F035-listas", "F-034", async () => {
  const ctx = await contexto();
  const page = await ctx.newPage();
  await iniciarSesion(page, correo("admin.alfa"));
  const p = await cargar(page, "/nomina/prestamos", "prestamos_empleado");
  const a = await cargar(page, "/nomina/ausencias", "ausencias");
  const t = await cargar(page, "/nomina/terminaciones", "terminaciones");
  await ctx.close();
  // C2b (B-016): con las claves foráneas, el join con empleados funciona y las listas muestran sus registros
  return {
    ok: p.status === 200 && p.filas > 0 && a.status === 200 && a.filas > 0 && t.status === 200,
    detalle: `préstamos → HTTP ${p.status} (${p.filas}), ausencias → ${a.status} (${a.filas}), terminaciones → ${t.status} (${t.filas}): listas con datos (B-016 corregido en C2b)`,
  };
});
await caso("F041-acceso", "F-041", async () => {
  const ctx = await contexto();
  const page = await ctx.newPage();
  await iniciarSesion(page, correo("contador.alfa"));
  await ir(page, "/reportes-internos");
  const aviso = await sinAcceso(page);
  await ctx.close();
  const ctx2 = await contexto();
  const p2 = await ctx2.newPage();
  await iniciarSesion(p2, correo("admin.alfa"));
  const rf = p2
    .waitForResponse(
      (x) => x.url().includes("/rest/v1/facturas") && x.request().method() === "GET",
      { timeout: 20000 },
    )
    .catch(() => null);
  await ir(p2, "/reportes-internos");
  const f = await rf;
  const pestanas = await Promise.all(
    ["Ingresos", "Productos más rentables", "Gastos", "Comparativo"].map((n) =>
      p2.getByRole("tab", { name: n }).isVisible(),
    ),
  );
  await ctx2.close();
  return {
    ok: aviso && f?.status() === 200 && pestanas.every(Boolean),
    detalle: `contador → "sin acceso" (guarda de ruta) ${aviso}; administrador → facturas ${f?.status()}, pestañas ${pestanas.every(Boolean)}`,
  };
});

if (COMPLETO) {
  TENANT_ALFA = await tenantDe("admin.alfa");
  const SUF = Date.now().toString(36);

  // ============================== F-026 proveedores ==============================
  await caso("F026-proveedor", "F-026", async () => {
    const ctx = await contexto();
    const page = await ctx.newPage();
    await iniciarSesion(page, correo("contador.alfa"));
    await ir(page, "/proveedores");
    await page.getByRole("button", { name: "Nuevo" }).click();
    const d = page.getByRole("dialog");
    await d.getByRole("button", { name: "Guardar" }).click();
    const v = await esperarToast(page, "Razón social y documento obligatorios").catch(() => false);
    const doc = "4" + String(Date.now()).slice(-8);
    await campo(d, "Documento").fill(doc);
    await campo(d, "Razón social").fill("[SINT] Proveedor R3 " + SUF);
    const ri = page.waitForResponse(
      (r) => r.url().includes("/rest/v1/proveedores") && r.request().method() === "POST",
    );
    await d.getByRole("button", { name: "Guardar" }).click();
    const r = await ri;
    const t = await esperarToast(page, "Proveedor creado").catch(() => false);
    await page.waitForTimeout(800);
    await page
      .locator("tr")
      .filter({ hasText: doc })
      .getByRole("button", { name: "Editar" })
      .click();
    await campo(page.getByRole("dialog"), "Nombre comercial").fill("[SINT] Comercial R3");
    const ru = page.waitForResponse(
      (x) => x.url().includes("/rest/v1/proveedores") && x.request().method() === "PATCH",
    );
    await page.getByRole("dialog").getByRole("button", { name: "Guardar" }).click();
    const u = await ru;
    const t2 = await esperarToast(page, "Proveedor actualizado").catch(() => false);
    const [p] = await db(
      `proveedores?select=nombre_comercial&tenant_id=eq.${TENANT_ALFA}&documento=eq.${doc}`,
    );
    await ctx.close();
    return {
      ok:
        v &&
        r.status() === 201 &&
        t &&
        u.status() < 300 &&
        t2 &&
        p?.nombre_comercial === "[SINT] Comercial R3",
      detalle: `validación ${v}; alta → ${r.status()} ${t}; edición → ${u.status()} ${t2}; en base "${p?.nombre_comercial}"`,
    };
  });

  // ============================== F-027 gastos ==============================
  async function nuevoGasto(page, { condicion, total, isr = 0 }) {
    await ir(page, "/gastos");
    await page.getByRole("button", { name: "Nuevo gasto" }).click();
    const d = page.getByRole("dialog");
    const combos = d.getByRole("combobox");
    await elegir(page, combos.nth(0), /\[SINT\]/); // proveedor
    await elegir(page, combos.nth(3), /6\./); // cuenta de gasto
    await campo(d, "Concepto").fill(`[SINT] Gasto R3 ${condicion} ${SUF}`);
    await campo(d, "Total factura").fill(String(total));
    if (isr) await campo(d, "ISR Retenido").fill(String(isr));
    if (condicion === "credito") await elegir(page, combos.nth(4), "Crédito");
    else await elegir(page, d.getByRole("combobox").nth(5), /Caja|Banco|1\.1\.01/);
    const ri = page.waitForResponse((r) => r.url().includes("/rpc/registrar_gasto"));
    await d.getByRole("button", { name: "Guardar gasto" }).click();
    return ri;
  }
  await caso("F027-contado", "F-027", async () => {
    const ctx = await contexto();
    const page = await ctx.newPage();
    await iniciarSesion(page, correo("contador.alfa"));
    const r = await nuevoGasto(page, { condicion: "contado", total: 1180 });
    const t = await esperarToast(page, "Gasto registrado").catch(() => false);
    await page.waitForTimeout(1000);
    const [g] = await db(
      `gastos?select=id,estado,total,monto_pagado,asiento_id&tenant_id=eq.${TENANT_ALFA}&concepto=eq.${encodeURIComponent(`[SINT] Gasto R3 contado ${SUF}`)}`,
    );
    const pagos = await db(`pagos_gasto?select=id&gasto_id=eq.${g.id}`);
    await ctx.close();
    return {
      ok:
        r.status() === 200 &&
        t &&
        g.estado === "pagado" &&
        Number(g.monto_pagado) === Number(g.total) &&
        !!g.asiento_id &&
        pagos.length === 0,
      detalle: `registrar_gasto → ${r.status()} ${t}; ${g.estado}, pagado ${g.monto_pagado} de ${g.total}; asiento ${!!g.asiento_id}; filas en pagos_gasto ${pagos.length} (contado sin pago registrado, como el original)`,
    };
  });
  // Buscador predictivo del proveedor: por nombre, por RNC y con el teclado (sin guardar)
  await caso("F027-buscador-proveedor", "F-027", async () => {
    const ctx = await contexto();
    const page = await ctx.newPage();
    await iniciarSesion(page, correo("contador.alfa"));
    await ir(page, "/gastos");
    await page.getByRole("button", { name: "Nuevo gasto" }).click();
    const d = page.getByRole("dialog");
    const caja = d.getByRole("combobox").nth(0);
    const opciones = () => page.getByRole("option").allInnerTexts();
    await caja.click();
    await caja.fill("informal");
    const porNombre = await opciones();
    await caja.fill("999-200002");
    const porRnc = await opciones();
    await caja.press("Enter");
    const elegido = await caja.inputValue();
    await caja.click();
    await caja.fill("no-existe-xyz");
    const ninguno = await d.getByText("Sin coincidencias").isVisible();
    await caja.press("Escape");
    const tras = await caja.inputValue();
    await ctx.close();
    return {
      ok:
        porNombre.length === 1 &&
        /Proveedor Informal/.test(porNombre[0]) &&
        porRnc.length === 1 &&
        /Servicios SA/.test(porRnc[0]) &&
        /Servicios SA/.test(elegido) &&
        ninguno &&
        /Servicios SA/.test(tras),
      detalle: `"informal" → ${JSON.stringify(porNombre)}; "999-200002" → ${JSON.stringify(porRnc)}; Enter → "${elegido}"; sin coincidencias ${ninguno}; Escape conserva "${tras}"`,
    };
  });
  // B-054: ISR retenido propuesto a personas físicas en servicios y alquileres (sin guardar)
  await caso("F027-retencion-sugerida", "F-027", async () => {
    const ctx = await contexto();
    const page = await ctx.newPage();
    await iniciarSesion(page, correo("contador.alfa"));
    await ir(page, "/gastos");
    await page.getByRole("button", { name: "Nuevo gasto" }).click();
    const d = page.getByRole("dialog");
    const combos = d.getByRole("combobox");
    const isr = () => campo(d, "ISR Retenido").inputValue();
    await elegir(page, combos.nth(0), /Proveedor Informal/); // cédula
    await elegir(page, combos.nth(2), /^02 - /);
    await campo(d, "Total factura").fill("1000");
    await page.waitForTimeout(300);
    const persona = await isr();
    const aviso = await d.getByText(/Propuesto: 10% a persona física/).isVisible();
    await elegir(page, combos.nth(0), /Proveedor Papelería/); // empresa
    await page.waitForTimeout(300);
    const empresa = await isr();
    await elegir(page, combos.nth(0), /Proveedor Informal/);
    await campo(d, "ISR Retenido").fill("55");
    await elegir(page, combos.nth(2), /^03 - /);
    await page.waitForTimeout(300);
    const manual = await isr();
    await ctx.close();
    return {
      ok: persona === "100" && aviso && empresa === "0" && manual === "55",
      detalle: `persona física, servicios, 1 000 → ISR ${persona} (aviso ${aviso}); empresa → ${empresa}; escrito a mano 55 y cambio de categoría → ${manual}`,
    };
  });
  await caso("F027-credito-pago", "F-027", async () => {
    const ctx = await contexto();
    const page = await ctx.newPage();
    await iniciarSesion(page, correo("admin.alfa"));
    const r = await nuevoGasto(page, { condicion: "credito", total: 11800, isr: 1000 });
    const t = await esperarToast(page, "Gasto registrado").catch(() => false);
    await page.waitForTimeout(1000);
    const concepto = `[SINT] Gasto R3 credito ${SUF}`;
    const [g] = await db(
      `gastos?select=id,estado,total&tenant_id=eq.${TENANT_ALFA}&concepto=eq.${encodeURIComponent(concepto)}`,
    );
    // C3 (B-048): pagar el TOTAL (11 800) con 1 000 de ISR retenido se rechaza; el neto (10 800) lo deja pagado
    const fila = page.locator("tr").filter({ hasText: concepto }).first();
    await fila.getByRole("button", { name: /Pagar/ }).click();
    const d = page.getByRole("dialog");
    await campo(d, "Monto").fill("11800");
    await elegir(page, d.getByRole("combobox").first(), /Caja|Banco|1\.1\.01/);
    const rp0 = page.waitForResponse((x) => x.url().includes("/rpc/registrar_pago_gasto"));
    await d.getByRole("button", { name: "Registrar pago" }).click();
    const p0 = await rp0;
    const t0 = await esperarToast(page, "excede el saldo neto").catch(() => false);
    await campo(d, "Monto").fill("10800");
    const rp = page.waitForResponse((x) => x.url().includes("/rpc/registrar_pago_gasto"));
    await d.getByRole("button", { name: "Registrar pago" }).click();
    const p = await rp;
    const t2 = await esperarToast(page, "Pago registrado").catch(() => false);
    await page.waitForTimeout(1000);
    const [g2] = await db(`gastos?select=estado,monto_pagado&id=eq.${g.id}`);
    const pagos = await db(`pagos_gasto?select=monto&gasto_id=eq.${g.id}`);
    await ctx.close();
    return {
      ok:
        r.status() === 200 &&
        t &&
        g.estado === "pendiente" &&
        p0.status() >= 400 &&
        t0 &&
        p.status() === 200 &&
        t2 &&
        g2.estado === "pagado" &&
        Number(g2.monto_pagado) === 10800 &&
        pagos.length === 1,
      detalle: `crédito → ${g.estado}; pago de 11 800 con 1 000 de ISR retenido → ${p0.status()} rechazado ${t0}; pago del neto 10 800 → ${p.status()} ${t2} (B-048 corregido en C3); ${g2.estado}, pagado ${g2.monto_pagado}; pagos_gasto ${pagos.length}`,
    };
  });
  await caso("F027-agente-rpc", "F-027", async () => {
    // tras B-015/ADR-003, el agente no puede pagar gastos por la RPC
    const [g] = await db(
      `gastos?select=id&tenant_id=eq.${TENANT_ALFA}&estado=eq.pendiente&limit=1`,
    );
    const [cta] = await db(
      `cuentas_contables?select=id&tenant_id=eq.${TENANT_ALFA}&codigo=eq.1.1.01.01`,
    );
    const tok = (
      await (
        await fetch(`${cfg.API}/auth/v1/token?grant_type=password`, {
          method: "POST",
          headers: { apikey: cfg.ANON, "content-type": "application/json" },
          body: JSON.stringify({ email: correo("agente.alfa"), password: cfg.PW }),
        })
      ).json()
    ).access_token;
    const r = await fetch(`${cfg.API}/rest/v1/rpc/registrar_pago_gasto`, {
      method: "POST",
      headers: {
        apikey: cfg.ANON,
        authorization: `Bearer ${tok}`,
        "content-type": "application/json",
      },
      body: JSON.stringify({
        _gasto_id: g?.id,
        _monto: 1,
        _cuenta_pago_id: cta.id,
        _fecha: new Date().toISOString().slice(0, 10),
        _metodo: "prueba",
      }),
    });
    const b = await r.json();
    return {
      ok: r.status >= 400 && /Sin permiso/.test(b.message || ""),
      detalle: `agente → registrar_pago_gasto HTTP ${r.status}: "${b.message}" (corrección B-015 aplicada)`,
    };
  });

  // ============================== F-028 catálogo ==============================
  await caso("F028-crear", "F-028", async () => {
    const ctx = await contexto();
    const page = await ctx.newPage();
    await iniciarSesion(page, correo("contador.alfa"));
    await ir(page, "/cuentas");
    await page.getByRole("button", { name: "Nueva cuenta" }).click();
    const d = page.getByRole("dialog");
    const codigo = "6.1.99." + String(Date.now()).slice(-4);
    await d.getByPlaceholder("1.1.05.01").fill(codigo);
    await campo(d, "Nombre").fill("[SINT] Cuenta R3");
    const ri = page.waitForResponse(
      (r) => r.url().includes("/rest/v1/cuentas_contables") && r.request().method() === "POST",
    );
    await d.getByRole("button", { name: "Guardar" }).click();
    const r = await ri;
    const t = await esperarToast(page, "Cuenta creada").catch(() => false);
    await ctx.close();
    const [c] = await db(
      `cuentas_contables?select=nombre&tenant_id=eq.${TENANT_ALFA}&codigo=eq.${codigo}`,
    );
    return {
      ok: r.status() === 201 && t && !!c,
      detalle: `alta ${codigo} → ${r.status()} ${t}; en base ${!!c}`,
    };
  });

  // ============================== F-031 empleados ==============================
  await caso("F031-empleados", "F-031", async () => {
    const ctx = await contexto();
    const page = await ctx.newPage();
    await iniciarSesion(page, correo("admin.alfa"));
    await ir(page, "/nomina/empleados");
    await page.getByRole("button", { name: "Nuevo empleado" }).click();
    const d = page.getByRole("dialog");
    await d.getByRole("button", { name: "Crear empleado" }).click();
    const v = await esperarToast(page, "Nombres, apellidos y cédula son obligatorios").catch(
      () => false,
    );
    const ced = "402" + String(Date.now()).slice(-8);
    await campo(d, "Nombres *").fill("[SINT] Ramón");
    await campo(d, "Apellidos *").fill("Prueba R3");
    await campo(d, "Cédula *").fill(ced);
    await d.getByRole("tab", { name: "Laboral" }).click();
    await campo(d, "Salario base (RD$)").fill("45000");
    const ri = page.waitForResponse(
      (r) => r.url().includes("/rest/v1/empleados") && r.request().method() === "POST",
    );
    await d.getByRole("button", { name: "Crear empleado" }).click();
    const r = await ri;
    const t = await esperarToast(page, "Empleado creado").catch(() => false);
    await ctx.close();
    const [e] = await db(
      `empleados?select=salario_base,estado&tenant_id=eq.${TENANT_ALFA}&cedula=eq.${ced}`,
    );
    // C1d (B-011): el agente ya no llega a la pantalla de empleados (antes la veía y la RLS rechazaba el alta)
    const ctx2 = await contexto();
    const p2 = await ctx2.newPage();
    await iniciarSesion(p2, correo("agente.alfa"));
    await ir(p2, "/nomina/empleados");
    const rls = await sinAcceso(p2);
    await ctx2.close();
    return {
      ok: v && r.status() === 201 && t && Number(e?.salario_base) === 45000 && rls,
      detalle: `validación ${v}; alta → ${r.status()} ${t}; salario ${e?.salario_base} ${e?.estado}; agente sin acceso a la pantalla ${rls} (guarda de ruta, C1d)`,
    };
  });

  // ============================== F-032 tasas TSS ==============================
  await caso("F032-tasas", "F-032", async () => {
    const ctx = await contexto();
    const page = await ctx.newPage();
    await iniciarSesion(page, correo("admin.alfa"));
    await ir(page, "/nomina/configuracion");
    const ru = page.waitForResponse(
      (r) => r.url().includes("/rest/v1/tss_tasas") && r.request().method() === "PATCH",
    );
    await page.getByRole("button", { name: "Guardar tasas" }).click();
    const r = await ru;
    const t = await esperarToast(page, "Tasas actualizadas").catch(() => false);
    await ctx.close();
    return { ok: r.status() < 300 && t, detalle: `guardar tasas → ${r.status()} ${t}` };
  });

  // ============================== F-033 ciclo de nómina ==============================
  await caso("F033-ciclo", "F-033", async () => {
    const ctx = await contexto();
    const page = await ctx.newPage();
    await iniciarSesion(page, correo("contador.alfa"));
    await ir(page, "/nomina/periodos/nueva");
    await campo(page.locator("main"), "Nombre").fill("[SINT] Nómina R3 " + SUF);
    const rc = page.waitForResponse(
      (r) => r.url().includes("/rest/v1/nominas") && r.request().method() === "POST",
    );
    await page.getByRole("button", { name: "Crear borrador" }).click();
    const c = await rc;
    const t1 = await esperarToast(page, "Nómina creada en borrador").catch(() => false);
    await page.waitForURL((u) => /\/nomina\/periodos\/[0-9a-f-]{36}$/.test(u.pathname), {
      timeout: 15000,
    });
    const id = new URL(page.url()).pathname.split("/").pop();
    await page.waitForTimeout(800);
    const rp = page.waitForResponse((r) => r.url().includes("/rpc/procesar_nomina"));
    await page.getByRole("button", { name: /Procesar/ }).click();
    const p = await rp;
    const t2 = await esperarToast(page, "Nómina procesada").catch(() => false);
    await page.waitForTimeout(1500);
    const det = await db(
      `nomina_detalle?select=isr,salario_base,otras_deducciones&nomina_id=eq.${id}`,
    );
    const activos = await db(
      `empleados?select=id&tenant_id=eq.${TENANT_ALFA}&estado=eq.activo&forma_pago=eq.mensual`,
    );
    const rcl = page.waitForResponse((r) => r.url().includes("/rpc/cerrar_nomina"));
    await page.getByRole("button", { name: /Cerrar y generar asiento/ }).click();
    const cl = await rcl;
    const t3 = await esperarToast(page, "Nómina cerrada y asiento generado").catch(() => false);
    await page.waitForTimeout(1500);
    const [n1] = await db(`nominas?select=estado&id=eq.${id}`);
    const asientos = await db(
      `asientos_contables?select=total_debito,total_credito,asiento_lineas(debito,credito)&origen_id=eq.${id}`,
    );
    const lineas = asientos.flatMap((a) => a.asiento_lineas);
    const deb = lineas.reduce((s, l) => s + Number(l.debito), 0);
    const cre = lineas.reduce((s, l) => s + Number(l.credito), 0);
    const prest = det.reduce((s, d) => s + Number(d.otras_deducciones || 0), 0);
    const rpg = page.waitForResponse((r) => r.url().includes("/rpc/registrar_pago_nomina"));
    await page.getByRole("button", { name: /Registrar pago/ }).click();
    const pg = await rpg;
    const t4 = await esperarToast(page, "Pago registrado").catch(() => false);
    await page.waitForTimeout(1000);
    const [n2] = await db(`nominas?select=estado&id=eq.${id}`);
    await ctx.close();
    const descuadre = Math.round((deb - cre) * 100) / 100;
    const ok =
      c.status() === 201 &&
      t1 &&
      p.status() < 300 &&
      t2 &&
      det.length === activos.length &&
      det.some((d) => Number(d.isr) > 0) &&
      cl.status() < 300 &&
      t3 &&
      n1.estado === "cerrada" &&
      prest > 0 &&
      Math.abs(descuadre) < 0.01 &&
      pg.status() < 300 &&
      t4 &&
      n2.estado === "pagada";
    return {
      ok,
      detalle: `crear → ${c.status()} ${t1}; procesar → ${p.status()} ${t2}: ${det.length} empleados (activos mensuales ${activos.length}), ISR > 0 ${det.some((d) => Number(d.isr) > 0)} (escala 2026); cerrar → ${cl.status()} ${t3}, ${n1.estado}; asiento débitos−créditos = ${descuadre} con préstamos ${prest.toFixed(2)} (B-013 corregido en C3: cuadra); pagar → ${pg.status()} ${t4}, ${n2.estado}`,
    };
  });

  // ============================== F-034 / F-035 altas ==============================
  await caso("F034-F035-altas", "F-034", async () => {
    const ctx = await contexto();
    const page = await ctx.newPage();
    await iniciarSesion(page, correo("admin.alfa"));
    await ir(page, "/nomina/prestamos");
    await page.getByRole("button", { name: "Nuevo préstamo" }).click();
    let d = page.getByRole("dialog");
    await elegir(page, d.getByRole("combobox").first(), /\[SINT\]/);
    await campo(d, "Monto total").fill("6000");
    await campo(d, "Cuota mensual").fill("1000");
    await elegir(page, d.getByRole("combobox").nth(1), /1\.1\.01\.02/); // C3 (B-013): de qué cuenta sale el dinero
    const rp = page.waitForResponse((r) => r.url().includes("/rpc/registrar_prestamo_empleado"));
    await d.getByRole("button", { name: "Guardar" }).click();
    const p = await rp;
    const t1 = await esperarToast(page, "Préstamo registrado").catch(() => false);
    await ir(page, "/nomina/ausencias");
    await page.getByRole("button", { name: "Registrar" }).click();
    d = page.getByRole("dialog");
    await elegir(page, d.getByRole("combobox").first(), /\[SINT\]/);
    const ra = page.waitForResponse(
      (r) => r.url().includes("/rest/v1/ausencias") && r.request().method() === "POST",
    );
    await d.getByRole("button", { name: "Guardar" }).click();
    const a = await ra;
    const t2 = await esperarToast(page, "Ausencia registrada").catch(() => false);
    await ctx.close();
    return {
      ok: p.status() === 200 && t1 && a.status() === 201 && t2,
      detalle: `préstamo con asiento → ${p.status()} ${t1}; ausencia → ${a.status()} ${t2}`,
    };
  });

  // ============================== F-034 cancelar préstamo (C4b, B-077) ==============================
  await caso("F034-cancelar", "F-034", async () => {
    const [prest] = await db(
      `prestamos_empleado?select=id,saldo&tenant_id=eq.${TENANT_ALFA}&estado=eq.activo&saldo=gt.0&order=created_at.desc&limit=1`,
    );
    const ctx = await contexto();
    const page = await ctx.newPage();
    await iniciarSesion(page, correo("admin.alfa"));
    await ir(page, "/nomina/prestamos");
    await page.getByRole("button", { name: "Cancelar" }).first().click();
    const d = page.getByRole("dialog");
    await d.getByText("¿Qué pasa con el saldo?").waitFor();
    await elegir(page, d.getByRole("combobox").nth(1), /1\.1\.01\.02/); // entra en el banco
    const rc = page.waitForResponse((r) => r.url().includes("/rpc/cancelar_prestamo_empleado"));
    await d.getByRole("button", { name: "Cancelar préstamo" }).click();
    const c = await rc;
    const t = await esperarToast(page, "Préstamo cancelado y asiento registrado").catch(
      () => false,
    );
    await ctx.close();
    const ases = await db(
      `asientos_contables?select=total_debito,total_credito,concepto&tenant_id=eq.${TENANT_ALFA}&origen=eq.prestamo&order=created_at.desc&limit=1`,
    );
    const cancelados = await db(
      `prestamos_empleado?select=estado,saldo&estado=eq.cancelado&saldo=eq.0&tenant_id=eq.${TENANT_ALFA}`,
    );
    const a = ases[0];
    return {
      ok:
        !!prest &&
        c.status() === 200 &&
        t &&
        a &&
        Number(a.total_debito) === Number(prest.saldo) &&
        a.total_debito === a.total_credito &&
        /Devolución/.test(a.concepto) &&
        cancelados.length >= 1,
      detalle: `saldo ${prest?.saldo}; cancelar → ${c?.status()} ${t}; asiento "${a?.concepto}" ${a?.total_debito}/${a?.total_credito}; préstamos cancelados con saldo 0: ${cancelados.length}`,
    };
  });

  // ============================== F-036 regalía ==============================
  await caso("F036-regalia", "F-036", async () => {
    const antes = await db(`nominas?select=id&tenant_id=eq.${TENANT_ALFA}&tipo=eq.regalia_pascual`);
    const ctx = await contexto();
    const page = await ctx.newPage();
    await iniciarSesion(page, correo("contador.alfa"));
    await ir(page, "/nomina/regalia");
    const gen = async () => {
      const r = page.waitForResponse((x) => x.url().includes("/rpc/generar_regalia_pascual"));
      await page.getByRole("button", { name: "Generar regalía" }).click();
      const x = await r;
      const t = await esperarToast(page, "Regalía Pascual generada").catch(() => false);
      await page.waitForTimeout(1200);
      return x.status() === 200 && t;
    };
    // tras generar, la app abre la nómina de regalía nueva: se vuelve a la página para la segunda
    const g1 = await gen();
    const abre = /\/nomina\/periodos\/[0-9a-f-]{36}$/.test(new URL(page.url()).pathname);
    await ir(page, "/nomina/regalia");
    const g2 = await gen();
    await ctx.close();
    const despues = await db(
      `nominas?select=id,nombre,estado&tenant_id=eq.${TENANT_ALFA}&tipo=eq.regalia_pascual&order=created_at`,
    );
    return {
      ok:
        g1 &&
        abre &&
        g2 &&
        despues.length === antes.length + 2 &&
        despues.slice(-1)[0].estado === "borrador",
      detalle: `dos veces "Generar regalía" → ${g1} ${g2} (abre la nómina nueva ${abre}); regalías ${antes.length}→${despues.length} (permite duplicar el mismo año, como el original); "${despues.slice(-1)[0].nombre}" en ${despues.slice(-1)[0].estado}`,
    };
  });

  // ============================== F-037 terminaciones (C3, B-012) ==============================
  await caso("F037-terminacion", "F-037", async () => {
    const ctx = await contexto();
    const page = await ctx.newPage();
    await iniciarSesion(page, correo("admin.alfa"));
    await ir(page, "/nomina/terminaciones");
    await page.getByRole("button", { name: "Nueva terminación" }).click();
    const d = page.getByRole("dialog");
    await elegir(page, d.getByRole("combobox").first(), /Saliente/);
    const rc = page.waitForResponse((r) => r.url().includes("/rpc/calcular_prestaciones"));
    await d.getByRole("button", { name: "Calcular prestaciones" }).click();
    const r = await rc;
    const calc = await r.json().catch(() => ({}));
    const hab = await d.getByRole("button", { name: "Registrar terminación" }).isEnabled();
    const rt = page.waitForResponse((x) => x.url().includes("/rpc/registrar_terminacion"));
    await d.getByRole("button", { name: "Registrar terminación" }).click();
    const rr = await rt;
    const t = await esperarToast(page, "Terminación registrada").catch(() => false);
    await ctx.close();
    const [emp] = await db(
      `empleados?select=estado&tenant_id=eq.${TENANT_ALFA}&apellidos=eq.${encodeURIComponent("Empleado Saliente")}`,
    );
    return {
      ok:
        r.status() === 200 &&
        Number(calc.total) > 0 &&
        hab &&
        rr.status() === 200 &&
        t &&
        emp?.estado === "terminado",
      detalle: `calcular_prestaciones → ${r.status()} (años ${calc.anos_servicio}, preaviso ${calc.preaviso_dias} d, cesantía ${calc.cesantia_dias} d, total ${calc.total}); registrar → ${rr.status()} ${t}; empleado ${emp?.estado} (B-012 corregido en C3)`,
    };
  });

  // ============================== F-038 reportes de nómina ==============================
  await caso("F038-reportes", "F-038", async () => {
    const ctx = await contexto();
    const page = await ctx.newPage();
    await iniciarSesion(page, correo("contador.alfa"));
    await ir(page, "/nomina/reportes");
    const ri = page.waitForResponse((r) => r.url().includes("/rpc/generar_ir3"));
    await page.getByRole("button", { name: "Generar IR-3" }).click();
    const r = await ri;
    const dl = page.waitForEvent("download", { timeout: 15000 }).catch(() => null);
    await page.getByRole("button", { name: /TSS SUIR\+/ }).click();
    const d = await dl;
    await ctx.close();
    return {
      ok: r.status() === 200 && !!d,
      detalle: `generar_ir3 → ${r.status()}; TSS SUIR+ descargado ${d?.suggestedFilename() ?? "no"}`,
    };
  });
}

const { fallos } = resumen(`R3 (${MODO}) contra ${cfg.BASE}`);
await cerrarNavegador();
process.exit(fallos ? 1 : 0);
