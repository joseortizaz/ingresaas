import { beforeEach, describe, expect, it, vi } from "vitest";
import { sendTransactionalEmailInternal } from "@/lib/email/send-internal.server";
import { TEMPLATES } from "@/lib/email-templates/registry";

// C5e: envío interno de correos (lo usan los recordatorios de cuotas): supresión, baja y encolado.

type Fila = Record<string, unknown>;
const st = {
  suprimidos: [] as string[],
  tokens: [] as Fila[],
  log: [] as Fila[],
  encolados: [] as Fila[],
  fallar: {} as Record<string, boolean>,
};

function consulta(tabla: string) {
  const filtros: [string, unknown][] = [];
  const q = {
    select: () => q,
    eq: (c: string, v: unknown) => (filtros.push([c, v]), q),
    maybeSingle: async () => {
      if (st.fallar[tabla]) return { data: null, error: { message: "caído" } };
      if (tabla === "suppressed_emails")
        return {
          data: st.suprimidos.includes(String(filtros[0][1])) ? { id: "s" } : null,
          error: null,
        };
      const fila = st.tokens.find((t) => t.email === filtros[0][1]) ?? null;
      return { data: fila, error: null };
    },
    insert: async (d: Fila) => (st.log.push(d), { error: null }),
    upsert: async (d: Fila) => {
      if (!st.tokens.some((t) => t.email === d.email)) st.tokens.push({ ...d, used_at: null });
      return { error: null };
    },
  };
  return q;
}
const sb = {
  from: (t: string) => consulta(t),
  rpc: async (_fn: string, args: { payload: Fila }) => {
    if (st.fallar.enqueue) return { error: { message: "cola caída" } };
    st.encolados.push(args.payload);
    return { error: null };
  },
} as unknown as Parameters<typeof sendTransactionalEmailInternal>[0];

const datos = TEMPLATES["recordatorio-cuota"].previewData ?? {};
const enviar = (extra: Fila = {}) =>
  sendTransactionalEmailInternal(sb, {
    templateName: "recordatorio-cuota",
    recipientEmail: "Cliente@Ejemplo.test",
    templateData: datos,
    idempotencyKey: "recordatorio-cuota:q1",
    ...extra,
  });

beforeEach(() => {
  st.suprimidos = [];
  st.tokens = [];
  st.log = [];
  st.encolados = [];
  st.fallar = {};
  vi.spyOn(console, "error").mockImplementation(() => {});
});

describe("envío interno", () => {
  it("encola el correo renderizado, con token de baja, y deja el registro 'pending'", async () => {
    expect(await enviar()).toEqual({ ok: true });
    expect(st.encolados).toHaveLength(1);
    const p = st.encolados[0];
    expect(p).toMatchObject({
      to: "Cliente@Ejemplo.test",
      label: "recordatorio-cuota",
      purpose: "transactional",
      idempotency_key: "recordatorio-cuota:q1",
    });
    expect(String(p.subject)).toContain("vence pronto");
    expect(String(p.html)).toContain("Cliente Ejemplo");
    expect(String(p.text)).toContain("Cliente Ejemplo");
    expect(p.unsubscribe_token).toBe(st.tokens[0].token);
    expect(st.tokens[0].email).toBe("cliente@ejemplo.test");
    expect(st.log.map((l) => l.status)).toEqual(["pending"]);
  });

  it("reutiliza el token de baja existente", async () => {
    st.tokens.push({ email: "cliente@ejemplo.test", token: "tok-existente", used_at: null });
    await enviar();
    expect(st.encolados[0].unsubscribe_token).toBe("tok-existente");
  });

  it("no envía a direcciones suprimidas ni a quien ya se dio de baja", async () => {
    st.suprimidos = ["cliente@ejemplo.test"];
    expect(await enviar()).toEqual({ ok: false, reason: "email_suppressed" });
    st.suprimidos = [];
    st.tokens.push({ email: "cliente@ejemplo.test", token: "t", used_at: "2027-01-01T00:00:00Z" });
    expect(await enviar()).toEqual({ ok: false, reason: "email_suppressed" });
    expect(st.encolados).toHaveLength(0);
    expect(st.log.every((l) => l.status === "suppressed")).toBe(true);
  });

  it("si no puede comprobar la supresión, no envía (fail-closed)", async () => {
    st.fallar.suppressed_emails = true;
    expect(await enviar()).toMatchObject({ ok: false });
    expect(st.encolados).toHaveLength(0);
  });

  it("plantilla desconocida o cola caída → error y registro 'failed'", async () => {
    expect(await enviar({ templateName: "no-existe" })).toMatchObject({ ok: false });
    st.fallar.enqueue = true;
    expect(await enviar()).toMatchObject({ ok: false });
    expect(st.log.at(-1)).toMatchObject({ status: "failed" });
  });
});
