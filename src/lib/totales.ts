// Totales de una factura o cotización antes de guardarla (vista previa en pantalla).
// Debe dar lo mismo que la base (crear_factura, crear_cotizacion…).
// D1 (U-023): el ITBIS se calcula después del descuento: el descuento se reparte entre las líneas en proporción
// a su importe y el ITBIS de cada una se aplica sobre lo que queda.

export interface LineaTotales {
  cantidad: number;
  precio: number;
  tasa_itbis: number;
}

export function calcularTotales(
  lineas: LineaTotales[],
  tipoDescuento: "monto" | "porcentaje",
  descuentoValor: number,
) {
  const subtotal = lineas.reduce((s, l) => s + l.cantidad * l.precio, 0);
  const itbisBruto = lineas.reduce((s, l) => s + l.cantidad * l.precio * (l.tasa_itbis / 100), 0);
  // igual que public.calcular_descuento_abs
  const descuento =
    tipoDescuento === "porcentaje"
      ? Math.round(subtotal * (descuentoValor / 100) * 100) / 100
      : descuentoValor || 0;
  const factor = subtotal > 0 ? (subtotal - descuento) / subtotal : 1;
  const itbis = itbisBruto * factor;
  return { subtotal, itbis, descuento, total: subtotal - descuento + itbis };
}
