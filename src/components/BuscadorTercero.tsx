// Buscador predictivo de clientes y proveedores: se escribe y se van mostrando las coincidencias por nombre,
// RNC o cédula. Sustituye a la lista desplegable que solo se recorría con desplazamiento.
import { useEffect, useId, useMemo, useRef, useState } from "react";
import { Input } from "@/components/ui/input";
import { buscarTerceros, etiquetaTercero, type Tercero } from "@/lib/buscar-terceros";
import { cn } from "@/lib/utils";

interface Props {
  id?: string;
  value: string;
  onChange: (id: string) => void;
  opciones: Tercero[];
  placeholder?: string;
  disabled?: boolean;
  className?: string;
}

export function BuscadorTercero({
  id,
  value,
  onChange,
  opciones,
  placeholder = "Escribe nombre, RNC o cédula…",
  disabled,
  className,
}: Props) {
  const listaId = useId();
  const raiz = useRef<HTMLDivElement>(null);
  const seleccionado = useMemo(() => opciones.find((o) => o.id === value), [opciones, value]);
  const [texto, setTexto] = useState("");
  const [abierto, setAbierto] = useState(false);
  const [activo, setActivo] = useState(0);
  const coincidencias = useMemo(() => buscarTerceros(opciones, texto), [opciones, texto]);

  // Fuera de la edición, la casilla muestra el elegido.
  useEffect(() => {
    if (!abierto) setTexto(seleccionado ? etiquetaTercero(seleccionado) : "");
  }, [seleccionado, abierto]);

  // Cerrar al pulsar fuera.
  useEffect(() => {
    if (!abierto) return;
    const cerrar = (e: MouseEvent) => {
      if (raiz.current && !raiz.current.contains(e.target as Node)) setAbierto(false);
    };
    document.addEventListener("mousedown", cerrar);
    return () => document.removeEventListener("mousedown", cerrar);
  }, [abierto]);

  const elegir = (t: Tercero) => {
    onChange(t.id);
    setTexto(etiquetaTercero(t));
    setAbierto(false);
  };

  const abrir = () => {
    if (disabled) return;
    if (!abierto) {
      setTexto(""); // al abrir se busca desde cero; si no se elige nada, vuelve el elegido
      setActivo(0);
    }
    setAbierto(true);
  };

  return (
    <div ref={raiz} className={cn("relative", className)}>
      <Input
        id={id}
        role="combobox"
        aria-expanded={abierto}
        aria-controls={listaId}
        aria-autocomplete="list"
        data-buscador-abierto={abierto ? "true" : "false"}
        autoComplete="off"
        disabled={disabled}
        placeholder={seleccionado ? etiquetaTercero(seleccionado) : placeholder}
        value={texto}
        onFocus={abrir}
        onClick={abrir}
        onChange={(e) => {
          setTexto(e.target.value);
          setActivo(0);
          setAbierto(true);
        }}
        onKeyDown={(e) => {
          if (e.key === "ArrowDown") {
            e.preventDefault();
            if (!abierto) abrir();
            else setActivo((a) => Math.min(a + 1, coincidencias.length - 1));
          } else if (e.key === "ArrowUp") {
            e.preventDefault();
            setActivo((a) => Math.max(a - 1, 0));
          } else if (e.key === "Enter" && abierto) {
            e.preventDefault();
            const t = coincidencias[activo];
            if (t) elegir(t);
          } else if (e.key === "Escape" && abierto) {
            e.preventDefault();
            e.stopPropagation(); // no cerrar el diálogo que lo contiene
            setAbierto(false);
          } else if (e.key === "Tab") {
            setAbierto(false);
          }
        }}
      />
      {abierto && (
        <ul
          id={listaId}
          role="listbox"
          className="absolute z-50 mt-1 max-h-64 w-full overflow-auto rounded-md border border-border bg-popover p-1 text-sm shadow-md"
        >
          {coincidencias.length === 0 ? (
            <li className="px-2 py-1.5 text-muted-foreground">Sin coincidencias</li>
          ) : (
            coincidencias.map((t, i) => (
              <li
                key={t.id}
                role="option"
                aria-selected={t.id === value}
                className={cn(
                  "cursor-pointer rounded-sm px-2 py-1.5",
                  i === activo && "bg-accent text-accent-foreground",
                  t.id === value && "font-medium",
                )}
                onMouseEnter={() => setActivo(i)}
                // mousedown: elegir antes de que el input pierda el foco
                onMouseDown={(e) => {
                  e.preventDefault();
                  elegir(t);
                }}
              >
                {t.nombre}
                {t.documento && <span className="text-muted-foreground"> — {t.documento}</span>}
              </li>
            ))
          )}
        </ul>
      )}
    </div>
  );
}
