import { defineConfig } from "vitest/config";
import path from "node:path";

// Config de tests separada de vite.config.ts: este último exige las variables VITE_SUPABASE_* al
// construir y carga plugins de SSR/Cloudflare que no hacen falta para testear funciones de src/lib.
export default defineConfig({
  resolve: {
    alias: {
      "@": path.resolve(__dirname, "./src"),
    },
  },
  test: {
    environment: "node",
    include: ["src/**/*.test.ts"],
  },
});
