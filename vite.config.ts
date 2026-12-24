// Configuración de Vite de IngreSaaS, sin @lovable.dev/vite-tanstack-config (S3, ADR-009; única desde el corte, S6).
//
// Reproduce lo que el paquete de Lovable hace fuera de su entorno: Tailwind, alias de rutas,
// TanStack Start (con protección de importaciones), Nitro con el preset cloudflare-module, React,
// variables VITE_*, lightningcss, alias "@" y deduplicación de React. Sin componentTagger ni los
// complementos de diagnóstico del editor de Lovable.
//
// Sin claves de respaldo: las variables VITE_SUPABASE_* son obligatorias y vienen del entorno de cada
// despliegue (pruebas / producción) o de un .env local que no se versiona.
import { defineConfig, loadEnv } from "vite";
import { fileURLToPath } from "node:url";
import tailwindcss from "@tailwindcss/vite";
import tsConfigPaths from "vite-tsconfig-paths";
import viteReact from "@vitejs/plugin-react";
import { tanstackStart } from "@tanstack/react-start/plugin/vite";
import { nitro } from "nitro/vite";

const raiz = fileURLToPath(new URL(".", import.meta.url));
const dominios = (process.env.CF_DOMINIOS || "").split(",").map((d) => d.trim()).filter(Boolean);
const OBLIGATORIAS = ["VITE_SUPABASE_URL", "VITE_SUPABASE_PUBLISHABLE_KEY", "VITE_SUPABASE_PROJECT_ID"];

export default defineConfig(({ command, mode }) => {
  const env = loadEnv(mode, raiz, "VITE_");
  const vars = { ...env };
  for (const k of OBLIGATORIAS) if (process.env[k]) vars[k] = process.env[k] as string;

  if (command === "build") {
    const faltan = OBLIGATORIAS.filter((k) => !vars[k]);
    if (faltan.length) {
      throw new Error(`[vite.config] Faltan variables de entorno: ${faltan.join(", ")}`);
    }
  }

  const define: Record<string, string> = {};
  for (const [k, v] of Object.entries(vars)) define[`import.meta.env.${k}`] = JSON.stringify(v);

  return {
    define,
    css: { transformer: "lightningcss" },
    resolve: {
      alias: [
        // Sustituye el broker de sesión de la vista previa de Lovable (ver src/lib/almacenamiento-sesion.ts).
        {
          find: /^\.\/previewAuthStorage$/,
          replacement: `${raiz}src/lib/almacenamiento-sesion.ts`,
        },
        { find: "@", replacement: `${raiz}src` },
      ],
      dedupe: [
        "react",
        "react-dom",
        "react/jsx-runtime",
        "react/jsx-dev-runtime",
        "@tanstack/react-query",
        "@tanstack/query-core",
      ],
    },
    optimizeDeps: {
      include: ["react", "react-dom", "react-dom/client", "react/jsx-runtime", "react/jsx-dev-runtime"],
    },
    server: { host: "127.0.0.1", port: 8080 },
    plugins: [
      tailwindcss(),
      tsConfigPaths({ projects: ["./tsconfig.json"] }),
      tanstackStart({
        server: { entry: "server" },
        importProtection: {
          behavior: "error",
          client: { files: ["**/server/**"], specifiers: ["server-only"] },
        },
      }),
      ...(command === "build"
        ? [
            nitro({
              preset: "cloudflare-module",
              cloudflare: {
                nodeCompat: true,
                deployConfig: true,
                // Nombre del Worker por entorno (ADR-013): ingresaas-pruebas / ingresaas-produccion.
                // CF_DOMINIOS (p. ej. "ingresaas.net"): dominios personalizados del Worker, declarados aquí
                // para que ningún despliegue los suelte (guía del corte, C1). El resto (cron, compatibilidad)
                // viene de wrangler.jsonc.
                wrangler: {
                  name: process.env.CF_WORKER_NAME || "ingresaas-pruebas",
                  ...(dominios.length ? { routes: dominios.map((pattern) => ({ pattern, custom_domain: true })) } : {}),
                },
              },
            }),
          ]
        : []),
      viteReact(),
    ],
  };
});
