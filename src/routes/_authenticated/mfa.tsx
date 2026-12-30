import { createFileRoute } from "@tanstack/react-router";
import { TwoFactorCard } from "@/components/TwoFactorCard";
import { CambiarPasswordCard } from "@/components/CambiarPasswordCard";

// Sección "Seguridad" de cada usuario (B-073): contraseña y verificación en dos pasos, para todos los roles.
export const Route = createFileRoute("/_authenticated/mfa")({
  component: SeguridadPage,
  head: () => ({
    meta: [{ title: "Seguridad — IngreSaaS" }],
  }),
});

function SeguridadPage() {
  return (
    <div className="mx-auto max-w-xl space-y-4">
      <div>
        <h1 className="text-2xl font-semibold">Seguridad</h1>
        <p className="text-sm text-muted-foreground">
          Cambia tu contraseña y protege tu cuenta con la verificación en dos pasos (Google
          Authenticator, Authy o similar).
        </p>
      </div>
      <CambiarPasswordCard />
      <TwoFactorCard />
    </div>
  );
}
