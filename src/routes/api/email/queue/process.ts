import { createFileRoute } from "@tanstack/react-router";
import { procesarCola } from "@/lib/email/procesar-cola.server";

// Procesador de la cola de correo. El secreto email_queue_process_url del vault apunta aquí.
export const Route = createFileRoute("/api/email/queue/process")({
  server: {
    handlers: {
      POST: ({ request }) => procesarCola(request),
    },
  },
});
