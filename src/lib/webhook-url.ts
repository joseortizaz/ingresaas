// Validación de la URL de un webhook (C1c, B-057): https y nada de localhost ni redes privadas o internas.
// Misma regla que public.url_webhook_permitida() en la base. `permitirRedLocal` solo para el entorno de pruebas local.

export function urlWebhookPermitida(url: string, permitirRedLocal = false): boolean {
  if (permitirRedLocal) return /^https?:\/\//i.test(url);
  if (typeof url !== "string" || url.length > 2048) return false;
  const m = /^https:\/\/([^/:?#]+)/i.exec(url);
  if (!m) return false;
  const host = m[1].toLowerCase();
  if (
    host === "localhost" ||
    /\.(localhost|local|internal|lan|home\.arpa)$/.test(host) ||
    !host.includes(".")
  )
    return false;
  if (host.startsWith("[")) return false; // IPv6 literal
  if (/^[0-9.]+$/.test(host)) {
    if (
      /^(0|10|127)\./.test(host) ||
      /^169\.254\./.test(host) ||
      /^192\.168\./.test(host) ||
      /^172\.(1[6-9]|2\d|3[01])\./.test(host) ||
      /^100\.(6[4-9]|[7-9]\d|1[01]\d|12[0-7])\./.test(host) ||
      /^(22[4-9]|2[3-5]\d)\./.test(host)
    )
      return false;
  }
  return true;
}

/** En el Worker: WEBHOOK_PERMITIR_RED_LOCAL=1 solo en el entorno de pruebas local (.dev.vars). */
export function permitirRedLocal(env: Record<string, string | undefined> = process.env): boolean {
  return env.WEBHOOK_PERMITIR_RED_LOCAL === "1";
}
