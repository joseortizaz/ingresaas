// C5c2: mensaje de un error capturado (en un catch el valor es `unknown`).
// Devuelve undefined si no trae `message`, para usarlo como `mensajeError(e) ?? "texto por defecto"`.
export function mensajeError(e: unknown): string | undefined {
  if (e && typeof e === "object" && "message" in e && typeof e.message === "string")
    return e.message;
  return undefined;
}
