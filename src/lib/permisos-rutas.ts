// Guardas de ruta (C1d, B-011): la misma matriz de roles del menú decide qué rutas puede abrir cada usuario.
// La protección de los datos está en la base (RLS y C1b); esto evita abrir páginas de otros roles escribiendo la URL.

export interface EntradaMenu {
  to: string;
  roles?: readonly string[];
}

/** Entrada del menú que cubre la ruta (la más específica): "/nomina/periodos/x" → "/nomina". */
export function entradaDeRuta(menu: readonly EntradaMenu[], ruta: string): EntradaMenu | null {
  const limpia = ruta.replace(/\/+$/, "") || "/";
  let mejor: EntradaMenu | null = null;
  for (const e of menu) {
    if (limpia === e.to || limpia.startsWith(e.to + "/")) {
      if (!mejor || e.to.length > mejor.to.length) mejor = e;
    }
  }
  return mejor;
}

/** ¿Puede este usuario abrir la ruta? Rutas que no están en el menú: sí (las protege la RLS o son 404). */
export function rutaPermitida(
  menu: readonly EntradaMenu[],
  ruta: string,
  roles: readonly string[],
): boolean {
  const e = entradaDeRuta(menu, ruta);
  if (!e) return true;
  // El super administrador solo usa su panel (y lo que el menú le muestra), no los módulos de las empresas.
  if (roles.includes("super_admin")) return !!e.roles?.includes("super_admin");
  return !e.roles || e.roles.some((r) => roles.includes(r));
}
