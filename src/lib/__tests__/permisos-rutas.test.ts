import { describe, expect, it } from "vitest";
import { entradaDeRuta, rutaPermitida } from "../permisos-rutas";

const MENU = [
  { to: "/superadmin", roles: ["super_admin"] },
  { to: "/superadmin/suscripciones", roles: ["super_admin"] },
  { to: "/dashboard" },
  { to: "/facturas", roles: ["administrador", "agente_facturacion", "contador"] },
  { to: "/nomina", roles: ["administrador", "contador"] },
  { to: "/auditoria", roles: ["administrador"] },
  { to: "/mfa", roles: ["super_admin", "administrador", "contador", "agente_facturacion"] },
];

describe("guardas de ruta con la matriz del menú (C1d, B-011)", () => {
  it("usa la entrada más específica y cubre las subrutas", () => {
    expect(entradaDeRuta(MENU, "/nomina/periodos/123")?.to).toBe("/nomina");
    expect(entradaDeRuta(MENU, "/superadmin/suscripciones")?.to).toBe("/superadmin/suscripciones");
    expect(entradaDeRuta(MENU, "/facturasx")).toBeNull();
  });
  it("agente: facturas sí; nómina y auditoría no", () => {
    expect(rutaPermitida(MENU, "/facturas/nueva", ["agente_facturacion"])).toBe(true);
    expect(rutaPermitida(MENU, "/nomina/empleados", ["agente_facturacion"])).toBe(false);
    expect(rutaPermitida(MENU, "/auditoria", ["agente_facturacion"])).toBe(false);
  });
  it("contador: nómina sí; auditoría no; rutas sin rol en el menú, sí", () => {
    expect(rutaPermitida(MENU, "/nomina", ["contador"])).toBe(true);
    expect(rutaPermitida(MENU, "/auditoria", ["contador"])).toBe(false);
    expect(rutaPermitida(MENU, "/dashboard", ["contador"])).toBe(true);
  });
  it("super admin: su panel y la 2FA; no los módulos de empresa", () => {
    expect(rutaPermitida(MENU, "/superadmin", ["super_admin"])).toBe(true);
    expect(rutaPermitida(MENU, "/mfa", ["super_admin"])).toBe(true);
    expect(rutaPermitida(MENU, "/facturas", ["super_admin"])).toBe(false);
    expect(rutaPermitida(MENU, "/dashboard", ["super_admin"])).toBe(false);
  });
  it("rutas fuera del menú no se bloquean aquí", () => {
    expect(rutaPermitida(MENU, "/no-existe", ["agente_facturacion"])).toBe(true);
  });
});
