import { afterEach, describe, expect, it } from "vitest";
import { brokeredPreviewStorage } from "../almacenamiento-sesion";

const g = globalThis as unknown as Record<string, unknown>;

describe("brokeredPreviewStorage (construcción propia)", () => {
  afterEach(() => {
    delete g.window;
    delete g.localStorage;
  });

  it("en el servidor (sin window) no da almacenamiento", () => {
    expect(brokeredPreviewStorage()).toBeUndefined();
  });

  it("en el navegador devuelve localStorage, como el original fuera de la vista previa de Lovable", () => {
    const almacen = new Map<string, string>();
    const fake = {
      getItem: (k: string) => almacen.get(k) ?? null,
      setItem: (k: string, v: string) => void almacen.set(k, v),
      removeItem: (k: string) => void almacen.delete(k),
    };
    g.window = {};
    g.localStorage = fake;
    const s = brokeredPreviewStorage();
    expect(s).toBe(fake);
    s?.setItem("sb-token", "x");
    expect(s?.getItem("sb-token")).toBe("x");
  });
});
