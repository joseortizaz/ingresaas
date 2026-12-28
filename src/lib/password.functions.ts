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
    const { error } = await supabaseAdmin.auth.admin.updateUserById(context.userId, { password: data.password });
    if (error) throw new Error(error.message);
    const { error: e2 } = await supabaseAdmin.from("profiles").update({ debe_cambiar_password: false }).eq("id", context.userId);
    if (e2) throw new Error(e2.message);
    return { ok: true };
  });
