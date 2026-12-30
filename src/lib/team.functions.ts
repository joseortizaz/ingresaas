import { createServerFn } from "@tanstack/react-start";
import { z } from "zod";
import { requireSupabaseAuth } from "@/integrations/supabase/auth-middleware";
import { supabaseAdmin } from "@/integrations/supabase/client.server";

const ROLES = ["administrador", "contador", "agente_facturacion"] as const;

export const addMember = createServerFn({ method: "POST" })
  .middleware([requireSupabaseAuth])
  .inputValidator((input) =>
    z
      .object({
        email: z.string().trim().email().max(255),
        nombre: z.string().trim().min(1).max(120),
        role: z.enum(ROLES),
        password: z.string().min(8).max(72),
      })
      .parse(input),
  )
  .handler(async ({ data, context }) => {
    const { supabase, userId } = context;

    // Verificar que el llamante es administrador y obtener tenant
    const { data: profile } = await supabase
      .from("profiles")
      .select("tenant_id")
      .eq("id", userId)
      .maybeSingle();
    const tenantId = profile?.tenant_id;
    if (!tenantId) throw new Error("Tenant no encontrado");

    // C1c (B-053): administrador en la empresa actual, no en cualquiera (has_role usa current_tenant_id y exige 2FA)
    const { data: isAdmin } = await supabase.rpc("has_role", {
      _user_id: userId,
      _role: "administrador",
    });
    if (!isAdmin) throw new Error("Solo administradores pueden agregar miembros");

    // C1c (B-050): invitación para que handle_new_user() ponga la cuenta en esta empresa (sin empresa huérfana)
    await (supabaseAdmin as unknown as { from: (t: string) => any })
      .from("invitaciones_miembro")
      .upsert({
        email: data.email.toLowerCase(),
        tenant_id: tenantId,
        creada: new Date().toISOString(),
      });

    // Crear el usuario. NUNCA se reutiliza una cuenta existente (B-049): antes,
    // si el correo ya existía, se le asignaba la contraseña provisional elegida
    // por este administrador y se movía a su empresa, lo que permitía a
    // cualquier administrador (basta con autorregistrarse) tomar cualquier
    // cuenta de la plataforma, incluida la del super administrador.
    const { data: created, error: createErr } = await supabaseAdmin.auth.admin.createUser({
      email: data.email,
      email_confirm: true,
      password: data.password,
      user_metadata: { nombre: data.nombre },
      // app_metadata solo la escribe el servidor: handle_new_user() la usa para
      // dejar al miembro directo en esta empresa sin crear una empresa vacía.
      app_metadata: { invited_to_tenant: tenantId },
    });
    if (createErr || !created?.user) {
      // Supabase Auth: code "email_exists", "A user with this email address has
      // already been registered". Otros errores (p. ej. contraseña débil) se
      // muestran tal cual; en ningún caso se toca la cuenta existente.
      const yaExiste =
        createErr?.code === "email_exists" ||
        /already (been )?registered|already exists/i.test(createErr?.message ?? "");
      if (yaExiste) {
        throw new Error(
          "Ese correo ya tiene una cuenta en IngreSaaS. Por seguridad no se puede agregar a tu equipo; usa otro correo.",
        );
      }
      throw new Error(createErr?.message ?? "No se pudo crear el usuario");
    }
    const newUserId = created.user.id;
    // La invitación la consume el disparador; si no se usó (p. ej. otro error), se retira.
    await (supabaseAdmin as unknown as { from: (t: string) => any })
      .from("invitaciones_miembro")
      .delete()
      .eq("email", data.email.toLowerCase());

    // Forzar perfil al tenant correcto (handle_new_user pudo crear uno separado)
    await supabaseAdmin.from("profiles").upsert(
      {
        id: newUserId,
        tenant_id: tenantId,
        nombre: data.nombre,
        email: data.email,
        debe_cambiar_password: true,
      },
      { onConflict: "id" },
    );

    // Quitar los roles de otras empresas de la cuenta recién creada. Es
    // NECESARIO: si handle_new_user() no vio invited_to_tenant al crearse la
    // cuenta, creó una empresa propia ("Mi Empresa") y le dio el rol
    // administrador allí; sin este borrado el miembro conservaría ese rol.
    await supabaseAdmin
      .from("user_roles")
      .delete()
      .eq("user_id", newUserId)
      .neq("tenant_id", tenantId)
      .neq("role", "super_admin");

    // Asignar rol dentro del tenant del administrador
    await supabaseAdmin.from("user_roles").upsert(
      {
        user_id: newUserId,
        tenant_id: tenantId,
        role: data.role,
      },
      { onConflict: "user_id,tenant_id,role" },
    );

    await supabaseAdmin.from("logs_auditoria").insert({
      tenant_id: tenantId,
      user_id: userId,
      accion: "miembro_agregado",
      tabla_afectada: "profiles",
      registro_id: newUserId,
      detalles: { email: data.email, nombre: data.nombre, rol: data.role },
    });

    return { ok: true, userId: newUserId };
  });

export const updateMemberRole = createServerFn({ method: "POST" })
  .middleware([requireSupabaseAuth])
  .inputValidator((input) =>
    z
      .object({
        userId: z.string().uuid(),
        role: z.enum(ROLES),
      })
      .parse(input),
  )
  .handler(async ({ data, context }) => {
    const { supabase, userId } = context;
    // C1c (B-053): administrador en la empresa actual
    const { data: isAdmin } = await supabase.rpc("has_role", {
      _user_id: userId,
      _role: "administrador",
    });
    if (!isAdmin) {
      throw new Error("Solo administradores");
    }
    const { data: profile } = await supabase
      .from("profiles")
      .select("tenant_id")
      .eq("id", userId)
      .maybeSingle();
    const tenantId = profile?.tenant_id;
    if (!tenantId) throw new Error("Tenant no encontrado");

    // Confirmar que el miembro pertenece al mismo tenant
    const { data: target } = await supabaseAdmin
      .from("profiles")
      .select("tenant_id")
      .eq("id", data.userId)
      .maybeSingle();
    if (target?.tenant_id !== tenantId) throw new Error("Miembro de otro tenant");

    // Reemplazar roles del miembro
    await supabaseAdmin
      .from("user_roles")
      .delete()
      .eq("user_id", data.userId)
      .eq("tenant_id", tenantId);
    await supabaseAdmin.from("user_roles").insert({
      user_id: data.userId,
      tenant_id: tenantId,
      role: data.role,
    });
    return { ok: true };
  });

export const removeMember = createServerFn({ method: "POST" })
  .middleware([requireSupabaseAuth])
  .inputValidator((input) => z.object({ userId: z.string().uuid() }).parse(input))
  .handler(async ({ data, context }) => {
    const { supabase, userId } = context;
    if (data.userId === userId) throw new Error("No puedes eliminarte a ti mismo");
    // C1c (B-053): administrador en la empresa actual
    const { data: isAdmin } = await supabase.rpc("has_role", {
      _user_id: userId,
      _role: "administrador",
    });
    if (!isAdmin) {
      throw new Error("Solo administradores");
    }
    const { data: profile } = await supabase
      .from("profiles")
      .select("tenant_id")
      .eq("id", userId)
      .maybeSingle();
    // C5b: sin empresa propia no se sigue (antes `undefined` podía coincidir con un miembro inexistente)
    if (!profile?.tenant_id) throw new Error("Tenant no encontrado");
    const tenantId = profile.tenant_id;
    const { data: target } = await supabaseAdmin
      .from("profiles")
      .select("tenant_id")
      .eq("id", data.userId)
      .maybeSingle();
    if (target?.tenant_id !== tenantId) throw new Error("Miembro de otro tenant");

    // No permitir eliminar super administradores
    const { data: targetRoles } = await supabaseAdmin
      .from("user_roles")
      .select("role")
      .eq("user_id", data.userId);
    if ((targetRoles ?? []).some((r) => r.role === "super_admin")) {
      throw new Error("No se puede eliminar a un super administrador");
    }

    // Quitar roles del tenant
    await supabaseAdmin
      .from("user_roles")
      .delete()
      .eq("user_id", data.userId)
      .eq("tenant_id", tenantId);
    // Quitar el perfil (es lo que lista la gestión de equipo)
    const { error: profErr } = await supabaseAdmin
      .from("profiles")
      .delete()
      .eq("id", data.userId)
      .eq("tenant_id", tenantId);
    if (profErr) throw new Error(profErr.message);

    // Eliminar la cuenta de acceso si ya no pertenece a ningún tenant
    const { data: otherProfiles } = await supabaseAdmin
      .from("profiles")
      .select("id")
      .eq("id", data.userId)
      .limit(1);
    if (!otherProfiles || otherProfiles.length === 0) {
      // C4b (B-064): las claves a auth.users dejan el autor en blanco; si aun así falla, se informa.
      const { error: delErr } = await supabaseAdmin.auth.admin.deleteUser(data.userId);
      if (delErr)
        throw new Error(
          `Se quitó del equipo, pero su cuenta de acceso no se pudo eliminar: ${delErr.message}`,
        );
    }
    return { ok: true };
  });

export const resetMemberPassword = createServerFn({ method: "POST" })
  .middleware([requireSupabaseAuth])
  .inputValidator((input) =>
    z.object({ userId: z.string().uuid(), password: z.string().min(8).max(72) }).parse(input),
  )
  .handler(async ({ data, context }) => {
    const { supabase, userId } = context;
    const { data: roles } = await supabase.from("user_roles").select("role").eq("user_id", userId);
    if (!(roles ?? []).some((r) => r.role === "administrador")) {
      throw new Error("Solo administradores pueden restablecer contraseñas");
    }
    const { data: profile } = await supabase
      .from("profiles")
      .select("tenant_id")
      .eq("id", userId)
      .maybeSingle();
    const tenantId = profile?.tenant_id;
    if (!tenantId) throw new Error("Tenant no encontrado");

    const { data: target } = await supabaseAdmin
      .from("profiles")
      .select("tenant_id, email")
      .eq("id", data.userId)
      .maybeSingle();
    if (!target || target.tenant_id !== tenantId) throw new Error("Miembro de otro tenant");

    const { error } = await supabaseAdmin.auth.admin.updateUserById(data.userId, {
      password: data.password,
    });
    if (error) throw new Error(error.message);
    await supabaseAdmin
      .from("profiles")
      .update({ debe_cambiar_password: true })
      .eq("id", data.userId);
    return { ok: true };
  });

// Recuperación: un administrador quita la verificación en dos pasos de un miembro
// de su empresa (p. ej. perdió su teléfono). El miembro podrá volver a activarla.
export const resetMemberMfa = createServerFn({ method: "POST" })
  .middleware([requireSupabaseAuth])
  .inputValidator((input) => z.object({ userId: z.string().uuid() }).parse(input))
  .handler(async ({ data, context }) => {
    const { supabase, userId } = context;
    const { data: roles } = await supabase.from("user_roles").select("role").eq("user_id", userId);
    if (!(roles ?? []).some((r) => r.role === "administrador")) {
      throw new Error("Solo administradores pueden quitar la verificación en dos pasos");
    }
    const { data: profile } = await supabase
      .from("profiles")
      .select("tenant_id")
      .eq("id", userId)
      .maybeSingle();
    const tenantId = profile?.tenant_id;
    if (!tenantId) throw new Error("Tenant no encontrado");

    const { data: target } = await supabaseAdmin
      .from("profiles")
      .select("tenant_id")
      .eq("id", data.userId)
      .maybeSingle();
    if (!target || target.tenant_id !== tenantId) throw new Error("Miembro de otro tenant");

    // El super administrador no se gestiona desde una empresa
    const { data: targetRoles } = await supabaseAdmin
      .from("user_roles")
      .select("role")
      .eq("user_id", data.userId);
    if ((targetRoles ?? []).some((r) => r.role === "super_admin")) {
      throw new Error("No se puede modificar a un super administrador");
    }

    const { data: factors, error: listErr } = await supabaseAdmin.auth.admin.mfa.listFactors({
      userId: data.userId,
    });
    if (listErr) throw new Error(listErr.message);
    for (const f of factors?.factors ?? []) {
      const { error } = await supabaseAdmin.auth.admin.mfa.deleteFactor({
        id: f.id,
        userId: data.userId,
      });
      if (error) throw new Error(error.message);
    }
    return { ok: true, removed: (factors?.factors ?? []).length };
  });
