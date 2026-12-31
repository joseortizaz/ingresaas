import { useMemo } from "react";
import { useQuery } from "@tanstack/react-query";
import { supabase } from "@/integrations/supabase/client";
import { useAuth } from "@/hooks/use-auth";
import { CONFIG_FISCAL_POR_DEFECTO, type ConfigFiscal } from "@/lib/fiscal";

/** B-054: configuración fiscal de la empresa actual (con los valores por defecto mientras carga). */
export function useConfigFiscal(): ConfigFiscal {
  const auth = useAuth();
  const { data } = useQuery({
    queryKey: ["config-fiscal", auth.tenantId],
    enabled: !!auth.tenantId,
    queryFn: async () =>
      (
        await supabase
          .from("tenants")
          .select(
            "itbis_tasa_principal, itbis_tasa_reducida, retencion_isr_servicios, retencion_isr_alquileres",
          )
          .eq("id", auth.tenantId!)
          .maybeSingle()
      ).data,
  });
  // mismo objeto mientras no cambien los datos (se usa en dependencias de efectos)
  return useMemo(() => {
    if (!data) return CONFIG_FISCAL_POR_DEFECTO;
    return {
      itbisPrincipal: Number(data.itbis_tasa_principal ?? CONFIG_FISCAL_POR_DEFECTO.itbisPrincipal),
      itbisReducida: Number(data.itbis_tasa_reducida ?? CONFIG_FISCAL_POR_DEFECTO.itbisReducida),
      retencionServicios: Number(
        data.retencion_isr_servicios ?? CONFIG_FISCAL_POR_DEFECTO.retencionServicios,
      ),
      retencionAlquileres: Number(
        data.retencion_isr_alquileres ?? CONFIG_FISCAL_POR_DEFECTO.retencionAlquileres,
      ),
    };
  }, [data]);
}
