// Almacenamiento de la sesión de Supabase para la construcción propia (S3, ADR-009/014).
//
// Sustituye a `src/integrations/supabase/previewAuthStorage.ts` mediante un alias en
// `vite.config.propio.ts`. Fuera de las zonas de vista previa de Lovable, aquel módulo ya
// devolvía `localStorage`, así que en el dominio propio el comportamiento es el mismo.
// `vite.config.ts` (Lovable) sigue usando el original hasta el corte.

export interface PreviewAuthStorage {
  getItem: (key: string) => string | null | Promise<string | null>;
  setItem: (key: string, value: string) => void | Promise<void>;
  removeItem: (key: string) => void | Promise<void>;
}

export function brokeredPreviewStorage(): PreviewAuthStorage | undefined {
  if (typeof window === "undefined") return undefined;
  return localStorage;
}
