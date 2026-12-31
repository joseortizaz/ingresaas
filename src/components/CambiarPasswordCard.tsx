// Cambio de la propia contraseña (B-073), para todos los roles. Pide la contraseña actual (la comprueba el servidor,
// con límite de intentos) y después la cambia el navegador con su sesión, que se mantiene (también con 2FA).
import { useState } from "react";
import { toast } from "sonner";
import { Card } from "@/components/ui/card";
import { Label } from "@/components/ui/label";
import { Input } from "@/components/ui/input";
import { Button } from "@/components/ui/button";
import { supabase } from "@/integrations/supabase/client";
import { verificarPasswordActual } from "@/lib/password.functions";
import { mensajeError } from "@/lib/errores";

export function CambiarPasswordCard({ className = "" }: { className?: string }) {
  const [actual, setActual] = useState("");
  const [pwd, setPwd] = useState("");
  const [pwd2, setPwd2] = useState("");
  const [loading, setLoading] = useState(false);

  const submit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!actual) {
      toast.error("Escribe tu contraseña actual");
      return;
    }
    if (pwd.length < 8) {
      toast.error("Mínimo 8 caracteres");
      return;
    }
    if (pwd !== pwd2) {
      toast.error("Las contraseñas no coinciden");
      return;
    }
    if (pwd === actual) {
      toast.error("La contraseña nueva debe ser distinta de la actual");
      return;
    }
    setLoading(true);
    try {
      const { ok } = await verificarPasswordActual({ data: { password: actual } });
      if (!ok) {
        toast.error("La contraseña actual no es correcta");
        return;
      }
      const { error } = await supabase.auth.updateUser({ password: pwd });
      if (error) {
        toast.error(error.message);
        return;
      }
      toast.success("Contraseña actualizada");
      setActual("");
      setPwd("");
      setPwd2("");
    } catch (err) {
      toast.error(mensajeError(err) ?? "No se pudo cambiar la contraseña");
    } finally {
      setLoading(false);
    }
  };

  return (
    <Card className={`p-5 ${className}`}>
      <h3 className="font-semibold mb-4">Cambiar contraseña</h3>
      <form className="space-y-3" onSubmit={submit}>
        <div>
          <Label htmlFor="pwd-actual">Contraseña actual</Label>
          <Input
            id="pwd-actual"
            type="password"
            autoComplete="current-password"
            value={actual}
            onChange={(e) => setActual(e.target.value)}
            className="mt-1"
            required
          />
        </div>
        <div>
          <Label htmlFor="pwd-nueva">Nueva contraseña</Label>
          <Input
            id="pwd-nueva"
            type="password"
            autoComplete="new-password"
            value={pwd}
            onChange={(e) => setPwd(e.target.value)}
            className="mt-1"
            required
            minLength={8}
          />
        </div>
        <div>
          <Label htmlFor="pwd-nueva2">Confirmar contraseña</Label>
          <Input
            id="pwd-nueva2"
            type="password"
            autoComplete="new-password"
            value={pwd2}
            onChange={(e) => setPwd2(e.target.value)}
            className="mt-1"
            required
            minLength={8}
          />
        </div>
        <Button type="submit" disabled={loading}>
          {loading ? "Guardando…" : "Actualizar contraseña"}
        </Button>
      </form>
    </Card>
  );
}
