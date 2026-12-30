// Imagen (PNG o JPEG) a data URL con sus dimensiones, sin APIs del navegador (B-071).
// La usa el servidor para poner el logo en el PDF de la factura que se adjunta al correo.

export interface ImagenPdf {
  data: string;
  w: number;
  h: number;
}

function aBase64(bytes: Uint8Array): string {
  let bin = "";
  for (let i = 0; i < bytes.length; i += 0x8000)
    bin += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  return btoa(bin);
}

/** Dimensiones de un PNG (cabecera IHDR) o de un JPEG (marcador SOF). null si no es ninguno de los dos. */
export function dimensionesImagen(
  b: Uint8Array,
): { w: number; h: number; tipo: "png" | "jpeg" } | null {
  if (b.length > 24 && b[0] === 0x89 && b[1] === 0x50 && b[2] === 0x4e && b[3] === 0x47) {
    const v = new DataView(b.buffer, b.byteOffset, b.byteLength);
    return { w: v.getUint32(16), h: v.getUint32(20), tipo: "png" };
  }
  if (b.length > 4 && b[0] === 0xff && b[1] === 0xd8) {
    let i = 2;
    while (i + 9 < b.length) {
      if (b[i] !== 0xff) {
        i++;
        continue;
      }
      const m = b[i + 1];
      const largo = (b[i + 2] << 8) | b[i + 3];
      // SOF0…SOF15 salvo DHT (C4), JPG (C8) y DAC (CC)
      if (m >= 0xc0 && m <= 0xcf && m !== 0xc4 && m !== 0xc8 && m !== 0xcc) {
        return { h: (b[i + 5] << 8) | b[i + 6], w: (b[i + 7] << 8) | b[i + 8], tipo: "jpeg" };
      }
      i += 2 + largo;
    }
  }
  return null;
}

export function imagenDesdeBytes(b: Uint8Array): ImagenPdf | null {
  const d = dimensionesImagen(b);
  if (!d || !d.w || !d.h) return null;
  return { data: `data:image/${d.tipo};base64,${aBase64(b)}`, w: d.w, h: d.h };
}
