import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

// C5e: procesador de la cola de correo (pgmq → proveedor), con un Supabase falso en memoria.

type Fila = Record<string, unknown>;
type Mensaje = { msg_id: number; read_ct: number; message: Fila };

const estado = {
  colas: {} as Record<string, Mensaje[]>,
  log: [] as Fila[],
  sendState: {} as Fila,
  rpcs: [] as { nombre: string; args: Fila }[],
  updatesState: [] as Fila[],
};

// Consulta encadenable mínima: guarda filtros y resuelve al hacer await.
function consulta(tabla: string) {
  const filtros: [string, string, unknown][] = [];
  let op: "select" | "insert" | "update" = "select";
  let datos: Fila | null = null;
  let unaFila = false;
  const q = {
    select: () => q,
    in: (c: string, v: unknown[]) => (filtros.push(["in", c, v]), q),
    eq: (c: string, v: unknown) => (filtros.push(["eq", c, v]), q),
    single: () => ((unaFila = true), q),
    maybeSingle: () => ((unaFila = true), q),
    insert: (d: Fila) => ((op = "insert"), (datos = d), q),
    update: (d: Fila) => ((op = "update"), (datos = d), q),
    then: (ok: (r: unknown) => unknown) => Promise.resolve(resolver()).then(ok),
  };
  function cumple(f: Fila) {
    return filtros.every(([t, c, v]) =>
      t === "eq" ? f[c] === v : (v as unknown[]).includes(f[c]),
    );
  }
  function resolver() {
    if (tabla === "email_send_state") {
      if (op === "update") {
        estado.updatesState.push(datos!);
        return { data: null, error: null };
      }
      return { data: estado.sendState, error: null };
    }
    if (tabla === "email_send_log") {
      if (op === "insert") {
        estado.log.push(datos!);
        return { data: null, error: null };
      }
      const filas = estado.log.filter(cumple);
      return { data: unaFila ? (filas[0] ?? null) : filas, error: null };
    }
    return { data: null, error: null };
  }
  return q;
}

const supabaseFalso = {
  from: (t: string) => consulta(t),
  rpc: async (nombre: string, args: Fila) => {
    estado.rpcs.push({ nombre, args });
    if (nombre === "read_email_batch") {
      const cola = estado.colas[args.queue_name as string] ?? [];
      return { data: cola.slice(0, args.batch_size as number), error: null };
    }
    return { data: null, error: null };
  },
};

vi.mock("@supabase/supabase-js", () => ({ createClient: () => supabaseFalso }));
const enviarCorreo = vi.fn();
vi.mock("@/lib/email/proveedor.server", () => ({
  enviarCorreo: (...a: unknown[]) => enviarCorreo(...a),
}));

const { procesarCola } = await import("@/lib/email/procesar-cola.server");

const CLAVE = "clave-servicio-de-prueba";
const peticion = (auth?: string) =>
  new Request("http://x/api/email/queue/process", {
    method: "POST",
    headers: auth ? { Authorization: auth } : {},
  });
const ok = () => procesarCola(peticion(`Bearer ${CLAVE}`)).then((r) => r.json());

function mensaje(id: number, extra: Fila = {}): Mensaje {
  return {
    msg_id: id,
    read_ct: 1,
    message: {
      message_id: `m-${id}`,
      to: `dest${id}@ejemplo.test`,
      from: "IngreSaaS <no-reply@ejemplo.test>",
      subject: "Asunto",
      html: "<p>hola</p>",
      label: "factura",
      queued_at: new Date().toISOString(),
      ...extra,
    },
  };
}
const rpcsDe = (n: string) => estado.rpcs.filter((r) => r.nombre === n);

beforeEach(() => {
  vi.stubEnv("VITE_SUPABASE_URL", "http://supabase.local");
  vi.stubEnv("SUPABASE_SERVICE_ROLE_KEY", CLAVE);
  vi.stubEnv("RESEND_API_KEY", "clave-proveedor-de-prueba");
  estado.colas = {};
  estado.log = [];
  estado.sendState = { send_delay_ms: 0 };
  estado.rpcs = [];
  estado.updatesState = [];
  enviarCorreo.mockReset();
  enviarCorreo.mockResolvedValue(undefined);
  vi.spyOn(console, "error").mockImplementation(() => {});
  vi.spyOn(console, "warn").mockImplementation(() => {});
});
afterEach(() => {
  vi.unstubAllEnvs();
  vi.restoreAllMocks();
});

describe("autorización y configuración", () => {
  it("sin Bearer → 401; clave distinta → 403", async () => {
    expect((await procesarCola(peticion())).status).toBe(401);
    expect((await procesarCola(peticion("Bearer otra"))).status).toBe(403);
  });
  it("sin la clave del proveedor → 500", async () => {
    vi.stubEnv("RESEND_API_KEY", "");
    expect((await procesarCola(peticion(`Bearer ${CLAVE}`))).status).toBe(500);
  });
  it("en espera por límite del proveedor no lee la cola", async () => {
    estado.sendState = { retry_after_until: new Date(Date.now() + 60_000).toISOString() };
    expect(await ok()).toEqual({ skipped: true, reason: "rate_limited" });
    expect(rpcsDe("read_email_batch")).toHaveLength(0);
  });
});

describe("envío", () => {
  it("envía, registra 'sent' y borra de la cola; autenticación antes que transaccionales", async () => {
    estado.colas.transactional_emails = [mensaje(2)];
    estado.colas.auth_emails = [mensaje(1, { label: "recovery" })];
    expect(await ok()).toMatchObject({ processed: 2 });
    expect(enviarCorreo.mock.calls.map((c) => (c[0] as Fila).to)).toEqual([
      "dest1@ejemplo.test",
      "dest2@ejemplo.test",
    ]);
    expect(estado.log.map((l) => [l.message_id, l.status])).toEqual([
      ["m-1", "sent"],
      ["m-2", "sent"],
    ]);
    expect(rpcsDe("delete_email").map((r) => r.args.message_id)).toEqual([1, 2]);
  });

  it("pasa los adjuntos solo si vienen en el mensaje", async () => {
    const adj = [{ filename: "f.pdf", content: "QUJD" }];
    estado.colas.transactional_emails = [mensaje(1, { attachments: adj }), mensaje(2)];
    await ok();
    expect((enviarCorreo.mock.calls[0][0] as Fila).attachments).toEqual(adj);
    expect("attachments" in (enviarCorreo.mock.calls[1][0] as Fila)).toBe(false);
  });

  it("no reenvía un mensaje que ya figura como enviado", async () => {
    estado.log.push({ id: "x", message_id: "m-1", status: "sent" });
    estado.colas.transactional_emails = [mensaje(1)];
    await ok();
    expect(enviarCorreo).not.toHaveBeenCalled();
    expect(rpcsDe("delete_email")).toHaveLength(1);
  });
});

describe("mensajes que van a la cola de fallidos (DLQ)", () => {
  it("caducado (más de 60 min en transaccionales)", async () => {
    const viejo = new Date(Date.now() - 61 * 60_000).toISOString();
    estado.colas.transactional_emails = [mensaje(1, { queued_at: viejo })];
    await ok();
    expect(enviarCorreo).not.toHaveBeenCalled();
    expect(rpcsDe("move_to_dlq")[0].args).toMatchObject({ dlq_name: "transactional_emails_dlq" });
    expect(estado.log.at(-1)).toMatchObject({ status: "dlq", message_id: "m-1" });
  });

  it("5 intentos fallidos previos", async () => {
    for (let i = 0; i < 5; i++) estado.log.push({ message_id: "m-1", status: "failed" });
    estado.colas.transactional_emails = [mensaje(1)];
    await ok();
    expect(enviarCorreo).not.toHaveBeenCalled();
    expect(String(estado.log.at(-1)?.error_message)).toContain("Max retries (5)");
  });

  it("403 del proveedor: a la DLQ y se detiene el lote", async () => {
    enviarCorreo.mockRejectedValueOnce(Object.assign(new Error("prohibido"), { status: 403 }));
    estado.colas.transactional_emails = [mensaje(1), mensaje(2)];
    expect(await ok()).toEqual({ processed: 0, stopped: "forbidden" });
    expect(enviarCorreo).toHaveBeenCalledTimes(1);
    expect(rpcsDe("move_to_dlq")).toHaveLength(1);
  });
});

describe("errores al enviar", () => {
  it("429: registra el fallo, fija la espera y detiene el lote", async () => {
    enviarCorreo.mockRejectedValueOnce(
      Object.assign(new Error("demasiadas"), { status: 429, retryAfterSeconds: 120 }),
    );
    estado.colas.transactional_emails = [mensaje(1), mensaje(2)];
    const antes = Date.now();
    expect(await ok()).toEqual({ processed: 0, stopped: "rate_limited" });
    expect(estado.log.at(-1)).toMatchObject({ status: "failed", message_id: "m-1" });
    const hasta = Date.parse(String(estado.updatesState[0].retry_after_until));
    expect(hasta - antes).toBeGreaterThanOrEqual(119_000);
    expect(rpcsDe("delete_email")).toHaveLength(0);
  });

  it("otro error: registra 'failed', no borra y sigue con el siguiente", async () => {
    enviarCorreo.mockRejectedValueOnce(new Error("caída temporal"));
    estado.colas.transactional_emails = [mensaje(1), mensaje(2)];
    expect(await ok()).toMatchObject({ processed: 1 });
    expect(estado.log.map((l) => [l.message_id, l.status])).toEqual([
      ["m-1", "failed"],
      ["m-2", "sent"],
    ]);
    expect(rpcsDe("delete_email").map((r) => r.args.message_id)).toEqual([2]);
  });
});
