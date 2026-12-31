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
    // C5e: cobertura de src/lib (las pantallas las cubren las rondas e2e R1–R4 y la base, las pruebas SQL).
    // Los umbrales son el mínimo medido en C5e redondeado hacia abajo: el CI falla si la cobertura baja.
    coverage: {
      provider: "v8",
      include: ["src/lib/**"],
      exclude: ["src/lib/__tests__/**"],
      reporter: ["text-summary"],
      thresholds: { lines: 70, statements: 67, branches: 60, functions: 60 },
    },
  },
});
