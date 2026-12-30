// Cambio de la contraseña provisional (C1c, B-051). El servidor cambia la contraseña y quita el indicador
// debe_cambiar_password en el mismo paso: el usuario ya no puede quitárselo sin cambiarla.
import { createServerFn } from "@tanstack/react-start";
import { z } from "zod";
import { requireSupabaseAuth } from "@/integrations/supabase/auth-middleware";

export const cambiarPasswordObligatoria = createServerFn({ method: "POST" })
  .middleware([requireSupabaseAuth])
  .inputValidator((input) => z.object({ password: z.string().min(8).max(72) }).parse(input))
  .handler(async ({ data, context }) => {
    const { supabaseAdmin } = await import("@/integrations/supabase/client.server");
    const { error } = await supabaseAdmin.auth.admin.updateUserById(context.userId, {
      password: data.password,
    });
    if (error) throw new Error(error.message);
    const { error: e2 } = await supabaseAdmin
      .from("profiles")
      .update({ debe_cambiar_password: false })
      .eq("id", context.userId);
    if (e2) throw new Error(e2.message);
    return { ok: true };
  });

/** Intentos de comprobación de la contraseña actual por usuario y ventana (B-073): evita probarla a ciegas. */
export const MAX_INTENTOS_PASSWORD = 5;
export const VENTANA_INTENTOS_SEGUNDOS = 900;

/**
 * Comprueba la contraseña actual del usuario (B-073) sin tocar su sesión del navegador: el servidor pide un token
 * a Auth con esa contraseña y lo descarta. Así, la sesión (aal2 si tiene 2FA) se mantiene y el cambio lo hace el
 * propio navegador con supabase.auth.updateUser.
 */
export const verificarPasswordActual = createServerFn({ method: "POST" })
  .middleware([requireSupabaseAuth])
  .inputValidator((input) => z.object({ password: z.string().min(1).max(72) }).parse(input))
  .handler(async ({ data, context }) => {
    const { supabaseAdmin } = await import("@/integrations/supabase/client.server");
    const { data: permitido, error: errLimite } = await supabaseAdmin.rpc(
      "consumir_limite" as never,
      {
        _clave: `verificar-password:${context.userId}`,
        _max: MAX_INTENTOS_PASSWORD,
        _ventana_segundos: VENTANA_INTENTOS_SEGUNDOS,
      } as never,
    );
    if (errLimite) throw new Error("No se pudo comprobar la contraseña. Inténtalo más tarde.");
    if (permitido === false)
      throw new Error("Demasiados intentos. Espera unos minutos e inténtalo de nuevo.");
    const { data: usuario } = await supabaseAdmin.auth.admin.getUserById(context.userId);
    const email = usuario?.user?.email;
    if (!email) throw new Error("Cuenta no encontrada");
    const r = await fetch(
      `${import.meta.env.VITE_SUPABASE_URL}/auth/v1/token?grant_type=password`,
      {
        method: "POST",
        headers: {
          apikey: import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY,
          "content-type": "application/json",
        },
        body: JSON.stringify({ email, password: data.password }),
      },
    );
    return { ok: r.status === 200 };
  });
