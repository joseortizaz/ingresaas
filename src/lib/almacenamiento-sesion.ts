// Almacenamiento de la sesión de Supabase para la construcción propia (S3, ADR-009/014).
//
// La sesión se guarda en localStorage del navegador (en el servidor, sin almacenamiento). Sustituyó en S3
// al intermediario de sesión de la vista previa de Lovable, retirado en S7.

export interface PreviewAuthStorage {
  getItem: (key: string) => string | null | Promise<string | null>;
  setItem: (key: string, value: string) => void | Promise<void>;
  removeItem: (key: string) => void | Promise<void>;
}

export function brokeredPreviewStorage(): PreviewAuthStorage | undefined {
  if (typeof window === "undefined") return undefined;
  return localStorage;
}
