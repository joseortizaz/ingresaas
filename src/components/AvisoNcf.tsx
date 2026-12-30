import { useQuery } from "@tanstack/react-query";
import { supabase } from "@/integrations/supabase/client";
import { fmtDate } from "@/lib/format";

// C2c (B-054): estado de las secuencias NCF de la empresa (agotada, vencida o a punto), para avisar antes de emitir.
export type EstadoNcf = {
  tipo: string;
  restantes: number;
  fecha_vencimiento: string | null;
  aviso: string | null;
};

export function useEstadoNcf() {
  return useQuery({
    queryKey: ["estado-ncf"],
    queryFn: async () => {
      const { data, error } = await supabase.rpc("estado_ncf");
      if (error) return [] as EstadoNcf[];
      return (data ?? []) as EstadoNcf[];
    },
  });
}

export function textoAvisoNcf(e: EstadoNcf): string | null {
  switch (e.aviso) {
    case "vencida":
      return `La secuencia ${e.tipo} venció el ${fmtDate(e.fecha_vencimiento)}: no se pueden emitir facturas ${e.tipo} hasta actualizarla en Configuración.`;
    case "agotada":
      return `La secuencia ${e.tipo} está agotada: no se pueden emitir facturas ${e.tipo} hasta registrar un nuevo rango en Configuración.`;
    case "por_agotarse":
      return `Quedan ${e.restantes} números de la secuencia ${e.tipo}. Solicita un nuevo rango a la DGII.`;
    case "por_vencer":
      return `La secuencia ${e.tipo} vence el ${fmtDate(e.fecha_vencimiento)}.`;
    default:
      return null;
  }
}

/** Aviso de una secuencia concreta (o de todas si no se indica tipo). No muestra nada si están bien. */
export function AvisoNcf({ tipo }: { tipo?: string }) {
  const { data } = useEstadoNcf();
  const avisos = (data ?? []).filter((e) => (!tipo || e.tipo === tipo) && e.aviso);
  if (!avisos.length) return null;
  return (
    <div className="space-y-1">
      {avisos.map((e) => {
        const bloquea = e.aviso === "vencida" || e.aviso === "agotada";
        return (
          <div
            key={e.tipo}
            role={bloquea ? "alert" : "status"}
            className={`text-xs rounded-md border px-3 py-2 ${bloquea ? "border-destructive text-destructive" : "border-amber-500 text-amber-700"}`}
          >
            {textoAvisoNcf(e)}
          </div>
        );
      })}
    </div>
  );
}
