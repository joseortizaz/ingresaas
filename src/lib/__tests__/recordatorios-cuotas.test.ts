import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

// C5e: recordatorios de cuotas y avisos de mora (cron diario), con una base falsa en memoria.

type Fila = Record<string, unknown>;
const db: Record<string, Fila[]> = {};

function consulta(tabla: string) {
  const filtros: ((f: Fila) => boolean)[] = [];
  let cambios: Fila | null = null;
  let una = false;
  const q = {
    select: () => q,
    eq: (c: string, v: unknown) => (filtros.push((f) => f[c] === v), q),
    lt: (c: string, v: string) => (filtros.push((f) => String(f[c]) < v), q),
    is: (c: string, v: null) => (filtros.push((f) => (f[c] ?? null) === v), q),
    update: (d: Fila) => ((cambios = d), q),
    maybeSingle: () => ((una = true), q),
    then: (ok: (r: unknown) => unknown) => {
      const filas = (db[tabla] ?? []).filter((f) => filtros.every((p) => p(f)));
      if (cambios) filas.forEach((f) => Object.assign(f, cambios));
      return Promise.resolve({ data: una ? (filas[0] ?? null) : filas, error: null }).then(ok);
    },
  };
  return q;
}

vi.mock("@/integrations/supabase/client.server", () => ({
  supabaseAdmin: { from: (t: string) => consulta(t) },
}));
const enviar = vi.fn();
vi.mock("@/lib/email/send-internal.server", () => ({
  sendTransactionalEmailInternal: (_sb: unknown, args: Fila) => enviar(args),
}));

const { ejecutarRecordatoriosDeCuotas } = await import("@/lib/recordatorios-cuotas.server");

const HOY = "2027-03-10";
function cuota(id: string, fecha: string, extra: Fila = {}): Fila {
  return {
    id,
    tenant_id: "t1",
    numero_cuota: 2,
    fecha_vencimiento: fecha,
    monto: 1000,
    monto_pagado: 0,
    factura_id: "f1",
    recordatorio_enviado_at: null,
    mora_notificado_at: null,
    ...extra,
  };
}

beforeEach(() => {
  vi.useFakeTimers();
  vi.setSystemTime(new Date(`${HOY}T12:00:00Z`));
  db.tenants = [
    {
      id: "t1",
      razon_social: "[SINT] Alfa SRL",
      nombre_comercial: "[SINT] Alfa",
      rnc: "999000101",
      direccion: "Calle 1",
      telefono: "809",
      dias_aviso_cuota: 5,
      recordatorios_cuotas_activos: true,
    },
    {
      id: "t2",
      razon_social: "[SINT] Beta",
      dias_aviso_cuota: 5,
      recordatorios_cuotas_activos: false,
    },
  ];
  db.facturas = [
    {
      id: "f1",
      ncf: "B0100000001",
      total: 3000,
      monto_pagado: 1000,
      cliente_id: "c1",
      estado: "pendiente",
    },
  ];
  db.clientes = [{ id: "c1", razon_social: "[SINT] Cliente", email: "cliente@ejemplo.test" }];
  db.factura_cuotas = [];
  enviar.mockReset();
  enviar.mockResolvedValue({ ok: true });
  vi.spyOn(console, "error").mockImplementation(() => {});
});
afterEach(() => {
  vi.useRealTimers();
  vi.restoreAllMocks();
});

describe("recordatorios", () => {
  it("avisa la cuota que vence en exactamente dias_aviso_cuota días y la marca", async () => {
    db.factura_cuotas = [cuota("q1", "2027-03-15"), cuota("q2", "2027-03-16")];
    const r = await ejecutarRecordatoriosDeCuotas();
    expect(r).toEqual({ recordatoriosEnviados: 1, morasEnviadas: 0, errores: 0 });
    expect(enviar).toHaveBeenCalledTimes(1);
    const args = enviar.mock.calls[0][0];
    expect(args).toMatchObject({
      templateName: "recordatorio-cuota",
      recipientEmail: "cliente@ejemplo.test",
      idempotencyKey: "recordatorio-cuota:q1",
    });
    expect(args.templateData).toMatchObject({
      companyName: "[SINT] Alfa",
      invoiceNcf: "B0100000001",
      cuotaNumero: 2,
      cuotaFechaVencimiento: "15/03/2027",
      diasParaVencer: 5,
    });
    expect(String(args.templateData.saldoPendiente)).toContain("2,000.00");
    expect(db.factura_cuotas[0].recordatorio_enviado_at).toBeTruthy();
    expect(db.factura_cuotas[1].recordatorio_enviado_at).toBeNull();
  });

  it("no avisa cuotas pagadas, ya avisadas ni de empresas con el interruptor apagado", async () => {
    db.factura_cuotas = [
      cuota("q1", "2027-03-15", { monto_pagado: 1000 }),
      cuota("q2", "2027-03-15", { recordatorio_enviado_at: "2027-03-09T10:00:00Z" }),
      cuota("q3", "2027-03-15", { tenant_id: "t2" }),
    ];
    const r = await ejecutarRecordatoriosDeCuotas();
    expect(r.recordatoriosEnviados).toBe(0);
    expect(enviar).not.toHaveBeenCalled();
  });
});

describe("mora", () => {
  it("avisa una sola vez la cuota vencida sin pagar, con los días de mora", async () => {
    db.factura_cuotas = [cuota("q1", "2027-03-01")];
    const r = await ejecutarRecordatoriosDeCuotas();
    expect(r).toEqual({ recordatoriosEnviados: 0, morasEnviadas: 1, errores: 0 });
    expect(enviar.mock.calls[0][0]).toMatchObject({
      templateName: "aviso-mora",
      idempotencyKey: "aviso-mora:q1",
      templateData: { diasMora: 9 },
    });
    expect(db.factura_cuotas[0].mora_notificado_at).toBeTruthy();
    enviar.mockClear();
    expect((await ejecutarRecordatoriosDeCuotas()).morasEnviadas).toBe(0);
    expect(enviar).not.toHaveBeenCalled();
  });

  it("factura anulada o cliente sin correo: no envía, pero la marca como atendida", async () => {
    db.facturas[0].estado = "anulada";
    db.factura_cuotas = [cuota("q1", "2027-03-01")];
    expect((await ejecutarRecordatoriosDeCuotas()).morasEnviadas).toBe(1);
    expect(enviar).not.toHaveBeenCalled();
    expect(db.factura_cuotas[0].mora_notificado_at).toBeTruthy();

    db.facturas[0].estado = "pendiente";
    db.clientes[0].email = null;
    db.factura_cuotas = [cuota("q2", "2027-03-01")];
    await ejecutarRecordatoriosDeCuotas();
    expect(enviar).not.toHaveBeenCalled();
    expect(db.factura_cuotas[0].mora_notificado_at).toBeTruthy();
  });

  it("si el envío falla cuenta un error y no marca (se reintenta mañana)", async () => {
    enviar.mockResolvedValue({ ok: false, reason: "proveedor caído" });
    db.factura_cuotas = [cuota("q1", "2027-03-01")];
    expect(await ejecutarRecordatoriosDeCuotas()).toEqual({
      recordatoriosEnviados: 0,
      morasEnviadas: 0,
      errores: 1,
    });
    expect(db.factura_cuotas[0].mora_notificado_at).toBeNull();
  });
});
