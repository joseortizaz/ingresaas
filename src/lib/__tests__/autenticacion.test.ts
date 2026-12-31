import { createHash } from "node:crypto";
import { beforeEach, describe, expect, it, vi } from "vitest";

// C5e: autenticación de la API pública (claves ba_live_) y de las rutas internas (sesión + rol).

type Fila = Record<string, unknown>;
const st = {
  rpc: {} as Record<string, { data: unknown; error: { message: string } | null }>,
  rpcArgs: {} as Record<string, Fila>,
  usuario: null as { id: string } | null,
  perfiles: [] as Fila[],
  roles: [] as Fila[],
};

function consulta(tabla: string) {
  const filtros: [string, unknown][] = [];
  const q = {
    select: () => q,
    eq: (c: string, v: unknown) => (filtros.push([c, v]), q),
    maybeSingle: () => {
      const filas = (tabla === "profiles" ? st.perfiles : st.roles).filter((f) =>
        filtros.every(([c, v]) => f[c] === v),
      );
      return Promise.resolve({ data: filas[0] ?? null, error: null });
    },
  };
  return q;
}

vi.mock("@/integrations/supabase/client.server", () => ({
  supabaseAdmin: {
    rpc: async (fn: string, args: Fila) => {
      st.rpcArgs[fn] = args;
      return st.rpc[fn] ?? { data: null, error: null };
    },
    auth: {
      getUser: async () =>
        st.usuario
          ? { data: { user: st.usuario }, error: null }
          : { data: { user: null }, error: { message: "invalid" } },
    },
    from: (t: string) => consulta(t),
  },
}));

const { authenticate, generateApiKey, corsOptions } = await import("@/lib/api-auth.server");
const { authenticateUser, requireAdmin } = await import("@/lib/internal-auth.server");

const req = (auth?: string) =>
  new Request("http://x/api/public/v1/me", { headers: auth ? { authorization: auth } : {} });
const cuerpo = async (r: unknown) =>
  r instanceof Response ? [r.status, (await r.json()).error.code] : r;

beforeEach(() => {
  st.rpc = {};
  st.rpcArgs = {};
  st.usuario = null;
  st.perfiles = [];
  st.roles = [];
});

describe("API pública (authenticate)", () => {
  it("sin Bearer → 401 unauthorized", async () => {
    expect(await cuerpo(await authenticate(req()))).toEqual([401, "unauthorized"]);
  });
  it("clave no válida o revocada → 401 invalid_token", async () => {
    st.rpc.verify_api_key = { data: null, error: null };
    expect(await cuerpo(await authenticate(req("Bearer ba_live_x")))).toEqual([
      401,
      "invalid_token",
    ]);
    expect(st.rpcArgs.verify_api_key).toEqual({ _token: "ba_live_x" });
  });
  it("clave válida → empresa; consulta el límite 120/60 s", async () => {
    st.rpc.verify_api_key = { data: "t1", error: null };
    st.rpc.check_api_rate_limit = { data: true, error: null };
    expect(await authenticate(req("bearer   ba_live_ok "))).toEqual({ tenantId: "t1" });
    expect(st.rpcArgs.check_api_rate_limit).toEqual({
      _tenant_id: "t1",
      _max_requests: 120,
      _window_seconds: 60,
    });
  });
  it("límite superado → 429; error del contador → deja pasar (fail-open, B-074)", async () => {
    st.rpc.verify_api_key = { data: "t1", error: null };
    st.rpc.check_api_rate_limit = { data: false, error: null };
    expect(await cuerpo(await authenticate(req("Bearer ba_live_ok")))).toEqual([
      429,
      "rate_limited",
    ]);
    st.rpc.check_api_rate_limit = { data: null, error: { message: "caído" } };
    expect(await authenticate(req("Bearer ba_live_ok"))).toEqual({ tenantId: "t1" });
  });
  it("error al verificar la clave → 500", async () => {
    st.rpc.verify_api_key = { data: null, error: { message: "db" } };
    expect(await cuerpo(await authenticate(req("Bearer ba_live_x")))).toEqual([500, "auth_error"]);
  });
  it("generateApiKey: prefijo ba_live_, hash SHA-256 del token y claves distintas", () => {
    const a = generateApiKey();
    const b = generateApiKey();
    expect(a.token.startsWith("ba_live_")).toBe(true);
    expect(a.prefix).toBe(a.token.slice(0, 16));
    expect(a.hash).toBe(createHash("sha256").update(a.token).digest("hex"));
    expect(a.token).not.toBe(b.token);
  });
  it("CORS: 204 con los métodos permitidos", () => {
    const r = corsOptions();
    expect(r.status).toBe(204);
    expect(r.headers.get("access-control-allow-methods")).toContain("PATCH");
  });
});

describe("rutas internas (authenticateUser / requireAdmin)", () => {
  it("sin token → 401; sesión inválida → 401", async () => {
    expect(await cuerpo(await authenticateUser(req()))).toEqual([401, "unauthorized"]);
    expect(await cuerpo(await authenticateUser(req("Bearer x")))).toEqual([401, "invalid_session"]);
  });
  it("usuario sin empresa → 403 no_tenant", async () => {
    st.usuario = { id: "u1" };
    expect(await cuerpo(await authenticateUser(req("Bearer x")))).toEqual([403, "no_tenant"]);
  });
  it("usuario con empresa → contexto; requireAdmin exige el rol en esa empresa", async () => {
    st.usuario = { id: "u1" };
    st.perfiles = [{ id: "u1", tenant_id: "t1" }];
    expect(await authenticateUser(req("Bearer x"))).toEqual({ userId: "u1", tenantId: "t1" });
    // administrador, pero de otra empresa: no vale
    st.roles = [{ id: "r1", user_id: "u1", tenant_id: "t2", role: "administrador" }];
    expect(await cuerpo(await requireAdmin(req("Bearer x")))).toEqual([403, "forbidden"]);
    st.roles.push({ id: "r2", user_id: "u1", tenant_id: "t1", role: "contador" });
    expect(await cuerpo(await requireAdmin(req("Bearer x")))).toEqual([403, "forbidden"]);
    st.roles.push({ id: "r3", user_id: "u1", tenant_id: "t1", role: "administrador" });
    expect(await requireAdmin(req("Bearer x"))).toEqual({ userId: "u1", tenantId: "t1" });
  });
});
