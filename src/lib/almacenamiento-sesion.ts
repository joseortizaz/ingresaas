// Almacenamiento de la sesión de Supabase para la construcción propia (S3, ADR-009/014).
//
// Sustituye a `src/integrations/supabase/previewAuthStorage.ts` (broker de sesión de la vista
// previa de Lovable) mediante un alias en `vite.config.ts`. Fuera de esa vista previa, aquel módulo
// ya devolvía `localStorage`, así que el comportamiento es el mismo.

export interface PreviewAuthStorage {
  getItem: (key: string) => string | null | Promise<string | null>;
  setItem: (key: string, value: string) => void | Promise<void>;
  removeItem: (key: string) => void | Promise<void>;
}

export function brokeredPreviewStorage(): PreviewAuthStorage | undefined {
  if (typeof window === "undefined") return undefined;
  return localStorage;
}
