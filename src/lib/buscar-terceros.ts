// Búsqueda de clientes y proveedores por nombre, RNC o cédula (buscador predictivo de los formularios).

export interface Tercero {
  id: string;
  nombre: string;
  documento?: string | null;
}

/** Minúsculas y sin acentos, para comparar "José" con "jose". */
export function normalizar(texto: string): string {
  return texto
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .toLowerCase()
    .trim();
}

const soloDigitos = (s: string) => s.replace(/\D/g, "");

/**
 * Terceros que coinciden con lo escrito: el nombre contiene el texto, o el documento contiene los dígitos
 * escritos (los guiones y espacios no cuentan). Primero los que empiezan por el texto. Sin texto, todos.
 */
export function buscarTerceros<T extends Tercero>(
  terceros: T[],
  consulta: string,
  limite = 50,
): T[] {
  const q = normalizar(consulta);
  if (!q) return terceros.slice(0, limite);
  const digitos = soloDigitos(q);
  const conPuntos = terceros
    .map((t) => {
      const nombre = normalizar(t.nombre);
      const doc = soloDigitos(t.documento ?? "");
      let puntos = 0;
      if (nombre.startsWith(q)) puntos = 3;
      else if (nombre.includes(q)) puntos = 2;
      if (digitos.length >= 3 && doc.includes(digitos))
        puntos = Math.max(puntos, doc.startsWith(digitos) ? 3 : 2);
      return { t, puntos };
    })
    .filter((x) => x.puntos > 0);
  conPuntos.sort((a, b) => b.puntos - a.puntos || a.t.nombre.localeCompare(b.t.nombre, "es"));
  return conPuntos.slice(0, limite).map((x) => x.t);
}

/** Texto que se muestra para un tercero: "Nombre — documento". */
export function etiquetaTercero(t: Tercero): string {
  return t.documento ? `${t.nombre} — ${t.documento}` : t.nombre;
}
