// R2 — Réplica verificada: ventas, cobros y DGII (F-011…F-025, F-039, F-040). Solo datos sintéticos.
// Fija el comportamiento ACTUAL, incluidos los fallos conocidos ("conocido: B-xxx"), que se invertirán en la fase B.
// Los detalles contables (asientos, cuentas) ya los cubren las pruebas de base de datos del CI
// (infra/supabase/tests, verificaciones P1–P3); aquí se comprueba el flujo por la interfaz con respuestas reales.
//
// Uso: BASE=… API=… ANON=… SR=… FIXTURES_PW=… [MODO=completo|humo] node r2-ventas-cobros.mjs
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
  db,
  usuarioPorCorreo,
} from "./lib.mjs";

exigir("BASE", "API", "ANON", "PW");
const MODO = process.env.MODO || "completo";
const COMPLETO = MODO === "completo";
if (COMPLETO) exigir("SR");

const dinero = (n) =>
  new Intl.NumberFormat("es-DO", {
    style: "currency",
    currency: "DOP",
    minimumFractionDigits: 2,
  }).format(Number(n));
const hoy = new Date(new Date().toLocaleString("en-US", { timeZone: "America/Santo_Domingo" }));
const mesActual = `${hoy.getFullYear()}-${String(hoy.getMonth() + 1).padStart(2, "0")}`;
const inicioMes = `${mesActual}-01`;
let TENANT_ALFA;
async function tenantDe(usuario) {
  const u = await usuarioPorCorreo(correo(usuario));
  const [p] = await db(`profiles?select=tenant_id&id=eq.${u.id}`);
  return p.tenant_id;
}

/** Elige una opción de un Select de shadcn (combobox) por su texto. */
async function elegir(page, trigger, opcion) {
  await trigger.click();
  await page.getByRole("option", { name: opcion, exact: false }).first().click();
}

// ============================== Lectura (también en modo humo) ==============================
await caso("F015-lista", "F-015", async () => {
  const ctx = await contexto();
  const page = await ctx.newPage();
  await iniciarSesion(page, correo("admin.alfa"));
  const resp = page.waitForResponse(
    (r) => r.url().includes("/rest/v1/facturas") && r.request().method() === "GET",
  );
  await ir(page, "/facturas");
  const r = await resp;
  const filas = await page.locator("tbody tr").count();
  await ctx.close();
  return {
    ok: r.status() === 200 && filas > 0,
    detalle: `GET facturas → ${r.status()}; filas en la lista ${filas}`,
  };
});
await caso("F015-otra-empresa", "F-015", async () => {
  // admin.beta abre por URL una factura de Alfa → "Factura no encontrada"
  const ctx = await contexto();
  const page = await ctx.newPage();
  let id;
  if (cfg.SR) {
    TENANT_ALFA ??= await tenantDe("admin.alfa");
    [{ id }] = await db(`facturas?select=id&tenant_id=eq.${TENANT_ALFA}&limit=1`);
  } else id = process.env.FACTURA_ALFA;
  if (!id) {
    await ctx.close();
    return { ok: true, detalle: "omitido (sin id de factura de Alfa)" };
  }
  await iniciarSesion(page, correo("admin.beta"));
  await ir(page, `/facturas/${id}`);
  const nf = await page
    .getByText("Factura no encontrada")
    .first()
    .waitFor({ timeout: 15000 })
    .then(() => true)
    .catch(() => false);
  await ctx.close();
  return {
    ok: nf,
    detalle: `admin.beta en /facturas/<id de Alfa> → "Factura no encontrada": ${nf}`,
  };
});
await caso("F024-cxc", "F-024", async () => {
  const ctx = await contexto();
  const page = await ctx.newPage();
  await iniciarSesion(page, correo("admin.alfa"));
  const resp = page.waitForResponse((r) => r.url().includes("v_cuentas_por_cobrar"));
  await ir(page, "/cuentas-por-cobrar");
  const r = await resp;
  const datos = await r.json();
  const estados = datos.reduce(
    (a, x) => ((a[x.estado_cobro] = (a[x.estado_cobro] || 0) + 1), a),
    {},
  );
  const tarjetas = await Promise.all(
    ["Al día", "En mora", "Saldadas", "Anuladas"].map((t) => page.getByText(t).first().isVisible()),
  );
  await ctx.close();
  return {
    ok:
      r.status() === 200 &&
      datos.length > 0 &&
      tarjetas.every(Boolean) &&
      datos.every((x) => ["al_dia", "en_mora", "saldado", "anulado"].includes(x.estado_cobro)),
    detalle: `vista → ${r.status()}; ${datos.length} facturas a crédito ${JSON.stringify(estados)}; tarjetas de resumen ${tarjetas.every(Boolean)}`,
  };
});
await caso("F039-dashboard", "F-039", async () => {
  const ctx = await contexto();
  const page = await ctx.newPage();
  const resp = page
    .waitForResponse(
      (r) => r.url().includes("/rest/v1/facturas") && r.url().includes("fecha=gte"),
      { timeout: 30000 },
    )
    .catch(() => null);
  await iniciarSesion(page, correo("admin.alfa"));
  await page.getByText("Ventas del mes").first().waitFor({ timeout: 15000 });
  const r = await resp;
  const mes = r ? await r.json() : [];
  // Ventas del mes = Σ total de las facturas del mes, de cualquier estado (también anuladas y cerradas)
  const ventas = mes.reduce((s, f) => s + Number(f.total || 0), 0);
  const itbis = mes.reduce((s, f) => s + Number(f.itbis || 0), 0);
  const texto = await page.locator("main").innerText();
  const okV = texto.includes(dinero(ventas));
  const okI = texto.includes(dinero(itbis));
  const conAnuladas = mes.some((f) => f.estado === "anulada" || f.estado === "cerrada");
  await ctx.close();
  return {
    ok: !!r && okV && okI,
    detalle: `ventas del mes ${dinero(ventas)} en pantalla ${okV}; ITBIS ${dinero(itbis)} en pantalla ${okI}; incluye anuladas/cerradas del mes ${conAnuladas} (como el original)`,
  };
});
await caso("F040-607-608", "F-040", async () => {
  const ctx = await contexto();
  const page = await ctx.newPage();
  await iniciarSesion(page, correo("admin.alfa"));
  await ir(page, "/reportes");
  await page.getByRole("tab", { name: /607/ }).click();
  const r607 = await page
    .getByText(/comprobantes · Subtotal/)
    .first()
    .innerText({ timeout: 15000 });
  const dl = page.waitForEvent("download", { timeout: 15000 });
  await page
    .getByRole("button", { name: /Exportar TXT DGII/ })
    .first()
    .click();
  const d = await dl;
  const ruta = await d.path();
  const txt = fs.readFileSync(ruta, "utf8");
  const lineas = txt.split("\r\n").filter(Boolean);
  const cab = lineas[0].split("|");
  let esperado = null;
  if (cfg.SR) {
    TENANT_ALFA ??= await tenantDe("admin.alfa");
    const fin = new Date(hoy.getFullYear(), hoy.getMonth() + 1, 1).toISOString().slice(0, 10);
    const fs607 = await db(
      `facturas?select=subtotal,estado&tenant_id=eq.${TENANT_ALFA}&fecha=gte.${inicioMes}&fecha=lt.${fin}&estado=neq.anulada`,
    );
    esperado = {
      n: fs607.length,
      subtotal: fs607.reduce((s, f) => s + Number(f.subtotal), 0),
      cerradas: fs607.filter((f) => f.estado === "cerrada").length,
    };
  }
  await page.getByRole("tab", { name: /608/ }).click();
  const r608 = await page
    .getByText(/comprobantes anulados en el período/)
    .first()
    .innerText({ timeout: 15000 });
  await ctx.close();
  const n = Number(cab[3]);
  const total = Number(cab[4]);
  const ok =
    cab[0] === "607" &&
    lineas.length === n + 1 &&
    (!esperado || (n === esperado.n && Math.abs(total - esperado.subtotal) < 0.01)) &&
    /\r\n/.test(txt);
  return {
    ok,
    detalle: `607: "${r607}"; TXT ${d.suggestedFilename()} cabecera ${cab.slice(0, 5).join("|")}, ${lineas.length - 1} líneas, fin de línea CRLF${esperado ? `; esperado ${esperado.n} comprobantes y Σ subtotal ${esperado.subtotal.toFixed(2)} (incluye ${esperado.cerradas} cerradas)` : ""}; 608: "${r608}"`,
  };
});
await caso("F040-agente-606", "F-040", async () => {
  const ctx = await contexto();
  const page = await ctx.newPage();
  await iniciarSesion(page, correo("agente.alfa"));
  await ir(page, "/reportes");
  await page.getByRole("tab", { name: /606/ }).click();
  const r = await page
    .getByText(/comprobantes · Subtotal/)
    .first()
    .innerText({ timeout: 15000 });
  await ctx.close();
  return {
    ok: /^0 comprobantes/.test(r),
    detalle: `agente → 606 "${r}" (sin acceso a gastos por RLS, sin aviso; como el original)`,
  };
});

if (COMPLETO) {
  TENANT_ALFA ??= await tenantDe("admin.alfa");
  const SUF = Date.now().toString(36);

  // ============================== F-011 clientes ==============================
  await caso("F011-clientes", "F-011", async () => {
    const ctx = await contexto();
    const page = await ctx.newPage();
    await iniciarSesion(page, correo("admin.alfa"));
    await ir(page, "/clientes");
    // endpoint de webhook activo para ver el efecto del disparador
    await db("webhook_endpoints", {
      method: "POST",
      headers: { prefer: "return=minimal" },
      body: JSON.stringify({
        tenant_id: TENANT_ALFA,
        url: "https://receptor.ingresaas-sintetico.test/wh",
        secret: "sint-" + SUF,
        events: ["*"],
        active: true,
      }),
    });
    const whAntes = (await db(`webhook_deliveries?select=id&tenant_id=eq.${TENANT_ALFA}`)).length;
    const abrir = async () => {
      await page.getByRole("button", { name: "Nuevo cliente" }).click();
      await page.locator("#cliente-documento").waitFor();
    };
    await abrir();
    await page.getByRole("button", { name: /^Guardar$/ }).click();
    const v1 = await esperarToast(page, "Razón social y documento obligatorios").catch(() => false);
    await page.fill("#cliente-documento", "12345");
    await page.fill("#cliente-razon-social", "[SINT] Cliente R2");
    await page.getByRole("button", { name: /^Guardar$/ }).click();
    const v2 = await esperarToast(page, "Documento con formato inválido").catch(() => false);
    const doc = "1" + String(Date.now()).slice(-8);
    await page.fill("#cliente-documento", doc);
    await page.fill("#cliente-email", "cliente.r2@ingresaas-sintetico.test");
    const rIns = page.waitForResponse(
      (r) => r.url().includes("/rest/v1/clientes") && r.request().method() === "POST",
    );
    await page.getByRole("button", { name: /^Guardar$/ }).click();
    const ins = await rIns;
    const v3 = await esperarToast(page, "Cliente creado").catch(() => false);
    await page.waitForTimeout(800);
    await abrir();
    await page.fill("#cliente-documento", doc);
    await page.fill("#cliente-razon-social", "[SINT] Duplicado R2");
    await page.getByRole("button", { name: /^Guardar$/ }).click();
    const v4 = await esperarToast(page, "clientes_tenant_id_documento_key").catch(() => false);
    await page.keyboard.press("Escape");
    await page.waitForTimeout(500);
    await page.fill("#clientes-search", doc);
    await page.waitForTimeout(500);
    await page.getByRole("button", { name: "Editar cliente" }).first().click();
    await page.fill("#cliente-razon-social", "[SINT] Cliente R2 editado");
    const rUpd = page.waitForResponse(
      (r) => r.url().includes("/rest/v1/clientes") && r.request().method() === "PATCH",
    );
    await page.getByRole("button", { name: /^Actualizar$/ }).click();
    const upd = await rUpd;
    const v5 = await esperarToast(page, "Cliente actualizado").catch(() => false);
    await page.waitForTimeout(1500);
    const [cli] = await db(
      `clientes?select=razon_social&tenant_id=eq.${TENANT_ALFA}&documento=eq.${doc}`,
    );
    const whDespues = await db(
      `webhook_deliveries?select=event_type&tenant_id=eq.${TENANT_ALFA}&order=created_at`,
    );
    const eventos = whDespues.slice(whAntes).map((x) => x.event_type);
    await ctx.close();
    // el agente: la UI muestra el botón, la RLS lo rechaza con el error crudo
    const ctx2 = await contexto();
    const p2 = await ctx2.newPage();
    await iniciarSesion(p2, correo("agente.alfa"));
    await ir(p2, "/clientes");
    await p2.getByRole("button", { name: "Nuevo cliente" }).click();
    await p2.fill("#cliente-documento", "2" + String(Date.now()).slice(-8));
    await p2.fill("#cliente-razon-social", "[SINT] Intento agente");
    await p2.getByRole("button", { name: /^Guardar$/ }).click();
    const v6 = await esperarToast(p2, "row-level security").catch(() => false);
    await ctx2.close();
    const ok =
      v1 &&
      v2 &&
      ins.status() === 201 &&
      v3 &&
      v4 &&
      upd.status() < 300 &&
      v5 &&
      cli?.razon_social === "[SINT] Cliente R2 editado" &&
      eventos.includes("cliente.created") &&
      eventos.includes("cliente.updated") &&
      v6;
    return {
      ok,
      detalle: `vacío ${v1}; formato ${v2}; alta → ${ins.status()} ${v3}; duplicado (error crudo) ${v4}; edición → ${upd.status()} ${v5}; webhooks ${JSON.stringify(eventos)}; agente rechazado por RLS ${v6} (conocido: B-022)`,
    };
  });

  // ============================== F-012 productos e inventario ==============================
  await caso("F012-productos", "F-012", async () => {
    const ctx = await contexto();
    const page = await ctx.newPage();
    await iniciarSesion(page, correo("agente.alfa"));
    await ir(page, "/productos");
    const nombre = "[SINT] Producto R2 " + SUF;
    await page.getByRole("button", { name: "Nuevo producto" }).click();
    const dlg = page.getByRole("dialog");
    await dlg.getByRole("button", { name: /^Guardar$/ }).click();
    const v1 = await esperarToast(page, "El nombre es obligatorio").catch(() => false);
    await dlg.locator("input").nth(2).fill(nombre); // Nombre (después de Código y Unidad)
    await dlg.locator('input[type="number"]').nth(0).fill("250"); // Precio
    await dlg.locator('input[type="number"]').nth(1).fill("10"); // Stock inicial
    const rIns = page.waitForResponse(
      (r) => r.url().includes("/rest/v1/productos") && r.request().method() === "POST",
    );
    await dlg.getByRole("button", { name: /^Guardar$/ }).click();
    const ins = await rIns;
    const v2 = await esperarToast(page, "Producto creado").catch(() => false);
    await page.waitForTimeout(1000);
    const fila = page.locator("tr").filter({ hasText: nombre }).first();
    const mov = async (titulo, cant) => {
      await fila.locator(`button[title="${titulo}"]`).click();
      const d = page.getByRole("dialog");
      await d.locator('input[type="number"]').fill(String(cant));
      const rr = page.waitForResponse((r) => r.url().includes("registrar_movimiento_inventario"));
      await d.getByRole("button", { name: "Registrar" }).click();
      const x = await rr;
      const t = await esperarToast(page, "Movimiento registrado").catch(() => false);
      await page.waitForTimeout(800);
      return x.status() === 200 && t;
    };
    const e1 = await mov("Entrada", 5);
    const s1 = await mov("Salida", 20);
    const [p] = await db(
      `productos?select=id,stock&tenant_id=eq.${TENANT_ALFA}&nombre=eq.${encodeURIComponent(nombre)}`,
    );
    const movs = await db(
      `movimientos_inventario?select=tipo,cantidad&producto_id=eq.${p.id}&order=created_at`,
    );
    await ctx.close();
    return {
      ok:
        v1 && ins.status() === 201 && v2 && e1 && s1 && Number(p.stock) === -5 && movs.length === 2,
      detalle: `agente crea producto (RLS lo permite) → ${ins.status()} ${v2}; validación nombre ${v1}; entrada 5 ${e1}; salida 20 ${s1}; stock ${p.stock} (puede quedar negativo; conocido: B-022); movimientos ${JSON.stringify(movs.map((m) => m.tipo + ":" + m.cantidad))} (el stock inicial no deja movimiento)`,
    };
  });

  // ============================== F-013 emitir factura ==============================
  async function emitir(
    page,
    {
      condicion = "contado",
      ncf = "B02",
      cliente = /\[SINT\]/,
      desc = "[SINT] Servicio R2",
      cant = 2,
      precio = 500,
      inicial = 0,
      cuotas = 0,
    } = {},
  ) {
    await ir(page, "/facturas/nueva");
    await elegir(page, page.locator("#fac-cliente"), cliente);
    await elegir(page, page.locator("#fac-tipo-ncf"), ncf);
    if (condicion === "credito") await elegir(page, page.locator("#fac-condicion"), "Crédito");
    await page.getByPlaceholder("Descripción").first().fill(desc);
    await page.getByPlaceholder("Cant").first().fill(String(cant));
    await page.getByPlaceholder("Precio").first().fill(String(precio));
    if (inicial)
      await page
        .getByText("Pago inicial (opcional)")
        .locator("xpath=following::input[1]")
        .fill(String(inicial));
    if (cuotas) {
      await page.getByText("Dividir en…").click();
      await page
        .getByRole("option", { name: new RegExp(`^${cuotas}\\b`) })
        .first()
        .click();
    }
    const rpc = page.waitForResponse((r) => r.url().includes("/rpc/crear_factura"));
    await page.getByRole("button", { name: "Guardar factura" }).click();
    return rpc;
  }
  await caso("F013-validacion", "F-013", async () => {
    const ctx = await contexto();
    const page = await ctx.newPage();
    await iniciarSesion(page, correo("admin.alfa"));
    await ir(page, "/facturas/nueva");
    await page.getByRole("button", { name: "Guardar factura" }).click();
    const v = await esperarToast(page, "Selecciona un cliente").catch(() => false);
    await ctx.close();
    return { ok: v, detalle: `sin cliente → "Selecciona un cliente" ${v}` };
  });
  await caso("F013-contado", "F-013", async () => {
    const ctx = await contexto();
    const page = await ctx.newPage();
    await iniciarSesion(page, correo("agente.alfa"));
    const desc = "[SINT] Contado R2 " + SUF;
    const r = await emitir(page, { desc });
    const id = await r.json();
    const t = await esperarToast(page, "Factura creada con NCF asignado").catch(() => false);
    await page.waitForURL((u) => u.pathname === "/facturas", { timeout: 15000 }).catch(() => {});
    await page.waitForTimeout(1500);
    const [f] = await db(
      `facturas?select=ncf,estado,monto_pagado,subtotal,itbis,total,asiento_id,fecha_vencimiento&id=eq.${id}`,
    );
    const wh = await db(
      `webhook_deliveries?select=event_type&tenant_id=eq.${TENANT_ALFA}&payload->>id=eq.${id}`,
    );
    await ctx.close();
    const ok =
      r.status() === 200 &&
      t &&
      /^B02\d{8}$/.test(f.ncf) &&
      f.estado === "pagada" &&
      Number(f.monto_pagado) === 0 &&
      Number(f.subtotal) === 1000 &&
      Number(f.itbis) === 180 &&
      Number(f.total) === 1180 &&
      !!f.asiento_id &&
      f.fecha_vencimiento === null;
    return {
      ok,
      detalle: `agente emite → ${r.status()} ${t}; NCF ${f.ncf}; ${f.estado} con monto_pagado ${f.monto_pagado}; ${f.subtotal}+${f.itbis}=${f.total}; asiento ${!!f.asiento_id}; vencimiento ${f.fecha_vencimiento}; webhooks ${JSON.stringify(wh.map((x) => x.event_type))} (factura.updated espurio, B-023)`,
    };
  });
  await caso("F013-credito-inicial", "F-013", async () => {
    const ctx = await contexto();
    const page = await ctx.newPage();
    await iniciarSesion(page, correo("admin.alfa"));
    const desc = "[SINT] Crédito R2 " + SUF;
    const pago = page
      .waitForResponse((r) => r.url().includes("/rpc/registrar_cobro"), { timeout: 30000 })
      .catch(() => null);
    const r = await emitir(page, {
      condicion: "credito",
      ncf: "B01",
      desc,
      cant: 1,
      precio: 3000,
      inicial: 540,
      cuotas: 2,
    });
    const id = await r.json();
    const p = await pago;
    const t = await esperarToast(page, "y pago inicial registrado").catch(() => false);
    await page.waitForTimeout(1500);
    const [f] = await db(
      `facturas?select=ncf,estado,monto_pagado,total,fecha_vencimiento&id=eq.${id}`,
    );
    const cuotas = await db(
      `factura_cuotas?select=numero_cuota,monto&factura_id=eq.${id}&order=numero_cuota`,
    );
    const cobros = await db(`cobros?select=id,monto,asiento_id&factura_id=eq.${id}`);
    await ctx.close();
    const suma = cuotas.reduce((s, c) => s + Number(c.monto), 0);
    const ok =
      r.status() === 200 &&
      p?.status() === 200 &&
      t &&
      /^B01\d{8}$/.test(f.ncf) &&
      f.estado === "pendiente" &&
      cuotas.length === 2 &&
      Math.abs(suma - (Number(f.total) - 540)) < 0.06 &&
      cobros.length === 1 &&
      Number(cobros[0].monto) === 540 &&
      !!cobros[0].asiento_id &&
      Number(f.monto_pagado) === 540 &&
      !!f.fecha_vencimiento;
    return {
      ok,
      detalle: `crédito con 2 cuotas y pago inicial 540 → crear_factura ${r.status()}; registrar_cobro (4 parámetros) → HTTP ${p?.status()} (B-032 corregido en C2a); aviso "pago inicial registrado" ${t}; cobro ${cobros[0]?.monto} con asiento ${!!cobros[0]?.asiento_id}; pagado ${f.monto_pagado}; NCF ${f.ncf} ${f.estado}; cuotas ${cuotas.length} suman ${suma.toFixed(2)} de ${(Number(f.total) - 540).toFixed(2)}; cobros ${cobros.length}; vencimiento ${f.fecha_vencimiento}`,
    };
  });

  // ============================== F-014 editar factura (C2a: funciona) ==============================
  await caso("F014-editar", "F-014", async () => {
    const [f] = await db(
      `facturas?select=id,total,cliente_id&tenant_id=eq.${TENANT_ALFA}&estado=eq.pagada&condicion_pago=eq.contado&order=created_at.desc&limit=1`,
    );
    const ctx = await contexto();
    const page = await ctx.newPage();
    await iniciarSesion(page, correo("admin.alfa"));
    await ir(page, `/facturas/nueva?id=${f.id}`);
    await page.getByPlaceholder("Precio").first().waitFor({ timeout: 15000 });
    await page.waitForTimeout(1000);
    await page.getByPlaceholder("Precio").first().fill("777");
    const rr = page.waitForResponse((r) => r.url().includes("/rpc/actualizar_factura"));
    await page.getByRole("button", { name: "Guardar factura" }).click();
    const r = await rr;
    const t = await esperarToast(page, "Factura actualizada").catch(() => false);
    await page.waitForTimeout(1000);
    const [f2] = await db(`facturas?select=total,asiento_id,factura_lineas(total)&id=eq.${f.id}`);
    await ctx.close();
    const lineas = await db(`asiento_lineas?select=debito,credito&asiento_id=eq.${f2.asiento_id}`);
    const cuadra =
      lineas.length > 0 &&
      Math.abs(lineas.reduce((x, l) => x + Number(l.debito) - Number(l.credito), 0)) < 0.01;
    return {
      ok:
        r.status() < 300 &&
        t &&
        Number(f2.total) !== Number(f.total) &&
        f2.factura_lineas.every((l) => Number(l.total) > 0) &&
        cuadra,
      detalle: `actualizar_factura → HTTP ${r.status()} "Factura actualizada" ${t}; total ${f.total}→${f2.total}; líneas con total ${f2.factura_lineas.every((l) => Number(l.total) > 0)}; asiento nuevo cuadrado ${cuadra} (B-024 corregido en C2a)`,
    };
  });

  // ============================== F-016 anular y cerrar ==============================
  await caso("F016-anular-cerrar", "F-016", async () => {
    // C1b (B-014, ADR-017): el agente emite pero ya no puede anular ni cerrar; el contador sí
    const ctx = await contexto();
    const page = await ctx.newPage();
    await iniciarSesion(page, correo("agente.alfa"));
    const r1 = await emitir(page, { desc: "[SINT] Para anular " + SUF });
    const idA = await r1.json();
    await page.waitForTimeout(1500);
    const r2 = await emitir(page, {
      condicion: "credito",
      desc: "[SINT] Para cerrar " + SUF,
      cant: 1,
      precio: 1000,
    });
    const idC = await r2.json();
    await page.waitForTimeout(1500);
    const accion = async (pg, id, boton, toastTxt, rpc) => {
      await ir(pg, `/facturas/${id}`);
      await pg.getByRole("button", { name: boton, exact: true }).first().click();
      await pg.getByRole("dialog").getByRole("button", { name: boton, exact: true }).click();
      const corto = await esperarToast(pg, "Motivo requerido").catch(() => false);
      await pg.getByPlaceholder("Motivo…").fill("[SINT] motivo de prueba R2");
      const rr = pg.waitForResponse((r) => r.url().includes(`/rpc/${rpc}`));
      await pg.getByRole("dialog").getByRole("button", { name: boton, exact: true }).click();
      const x = await rr;
      const t = await esperarToast(pg, toastTxt).catch(() => false);
      await pg.waitForTimeout(800);
      return { corto, http: x.status(), t };
    };
    const ag = await accion(page, idA, "Anular", "Sin permiso", "anular_factura");
    const [tras] = await db(`facturas?select=estado&id=eq.${idA}`);
    await ctx.close();
    const ctx2 = await contexto();
    const p2 = await ctx2.newPage();
    await iniciarSesion(p2, correo("contador.alfa"));
    const a = await accion(p2, idA, "Anular", "Factura anulada", "anular_factura");
    const c = await accion(p2, idC, "Cerrar", "Factura cerrada", "cerrar_factura");
    const [fa] = await db(`facturas?select=estado,motivo_estado,ncf&id=eq.${idA}`);
    const [fc] = await db(`facturas?select=estado&id=eq.${idC}`);
    const reversion = await db(
      `asientos_contables?select=concepto&tenant_id=eq.${TENANT_ALFA}&concepto=like.${encodeURIComponent("Anulación factura " + fa.ncf + "*")}`,
    );
    const asientosC = await db(`asientos_contables?select=id&origen_id=eq.${idC}`);
    await ctx2.close();
    return {
      ok:
        ag.http >= 400 &&
        ag.t &&
        tras.estado !== "anulada" &&
        a.corto &&
        a.http < 300 &&
        a.t &&
        fa.estado === "anulada" &&
        reversion.length === 1 &&
        c.http < 300 &&
        c.t &&
        fc.estado === "cerrada" &&
        asientosC.length === 1,
      detalle: `agente intenta anular → ${ag.http} "Sin permiso" ${ag.t}, estado sigue ${tras.estado} (C1b, B-014); contador anula: motivo vacío rechazado ${a.corto}, → ${a.http} ${a.t}, estado ${fa.estado}, asiento de reversión ${reversion.length}; cierra → ${c.http} ${c.t}, estado ${fc.estado}, asientos de la cerrada ${asientosC.length} (sin asiento de cierre)`,
    };
  });

  // ============================== F-017 / F-018 cotizaciones y conversión ==============================
  await caso("F017-F018-cotizacion", "F-017", async () => {
    const ctx = await contexto();
    const page = await ctx.newPage();
    await iniciarSesion(page, correo("admin.alfa"));
    await ir(page, "/cotizaciones/nueva");
    await elegir(page, page.getByRole("combobox").first(), /\[SINT\]/);
    // línea con producto que controla inventario (C2c, B-029: la conversión descuenta stock)
    await page.getByText("Elegir producto…").first().click();
    await page
      .getByRole("option", { name: /Producto con ITBIS 18%/ })
      .first()
      .click();
    const filaLinea = page
      .getByPlaceholder("Descripción")
      .first()
      .locator("xpath=ancestor::div[contains(@class,'grid')][1]");
    await filaLinea.locator('input[type="number"]').nth(0).fill("3");
    const rc = page.waitForResponse((r) => r.url().includes("/rpc/crear_cotizacion"));
    await page.getByRole("button", { name: "Guardar cotización" }).click();
    const rcot = await rc;
    const idCot = await rcot.json();
    const t1 = await esperarToast(page, "Cotización creada").catch(() => false);
    const [cot] = await db(`cotizaciones?select=numero,estado&id=eq.${idCot}`);
    const [lin] = await db(`cotizacion_lineas?select=producto_id&cotizacion_id=eq.${idCot}`);
    // C2c (B-029): crear_cotizacion guarda producto_id. Se mide el stock del producto elegido.
    const prodQ = `productos?select=stock&tenant_id=eq.${TENANT_ALFA}&nombre=eq.${encodeURIComponent("[SINT] Producto con ITBIS 18%")}`;
    const stock0 = (await db(prodQ))[0]?.stock;
    await ir(page, "/cotizaciones");
    const fila = page.locator("tr").filter({ hasText: cot.numero }).first();
    for (const b of ["Enviar", "Aprobar"]) {
      await fila.getByRole("button", { name: b }).click();
      await esperarToast(page, "Estado actualizado").catch(() => false);
      await page.waitForTimeout(800);
    }
    const [aprob] = await db(`cotizaciones?select=estado&id=eq.${idCot}`);
    const rf = page.waitForResponse((r) => r.url().includes("/rpc/convertir_cotizacion_a_factura"));
    // C2c: diálogo con tipo NCF y condición (B01 a crédito)
    await fila.getByRole("button", { name: "Facturar" }).click();
    const dlg = page.getByRole("dialog");
    await elegir(page, dlg.getByRole("combobox").nth(0), /^B01/);
    await elegir(page, dlg.getByRole("combobox").nth(1), /^Crédito/);
    await dlg.getByRole("button", { name: "Emitir factura" }).click();
    const rconv = await rf;
    const t2 = await esperarToast(page, "Cotización convertida a factura").catch(() => false);
    await page.waitForTimeout(1000);
    const [conv] = await db(`cotizaciones?select=estado,factura_id&id=eq.${idCot}`);
    const [fac] = conv.factura_id
      ? await db(
          `facturas?select=ncf,condicion_pago,estado,fecha,fecha_vencimiento&id=eq.${conv.factura_id}`,
        )
      : [{}];
    const stock1 = (await db(prodQ))[0]?.stock;
    await ctx.close();
    const ok =
      rcot.status() === 200 &&
      t1 &&
      /^COT-\d{6}$/.test(cot.numero) &&
      cot.estado === "borrador" &&
      aprob.estado === "aprobada" &&
      rconv.status() === 200 &&
      t2 &&
      conv.estado === "convertida" &&
      /^B01\d{8}$/.test(fac.ncf) &&
      fac.condicion_pago === "credito" &&
      fac.estado === "pendiente" &&
      !!fac.fecha_vencimiento &&
      lin &&
      lin.producto_id !== null &&
      stock0 != null &&
      Number(stock0) - Number(stock1) === 3;
    return {
      ok,
      detalle: `crear → ${rcot.status()} ${t1} ${cot.numero} (${cot.estado}); Enviar+Aprobar → ${aprob.estado}; Facturar → ${rconv.status()} ${t2}; cotización ${conv.estado}; factura ${fac.ncf} ${fac.condicion_pago} ${fac.estado}; vence ${fac.fecha_vencimiento}; línea con producto ${lin?.producto_id !== null}; stock del producto ${stock0} → ${stock1} (descuenta 3, B-029 corregido en C2c)`,
    };
  });

  // ============================== F-019 conduces ==============================
  await caso("F019-conduce", "F-019", async () => {
    const [f] = await db(
      `facturas?select=id&tenant_id=eq.${TENANT_ALFA}&estado=eq.pagada&order=created_at&limit=1`,
    );
    const ctx = await contexto();
    const page = await ctx.newPage();
    await iniciarSesion(page, correo("admin.alfa"));
    await ir(page, `/facturas/${f.id}`);
    const rr = page.waitForResponse((r) => r.url().includes("/rpc/crear_conduce_desde_factura"));
    await page.getByRole("button", { name: /Crear conduce/ }).click();
    const r = await rr;
    const idCon = await r.json();
    const t = await esperarToast(page, "Conduce creado en borrador").catch(() => false);
    await page
      .waitForURL((u) => u.pathname.startsWith("/conduces/nueva"), { timeout: 15000 })
      .catch(() => {});
    const enEdicion = new URL(page.url()).pathname.startsWith("/conduces/nueva");
    const [con] = await db(`conduces?select=numero,estado,factura_id&id=eq.${idCon}`);
    await ir(page, "/conduces");
    const fila = page.locator("tr").filter({ hasText: con.numero }).first();
    const rs = page.waitForResponse((x) => x.url().includes("/rpc/cambiar_estado_conduce"));
    await fila.getByRole("button", { name: /Despachar/ }).click();
    const s = await rs;
    const t2 = await esperarToast(page, "Estado actualizado").catch(() => false);
    await page.waitForTimeout(800);
    const [con2] = await db(`conduces?select=estado&id=eq.${idCon}`);
    await ctx.close();
    return {
      ok:
        r.status() === 200 &&
        t &&
        enEdicion &&
        /^CON-\d{6}$/.test(con.numero) &&
        con.estado === "borrador" &&
        con.factura_id === f.id &&
        s.status() < 300 &&
        t2 &&
        con2.estado === "despachado",
      detalle: `desde factura → ${r.status()} ${t}; abre /conduces/nueva ${enEdicion}; ${con.numero} (${con.estado}) ligado a la factura ${con.factura_id === f.id}; Despachar → ${s.status()} ${t2} → ${con2.estado}`,
    };
  });

  // ============================== F-020 recurrentes ==============================
  await caso("F020-recurrentes", "F-020", async () => {
    const tBeta = await tenantDe("admin.beta");
    // preparación: una plantilla de Beta vencida hoy, para ver si la arrastra el botón pulsado por Alfa
    const [cliB] = await db(`clientes?select=id&tenant_id=eq.${tBeta}&limit=1`);
    await db("facturas_recurrentes", {
      method: "POST",
      headers: { prefer: "return=minimal" },
      body: JSON.stringify({
        tenant_id: tBeta,
        nombre: "[SINT] Plantilla Beta R2",
        cliente_id: cliB.id,
        activo: true,
        proxima_emision: hoy.toISOString().slice(0, 10),
      }),
    });
    const antesBeta = await db(
      `facturas_recurrentes?select=id,proxima_emision&tenant_id=eq.${tBeta}&activo=eq.true&proxima_emision=lte.${hoy.toISOString().slice(0, 10)}`,
    );
    TENANT_ALFA ??= await tenantDe("admin.alfa");
    // C2d (B-031): una plantilla de Alfa vencida hoy, con una línea; el botón debe emitir su factura
    const [cliA] = await db(`clientes?select=id&tenant_id=eq.${TENANT_ALFA}&limit=1`);
    const [recA] = await db("facturas_recurrentes", {
      method: "POST",
      headers: { prefer: "return=representation" },
      body: JSON.stringify({
        tenant_id: TENANT_ALFA,
        nombre: "[SINT] Plantilla Alfa R2",
        cliente_id: cliA.id,
        activo: true,
        proxima_emision: hoy.toISOString().slice(0, 10),
      }),
    });
    await db("factura_recurrente_lineas", {
      method: "POST",
      headers: { prefer: "return=minimal" },
      body: JSON.stringify({
        tenant_id: TENANT_ALFA,
        recurrente_id: recA.id,
        descripcion: "[SINT] servicio recurrente",
        cantidad: 1,
        precio: 1000,
        tasa_itbis: 18,
      }),
    });
    const facAntes = (await db(`facturas?select=id`)).length;
    const ctx = await contexto();
    const page = await ctx.newPage();
    await iniciarSesion(page, correo("admin.alfa"));
    const rl = page.waitForResponse(
      (r) => r.url().includes("/rest/v1/facturas_recurrentes") && r.request().method() === "GET",
    );
    await ir(page, "/recurrentes");
    const lista = await rl;
    const vacia = await page
      .getByText("Sin plantillas recurrentes")
      .first()
      .isVisible()
      .catch(() => false);
    const rg = page.waitForResponse((r) => r.url().includes("/rpc/generar_facturas_recurrentes"));
    await page.getByRole("button", { name: "Ejecutar pendientes" }).click();
    const g = await rg;
    const n = await g.json();
    const t = await esperarToast(page, "emitida").catch(() => false);
    await page.waitForTimeout(1000);
    const facDespues = (await db(`facturas?select=id`)).length;
    const [recA2] = await db(
      `facturas_recurrentes?select=ultima_factura_id,proxima_emision,ultimo_error&id=eq.${recA.id}`,
    );
    const despuesBeta = antesBeta.length
      ? await db(`facturas_recurrentes?select=id,proxima_emision&id=eq.${antesBeta[0].id}`)
      : [];
    await ctx.close();
    const avanzoBeta =
      antesBeta.length > 0 && despuesBeta[0]?.proxima_emision !== antesBeta[0].proxima_emision;
    return {
      ok:
        lista.status() === 200 &&
        !vacia &&
        g.status() === 200 &&
        n >= 1 &&
        t &&
        facDespues === facAntes + n &&
        !!recA2.ultima_factura_id &&
        !recA2.ultimo_error &&
        antesBeta.length > 0 &&
        !avanzoBeta,
      detalle: `lista → HTTP ${lista.status()} con plantillas (vacía ${vacia}; B-016 corregido en C2b); Ejecutar pendientes → ${g.status()}, ${n} plantillas, aviso ${t}; facturas ${facAntes}→${facDespues}, plantilla de Alfa con factura ${!!recA2.ultima_factura_id} y próxima ${recA2.proxima_emision} (B-031 corregido en C2d); plantilla de Beta avanzada desde Alfa ${avanzoBeta} (B-020 corregido en C1b: ya no)`,
    };
  });

  // ============================== F-021 / F-022 / F-023 cobros ==============================
  await caso("F021-F023-cobro", "F-021", async () => {
    const ctx = await contexto();
    const page = await ctx.newPage();
    await iniciarSesion(page, correo("admin.alfa"));
    const r0 = await emitir(page, {
      condicion: "credito",
      desc: "[SINT] Para cobrar " + SUF,
      cant: 1,
      precio: 2000,
    });
    const idF = await r0.json();
    await page.waitForTimeout(1500);
    const [f] = await db(`facturas?select=ncf,total&id=eq.${idF}`);
    await ir(page, "/cobros");
    const fila = page.locator("tr").filter({ hasText: f.ncf }).first();
    await fila.getByRole("button", { name: "Cobrar" }).click();
    const dlg = page.getByRole("dialog");
    await dlg.locator('input[type="number"]').fill("1000");
    const rr = page.waitForResponse((r) => r.url().includes("/rpc/registrar_cobro"));
    await dlg.getByRole("button", { name: "Registrar cobro" }).click();
    const r = await rr;
    const t = await esperarToast(page, "Cobro registrado").catch(() => false);
    const recibo = await page
      .getByText("Recibo de pago")
      .first()
      .waitFor({ timeout: 10000 })
      .then(() => true)
      .catch(() => false);
    await page.keyboard.press("Escape");
    await page.waitForTimeout(1000);
    const [f1] = await db(`facturas?select=estado,monto_pagado&id=eq.${idF}`);
    const [cobro] = await db(`cobros?select=id,estado,asiento_id&factura_id=eq.${idF}`);
    // recibo F-023: la ruta /cobros/<id> cuelga de /cobros, que no renderiza rutas hijas (sin <Outlet />):
    // la dirección cambia pero se sigue viendo la lista (igual en la captura de referencia de la Capa 1). B-066.
    await ir(page, `/cobros/${cobro.id}`);
    const pag = await page
      .getByText("Registra pagos de facturas pendientes")
      .first()
      .waitFor({ timeout: 15000 })
      .then(() => true)
      .catch(() => false);
    const reciboVisible = await page
      .getByText("Recibo no encontrado")
      .first()
      .isVisible()
      .catch(() => false);
    // PDF del recibo desde la lista (acordeón de la factura)
    await page
      .getByRole("button", { name: new RegExp(f.ncf) })
      .first()
      .click();
    const dl = page.waitForEvent("download", { timeout: 15000 }).catch(() => null);
    await page
      .locator('[role="region"]')
      .filter({ hasText: /Activo/ })
      .first()
      .getByRole("button")
      .nth(1)
      .click();
    const d = await dl;
    await ctx.close();
    return {
      ok:
        r.status() === 200 &&
        t &&
        recibo &&
        f1.estado === "pendiente" &&
        Number(f1.monto_pagado) === 1000 &&
        cobro.estado === "activo" &&
        !!cobro.asiento_id &&
        pag &&
        !!d,
      detalle: `cobrar 1000 de ${f.total} → registrar_cobro (6 parámetros) ${r.status()} ${t}; diálogo de recibo ${recibo}; factura ${f1.estado} pagado ${f1.monto_pagado}; cobro ${cobro.estado} con asiento ${!!cobro.asiento_id}; /cobros/<id> sigue mostrando la lista ${pag && !reciboVisible} (conocido: B-066); PDF del recibo ${d?.suggestedFilename()}`,
    };
  });
  await caso("F022-editar-anular", "F-022", async () => {
    const [c] = await db(
      `cobros?select=id,monto,factura_id,facturas(ncf)&tenant_id=eq.${TENANT_ALFA}&estado=eq.activo&order=created_at.desc&limit=1`,
    );
    const ctx = await contexto();
    const page = await ctx.newPage();
    await iniciarSesion(page, correo("admin.alfa"));
    await ir(page, "/cobros");
    await page
      .getByRole("button", { name: new RegExp(c.facturas.ncf) })
      .first()
      .click();
    const filas = () =>
      page
        .locator('[role="region"]')
        .filter({ hasText: c.facturas.ncf.slice(0, 3) })
        .first()
        .locator("div, tr")
        .filter({ has: page.getByRole("button", { name: /Editar/ }) })
        .last();
    await page
      .getByRole("region")
      .getByRole("button", { name: /Editar/ })
      .first()
      .click();
    const d = page.getByRole("dialog");
    await d.locator('input[type="number"]').fill(String(Number(c.monto) - 100));
    const re = page.waitForResponse((r) => r.url().includes("/rpc/editar_cobro"));
    await d.getByRole("button", { name: "Guardar cambios" }).click();
    const e = await re;
    const t1 = await esperarToast(page, "Cobro actualizado").catch(() => false);
    await page.waitForTimeout(1000);
    const [ce] = await db(`cobros?select=monto,asiento_id&id=eq.${c.id}`);
    await page
      .getByRole("region")
      .getByRole("button", { name: /Anular/ })
      .first()
      .click();
    const d2 = page.getByRole("dialog");
    await d2.locator("textarea").fill("[SINT] anulación de prueba R2");
    const ra = page.waitForResponse((r) => r.url().includes("/rpc/anular_cobro"));
    await d2.getByRole("button", { name: "Confirmar anulación" }).click();
    const a = await ra;
    const t2 = await esperarToast(page, "Cobro anulado").catch(() => false);
    await page.waitForTimeout(1000);
    const [ca] = await db(`cobros?select=estado&id=eq.${c.id}`);
    const [fa] = await db(`facturas?select=estado,monto_pagado&id=eq.${c.factura_id}`);
    await ctx.close();
    return {
      ok:
        e.status() < 300 &&
        t1 &&
        Number(ce.monto) === Number(c.monto) - 100 &&
        !!ce.asiento_id &&
        a.status() < 300 &&
        t2 &&
        ca.estado === "anulado",
      detalle: `editar → ${e.status()} ${t1}; monto ${c.monto}→${ce.monto}; asiento recreado tras editar ${!!ce.asiento_id} (B-021 corregido en C2a); anular → ${a.status()} ${t2}; cobro ${ca.estado}; factura ${fa.estado} pagado ${fa.monto_pagado}`,
    };
  });

  // ============================== F-015 PDF y correo ==============================
  await caso("F015-pdf-correo", "F-015", async () => {
    const [f] = await db(
      `facturas?select=id,ncf&tenant_id=eq.${TENANT_ALFA}&estado=eq.pagada&order=created_at.desc&limit=1`,
    );
    const ctx = await contexto();
    const page = await ctx.newPage();
    await iniciarSesion(page, correo("admin.alfa"));
    await ir(page, "/facturas");
    const fila = page.locator("tr").filter({ hasText: f.ncf }).first();
    const dl = page.waitForEvent("download", { timeout: 20000 }).catch(() => null);
    await fila.getByRole("button", { name: /PDF/ }).click();
    const d = await dl;
    await fila.getByRole("button", { name: /Email/ }).click();
    const dlg = page.getByRole("dialog");
    await dlg.locator('input[type="email"]').fill("destino.r2@ingresaas-sintetico.test");
    const rs = page.waitForResponse((r) => r.url().includes("/api/email/transactional/send"));
    await dlg
      .getByRole("button")
      .filter({ hasText: /Enviar/ })
      .last()
      .click();
    const s = await rs;
    const body = await s.json().catch(() => ({}));
    const t = await esperarToast(page, "Factura enviada por correo").catch(() => false);
    const log = await db(
      `email_send_log?select=status&template_name=eq.factura&recipient_email=eq.destino.r2@ingresaas-sintetico.test`,
    );
    await ctx.close();
    return {
      ok:
        d?.suggestedFilename() === `${f.ncf}.pdf` &&
        s.status() === 200 &&
        body.queued === true &&
        t &&
        log.some((l) => l.status === "pending"),
      detalle: `PDF ${d?.suggestedFilename()}; correo → ${s.status()} ${JSON.stringify(body)} ${t}; email_send_log ${JSON.stringify(log.map((l) => l.status))} (encolado)`,
    };
  });
}

const { fallos } = resumen(`R2 (${MODO}) contra ${cfg.BASE}`);
await cerrarNavegador();
process.exit(fallos ? 1 : 0);
