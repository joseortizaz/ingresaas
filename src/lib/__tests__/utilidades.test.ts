import { afterEach, describe, expect, it, vi } from "vitest";
import { decryptSecret, encryptSecret } from "@/lib/ecf/crypto.server";
import { mensajeError } from "@/lib/errores";
import { NULO } from "@/lib/rpc";
import { condicionFacturaTexto, diasEntreFechas, validarCedula, validarRNC } from "@/lib/format";

// C5e: utilidades pequeñas sin cobertura (cifrado del certificado, errores y formato). DGII: dgii.test.ts.

afterEach(() => vi.unstubAllEnvs());

describe("cifrado de la contraseña del certificado (AES-256-GCM)", () => {
  it("cifra y descifra; cada cifrado usa un IV distinto", () => {
    vi.stubEnv("CERT_ENCRYPTION_KEY", "clave-maestra-solo-para-pruebas");
    const a = encryptSecret("contraseña-del-p12");
    const b = encryptSecret("contraseña-del-p12");
    expect(a.iv).not.toBe(b.iv);
    expect(a.ciphertext).not.toContain("contraseña");
    expect(decryptSecret(a)).toBe("contraseña-del-p12");
  });
  it("falla con otra clave maestra o si se altera el cifrado", () => {
    vi.stubEnv("CERT_ENCRYPTION_KEY", "clave-uno");
    const sobre = encryptSecret("secreto");
    vi.stubEnv("CERT_ENCRYPTION_KEY", "clave-dos");
    expect(() => decryptSecret(sobre)).toThrow();
    vi.stubEnv("CERT_ENCRYPTION_KEY", "clave-uno");
    const raw = Buffer.from(sobre.ciphertext, "base64");
    raw[0] ^= 1;
    expect(() => decryptSecret({ ...sobre, ciphertext: raw.toString("base64") })).toThrow();
  });
  it("sin clave maestra no cifra", () => {
    vi.stubEnv("CERT_ENCRYPTION_KEY", "");
    expect(() => encryptSecret("x")).toThrow(/CERT_ENCRYPTION_KEY/);
  });
});

describe("mensajeError y NULO", () => {
  it("saca el mensaje si existe; si no, undefined", () => {
    expect(mensajeError(new Error("falló"))).toBe("falló");
    expect(mensajeError({ message: "de PostgREST" })).toBe("de PostgREST");
    expect(mensajeError({ message: 42 })).toBeUndefined();
    expect(mensajeError("texto")).toBeUndefined();
    expect(mensajeError(null)).toBeUndefined();
  });
  it("NULO es null tal cual (se envía como null a la RPC)", () => {
    expect(NULO).toBeNull();
    expect(JSON.stringify({ _nota: NULO })).toBe('{"_nota":null}');
  });
});

describe("formato", () => {
  it("valida RNC (9 u 11 dígitos) y cédula (11), con guiones o espacios", () => {
    expect(validarRNC("131-00000-1")).toBe(true);
    expect(validarRNC("13100000")).toBe(false);
    expect(validarCedula("001-0000000-1")).toBe(true);
    expect(validarCedula("0010000000")).toBe(false);
  });
  it("días entre fechas y texto de la condición de pago", () => {
    expect(diasEntreFechas("2027-03-01", "2027-03-31")).toBe(30);
    expect(condicionFacturaTexto("contado", "2027-03-01", null)).toMatch(/contado/i);
    expect(condicionFacturaTexto("credito", "2027-03-01", "2027-03-31")).toMatch(/30/);
  });
});
