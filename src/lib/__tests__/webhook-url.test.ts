import { describe, expect, it } from "vitest";
import { urlWebhookPermitida } from "../webhook-url";

describe("URL de webhooks (C1c, B-057)", () => {
  it("acepta https a un dominio público", () => {
    for (const u of [
      "https://academia.ceapsi.example.com/webhooks/ba",
      "https://8.8.8.8/x",
      "https://receptor.ingresaas-sintetico.test/wh",
    ])
      expect(urlWebhookPermitida(u)).toBe(true);
  });
  it("rechaza http, localhost, redes privadas, IPv6 literal y nombres internos", () => {
    for (const u of [
      "http://ejemplo.com/x",
      "https://localhost/x",
      "https://127.0.0.1/x",
      "https://10.0.0.5/x",
      "https://192.168.1.10/x",
      "https://172.20.0.1/x",
      "https://169.254.169.254/latest",
      "https://100.64.0.1/x",
      "https://[::1]/x",
      "https://servidor.internal/x",
      "https://nas.local/x",
      "https://intranet/x",
      "ftp://ejemplo.com",
      "no es una url",
    ])
      expect(urlWebhookPermitida(u)).toBe(false);
  });
  it("en el entorno local de pruebas permite http a la red local", () => {
    expect(urlWebhookPermitida("http://127.0.0.1:8798/wh", true)).toBe(true);
  });
});
