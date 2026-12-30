import { afterEach, describe, expect, it, vi } from "vitest";
import { FirmaWebhookError, firmar, verificarWebhook } from "../email/firma-webhook.server";
import { ErrorEnvioCorreo, enviarCorreo, peticionResend } from "../email/proveedor.server";
import { correosDelHook, renderizarCorreoAuth, urlVerificacion } from "../email/correo-auth.server";
import { supresionDeEventoResend } from "../email/supresion.server";

// Secreto de prueba (no es real): base64 de 24 bytes.
const SECRETO = "whsec_" + btoa("clave-de-prueba-24bytes!");

async function cabeceras(cuerpo: string, ts: number, prefijo = "webhook", secreto = SECRETO) {
  const id = "msg_prueba";
  const firma = await firmar(secreto, id, String(ts), cuerpo);
  return new Headers({
    [`${prefijo}-id`]: id,
    [`${prefijo}-timestamp`]: String(ts),
    [`${prefijo}-signature`]: `v1,${firma}`,
  });
}

describe("firma Standard Webhooks", () => {
  const ahora = 1_800_000_000;
  it("acepta una firma válida (cabeceras webhook-* de Supabase y svix-* de Resend)", async () => {
    await expect(
      verificarWebhook(await cabeceras("{}", ahora), "{}", SECRETO, ahora),
    ).resolves.toBeUndefined();
    await expect(
      verificarWebhook(await cabeceras("{}", ahora, "svix"), "{}", SECRETO, ahora),
    ).resolves.toBeUndefined();
  });
  it("acepta el secreto con prefijo v1, (formato del panel de Supabase)", async () => {
    await expect(
      verificarWebhook(await cabeceras("{}", ahora), "{}", "v1," + SECRETO, ahora),
    ).resolves.toBeUndefined();
  });
  it("rechaza cuerpo alterado, marca de tiempo vieja y cabeceras ausentes", async () => {
    await expect(
      verificarWebhook(await cabeceras("{}", ahora), '{"x":1}', SECRETO, ahora),
    ).rejects.toMatchObject({ codigo: "firma_invalida" });
    await expect(
      verificarWebhook(await cabeceras("{}", ahora - 600), "{}", SECRETO, ahora),
    ).rejects.toMatchObject({ codigo: "marca_de_tiempo" });
    await expect(verificarWebhook(new Headers(), "{}", SECRETO, ahora)).rejects.toBeInstanceOf(
      FirmaWebhookError,
    );
  });
  it("rechaza una firma hecha con otro secreto", async () => {
    const otro = "whsec_" + btoa("otra-clave-distinta-1234");
    await expect(
      verificarWebhook(await cabeceras("{}", ahora, "webhook", otro), "{}", SECRETO, ahora),
    ).rejects.toMatchObject({ codigo: "firma_invalida" });
  });
});

describe("proveedor de correo", () => {
  afterEach(() => vi.unstubAllGlobals());
  const msg = {
    to: "a@ingresaas-sintetico.test",
    from: "IngreSaaS <noreply@ingresaas.net>",
    subject: "S",
    html: "<p>h</p>",
    text: "h",
    message_id: "m-1",
    unsubscribe_token: "tok 1",
  };

  it("sin RESEND_API_KEY no envía (Resend es el único proveedor desde S7)", async () => {
    const f = vi.fn();
    vi.stubGlobal("fetch", f);
    await expect(enviarCorreo(msg, {})).rejects.toMatchObject({ status: 500 });
    expect(f).not.toHaveBeenCalled();
  });
  it("arma la petición a Resend con remitente propio, baja en un clic, etiqueta e idempotencia", () => {
    const { url, init } = peticionResend(msg, {
      RESEND_API_KEY: "re_x",
      EMAIL_FROM: "IngreSaaS <noreply@ingresaas.net>",
    });
    expect(url).toBe("https://api.resend.com/emails");
    const h = init.headers as Record<string, string>;
    expect(h.Authorization).toBe("Bearer re_x");
    expect(h["Idempotency-Key"]).toBe("m-1");
    const b = JSON.parse(init.body as string);
    expect(b.from).toBe("IngreSaaS <noreply@ingresaas.net>");
    expect(b.to).toEqual(["a@ingresaas-sintetico.test"]);
    expect(b.headers["List-Unsubscribe"]).toBe(
      "<https://ingresaas.net/email/unsubscribe?token=tok%201>",
    );
    expect(b.headers["List-Unsubscribe-Post"]).toBe("List-Unsubscribe=One-Click");
    expect(b.tags).toEqual([{ name: "message_id", value: "m-1" }]);
  });
  it("sin EMAIL_FROM conserva el remitente de la cola", () => {
    const b = JSON.parse(peticionResend(msg, { RESEND_API_KEY: "re_x" }).init.body as string);
    expect(b.from).toBe(msg.from);
  });
  it("traduce 429 con Retry-After y 403 al formato que entiende el procesador", async () => {
    vi.stubGlobal(
      "fetch",
      vi.fn(async () => new Response("lento", { status: 429, headers: { "retry-after": "30" } })),
    );
    await expect(enviarCorreo(msg, { RESEND_API_KEY: "re_x" })).rejects.toMatchObject({
      status: 429,
      retryAfterSeconds: 30,
    });
    vi.stubGlobal(
      "fetch",
      vi.fn(async () => new Response("no", { status: 403 })),
    );
    await expect(enviarCorreo(msg, { RESEND_API_KEY: "re_x" })).rejects.toBeInstanceOf(
      ErrorEnvioCorreo,
    );
    vi.stubGlobal(
      "fetch",
      vi.fn(async () => new Response("{}", { status: 200 })),
    );
    await expect(enviarCorreo(msg, { RESEND_API_KEY: "re_x" })).resolves.toBeUndefined();
  });
});

describe("hook Send Email de Supabase", () => {
  const SB = "https://proyecto-de-prueba.supabase.co";
  it("construye el enlace de verificación", () => {
    expect(urlVerificacion(SB, "h1", "recovery", "https://ingresaas.net/reset-password")).toBe(
      "https://proyecto-de-prueba.supabase.co/auth/v1/verify?token=h1&type=recovery&redirect_to=https%3A%2F%2Fingresaas.net%2Freset-password",
    );
  });
  it("un correo para alta o recuperación, con la plantilla y el enlace", () => {
    const c = correosDelHook(
      {
        user: { email: "u@ingresaas-sintetico.test" },
        email_data: {
          email_action_type: "signup",
          token: "123456",
          token_hash: "th",
          redirect_to: "https://ingresaas.net/",
        },
      },
      SB,
    );
    expect(c).toHaveLength(1);
    expect(c[0].para).toBe("u@ingresaas-sintetico.test");
    expect(c[0].props.confirmationUrl).toContain("/auth/v1/verify?token=th&type=signup");
    expect(c[0].props.token).toBe("123456");
  });
  it("cambio de correo con doble confirmación: dos correos", () => {
    const c = correosDelHook(
      {
        user: {
          email: "viejo@ingresaas-sintetico.test",
          new_email: "nuevo@ingresaas-sintetico.test",
        },
        email_data: { email_action_type: "email_change", token_hash: "a", token_hash_new: "b" },
      },
      SB,
    );
    expect(c.map((x) => x.para)).toEqual([
      "nuevo@ingresaas-sintetico.test",
      "viejo@ingresaas-sintetico.test",
    ]);
  });
  it("rechaza tipos desconocidos", () => {
    expect(() =>
      correosDelHook(
        { user: { email: "u@x.test" }, email_data: { email_action_type: "otro" } },
        SB,
      ),
    ).toThrow();
  });
});

describe("webhooks de Resend → supresión", () => {
  it("queja y rebote permanente suprimen; transitorio y otros eventos no", () => {
    const q = supresionDeEventoResend({
      type: "email.complained",
      data: {
        to: ["X@ingresaas-sintetico.test"],
        email_id: "e1",
        tags: [{ name: "message_id", value: "m-1" }],
      },
    });
    expect(q).toEqual([
      expect.objectContaining({
        email: "x@ingresaas-sintetico.test",
        reason: "complaint",
        message_id: "m-1",
      }),
    ]);
    expect(
      supresionDeEventoResend({
        type: "email.bounced",
        data: { to: ["a@x.test"], bounce: { type: "Permanent" } },
      })?.[0].reason,
    ).toBe("bounce");
    expect(
      supresionDeEventoResend({
        type: "email.bounced",
        data: { to: ["a@x.test"], bounce: { type: "Transient" } },
      }),
    ).toBeNull();
    expect(
      supresionDeEventoResend({ type: "email.delivered", data: { to: ["a@x.test"] } }),
    ).toBeNull();
  });
});

describe("correos de autenticación en español (B-070)", () => {
  const SB = "https://proyecto.supabase.co";
  const tipos = ["signup", "invite", "magiclink", "recovery", "email_change", "reauthentication"];
  for (const tipo of tipos) {
    it(`${tipo}: español, nombre IngreSaaS y sin el texto original en inglés`, async () => {
      const [c] = correosDelHook(
        {
          user: {
            email: "viejo@ingresaas-sintetico.test",
            new_email: "nuevo@ingresaas-sintetico.test",
          },
          email_data: {
            email_action_type: tipo,
            token: "123456",
            token_hash: "th",
            token_hash_new: "thn",
            redirect_to: "https://ingresaas.net/",
          },
        },
        SB,
      );
      const { html, text, asunto } = await renderizarCorreoAuth(c);
      expect(html).toContain('lang="es"');
      expect(asunto).toContain("IngreSaaS");
      if (tipo !== "reauthentication") expect(text).toContain("IngreSaaS");
      for (const viejo of [
        "balanceactivo",
        "Click the button",
        "ignore this email",
        "Reset your",
        "Reset Password",
        "Confirm your",
        "Confirm reauthentication",
        "been invited",
        "Log In",
        "Verify Email",
        "will expire",
        "verification code",
      ]) {
        expect(html).not.toContain(viejo);
        expect(asunto).not.toContain(viejo);
      }
    });
  }
});
