// C5c2: `null` explícito en los argumentos de una RPC.
// Los tipos que genera Supabase no admiten null en los argumentos, pero la base sí (NULL). Se envía null tal cual,
// como hacía la app, en lugar de omitir la clave: si una función llega a tener varias versiones, PostgREST la elige
// por las claves enviadas (así falló registrar_cobro antes de C2a, B-032).
export const NULO = null as unknown as string;
