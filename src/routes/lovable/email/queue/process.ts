import { createFileRoute } from "@tanstack/react-router";
import { procesarCola } from "@/lib/email/procesar-cola.server";

// TEMPORAL (S7): ruta antigua del procesador, mientras email_queue_process_url del vault apunte aquí.
// Se retira en S7b, cuando producción y pruebas usen /api/email/queue/process.
export const Route = createFileRoute("/lovable/email/queue/process")({
  server: {
    handlers: {
      POST: ({ request }) => procesarCola(request),
    },
  },
});
