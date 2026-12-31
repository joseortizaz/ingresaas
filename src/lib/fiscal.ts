// B-054: la configuración fiscal de la empresa (Configuración → Impuestos) se usa en la app.
// - Tasas de ITBIS: opciones y tasa por defecto de las líneas de facturas, cotizaciones y productos.
// - Retenciones de ISR: se proponen en Gastos a proveedores personas físicas en servicios y alquileres.
// - Régimen fiscal: informativo (no cambia los cálculos).

export interface ConfigFiscal {
  itbisPrincipal: number;
  itbisReducida: number;
  retencionServicios: number;
  retencionAlquileres: number;
}

/** Valores de la base cuando la empresa no los ha cambiado (DEFAULT de tenants). */
export const CONFIG_FISCAL_POR_DEFECTO: ConfigFiscal = {
  itbisPrincipal: 18,
  itbisReducida: 16,
  retencionServicios: 10,
  retencionAlquileres: 10,
};

/** Tasas que se ofrecen en una línea: principal, reducida y exento, más la actual si es otra (documento antiguo). */
export function opcionesItbis(cfg: ConfigFiscal, actual?: number): number[] {
  const tasas = [cfg.itbisPrincipal, cfg.itbisReducida, 0];
  if (actual !== undefined && Number.isFinite(actual)) tasas.push(actual);
  return [...new Set(tasas.map(Number))].sort((a, b) => b - a);
}

/** Categorías del 606 en las que se retiene ISR a personas físicas. */
const CATEGORIA_RETENCION: Record<string, keyof ConfigFiscal> = {
  "02_trabajos_suministros": "retencionServicios",
  "03_arrendamientos": "retencionAlquileres",
};

/** Personas físicas: cédula o RNC de persona. */
export function esPersonaFisica(tipoDocumento: string | null | undefined): boolean {
  return tipoDocumento === "cedula" || tipoDocumento === "rnc_persona";
}

/**
 * ISR retenido que se propone en un gasto, o null si no aplica (proveedor empresa, otra categoría o
 * porcentaje 0). Se redondea a 2 decimales; el usuario puede cambiarlo antes de guardar.
 */
export function retencionIsrSugerida(args: {
  categoria: string;
  tipoDocumentoProveedor: string | null | undefined;
  subtotal: number;
  cfg: ConfigFiscal;
}): { porcentaje: number; monto: number } | null {
  const campo = CATEGORIA_RETENCION[args.categoria];
  if (!campo || !esPersonaFisica(args.tipoDocumentoProveedor)) return null;
  const porcentaje = Number(args.cfg[campo]) || 0;
  if (porcentaje <= 0 || !(args.subtotal > 0)) return null;
  return { porcentaje, monto: Math.round(args.subtotal * porcentaje) / 100 };
}
