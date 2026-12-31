import { createFileRoute, Link } from "@tanstack/react-router";
import { useQuery, useQueryClient } from "@tanstack/react-query";
import { supabase } from "@/integrations/supabase/client";
import { PageHeader } from "@/components/PageHeader";
import { Card } from "@/components/ui/card";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Textarea } from "@/components/ui/textarea";
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from "@/components/ui/select";
import { Switch } from "@/components/ui/switch";
import {
  Dialog,
  DialogContent,
  DialogHeader,
  DialogTitle,
  DialogTrigger,
} from "@/components/ui/dialog";
import { Badge } from "@/components/ui/badge";
import { useState } from "react";
import { toast } from "sonner";
import { NULO } from "@/lib/rpc";
import { fmtMoney, fmtDate, today } from "@/lib/format";
import { Plus } from "lucide-react";

export const Route = createFileRoute("/_authenticated/nomina/prestamos")({ component: Prestamos });

function Prestamos() {
  const qc = useQueryClient();
  const [open, setOpen] = useState(false);
  // los importes guardan lo que se escribe (texto) y se convierten al guardar, como antes
  const [f, setF] = useState<{
    empleado_id: string;
    fecha_inicio: string;
    monto_original: number | string;
    cuota: number | string;
    descontar_en_nomina: boolean;
    notas: string;
    cuenta_pago_id: string;
  }>({
    empleado_id: "",
    fecha_inicio: today(),
    monto_original: 0,
    cuota: 0,
    descontar_en_nomina: true,
    notas: "",
    cuenta_pago_id: "",
  });
  const { data: cuentasPago } = useQuery({
    queryKey: ["cuentas-caja-banco"],
    queryFn: async () =>
      (
        await supabase
          .from("cuentas_contables")
          .select("id, codigo, nombre")
          .eq("es_movimiento", true)
          .like("codigo", "1.1.01.%")
          .order("codigo")
      ).data ?? [],
  });
  const [guardando, setGuardando] = useState(false);

  const { data: prestamos } = useQuery({
    queryKey: ["prestamos"],
    queryFn: async () =>
      (
        await supabase
          .from("prestamos_empleado")
          .select("*, empleados(nombres, apellidos, cedula)")
          .order("created_at", { ascending: false })
      ).data ?? [],
  });
  const { data: empleados } = useQuery({
    queryKey: ["empleados-activos"],
    queryFn: async () =>
      (
        await supabase
          .from("empleados")
          .select("id, nombres, apellidos, cedula")
          .eq("estado", "activo")
          .order("apellidos")
      ).data ?? [],
  });

  const guardar = async () => {
    if (!f.empleado_id || Number(f.monto_original) <= 0)
      return toast.error("Empleado y monto requeridos");
    if (!f.cuenta_pago_id) return toast.error("Elige de qué cuenta sale el dinero");
    if (guardando) return;
    // C3 (B-013): se registra con su asiento (débito Préstamos a Empleados, crédito caja o banco)
    setGuardando(true);
    const { error } = await supabase.rpc("registrar_prestamo_empleado", {
      _empleado_id: f.empleado_id,
      _monto: Number(f.monto_original),
      _cuota: Number(f.cuota),
      _fecha: f.fecha_inicio,
      _cuenta_pago_id: f.cuenta_pago_id,
      _descontar_en_nomina: f.descontar_en_nomina,
      _notas: f.notas || NULO,
    });
    setGuardando(false);
    if (error) return toast.error(error.message);
    toast.success("Préstamo registrado");
    qc.invalidateQueries({ queryKey: ["prestamos"] });
    setOpen(false);
    setF({
      empleado_id: "",
      fecha_inicio: today(),
      monto_original: 0,
      cuota: 0,
      descontar_en_nomina: true,
      notas: "",
      cuenta_pago_id: "",
    });
  };

  // C4b (B-077): cancelar con saldo registra el asiento (devuelto a caja o banco, o condonado como gasto de personal)
  type Prestamo = NonNullable<typeof prestamos>[number];
  const [cancelando, setCancelando] = useState<Prestamo | null>(null);
  const [cancel, setCancel] = useState<{ forma: string; cuenta: string; fecha: string }>({
    forma: "devuelto",
    cuenta: "",
    fecha: today(),
  });
  const [cancelGuardando, setCancelGuardando] = useState(false);
  const abrirCancelar = (p: Prestamo) => {
    setCancel({ forma: "devuelto", cuenta: "", fecha: today() });
    setCancelando(p);
  };
  const confirmarCancelar = async () => {
    if (!cancelando || cancelGuardando) return;
    const conSaldo = Number(cancelando.saldo) > 0;
    if (conSaldo && cancel.forma === "devuelto" && !cancel.cuenta)
      return toast.error("Elige la cuenta donde entra el dinero");
    setCancelGuardando(true);
    const { error } = await supabase.rpc("cancelar_prestamo_empleado", {
      _prestamo_id: cancelando.id,
      _forma: cancel.forma,
      _cuenta_pago_id: cancel.forma === "devuelto" && cancel.cuenta ? cancel.cuenta : undefined,
      _fecha: cancel.fecha,
    });
    setCancelGuardando(false);
    if (error) return toast.error(error.message);
    toast.success(conSaldo ? "Préstamo cancelado y asiento registrado" : "Préstamo cancelado");
    setCancelando(null);
    qc.invalidateQueries({ queryKey: ["prestamos"] });
  };

  return (
    <div>
      <PageHeader
        title="Préstamos a empleados"
        description="Adelantos y préstamos que se descuentan automáticamente en cada nómina"
        action={
          <div className="flex gap-2">
            <Link to="/nomina">
              <Button variant="outline" size="sm">
                Volver
              </Button>
            </Link>
            <Dialog open={open} onOpenChange={setOpen}>
              <DialogTrigger asChild>
                <Button size="sm">
                  <Plus className="h-4 w-4 mr-1" />
                  Nuevo préstamo
                </Button>
              </DialogTrigger>
              <DialogContent>
                <DialogHeader>
                  <DialogTitle>Nuevo préstamo</DialogTitle>
                </DialogHeader>
                <div className="space-y-3">
                  <div>
                    <Label>Empleado</Label>
                    <Select
                      value={f.empleado_id}
                      onValueChange={(v) => setF({ ...f, empleado_id: v })}
                    >
                      <SelectTrigger>
                        <SelectValue placeholder="Seleccione…" />
                      </SelectTrigger>
                      <SelectContent>
                        {(empleados ?? []).map((e) => (
                          <SelectItem key={e.id} value={e.id}>
                            {e.apellidos}, {e.nombres}
                          </SelectItem>
                        ))}
                      </SelectContent>
                    </Select>
                  </div>
                  <div className="grid grid-cols-3 gap-3">
                    <div>
                      <Label>Fecha</Label>
                      <Input
                        type="date"
                        value={f.fecha_inicio}
                        onChange={(e) => setF({ ...f, fecha_inicio: e.target.value })}
                      />
                    </div>
                    <div>
                      <Label>Monto total</Label>
                      <Input
                        type="number"
                        step="0.01"
                        value={f.monto_original}
                        onChange={(e) => setF({ ...f, monto_original: e.target.value })}
                      />
                    </div>
                    <div>
                      <Label>Cuota mensual</Label>
                      <Input
                        type="number"
                        step="0.01"
                        value={f.cuota}
                        onChange={(e) => setF({ ...f, cuota: e.target.value })}
                      />
                    </div>
                  </div>
                  <div>
                    <Label>Sale de</Label>
                    <Select
                      value={f.cuenta_pago_id}
                      onValueChange={(v) => setF({ ...f, cuenta_pago_id: v })}
                    >
                      <SelectTrigger>
                        <SelectValue placeholder="Caja o banco…" />
                      </SelectTrigger>
                      <SelectContent>
                        {(cuentasPago ?? []).map((c) => (
                          <SelectItem key={c.id} value={c.id}>
                            {c.codigo} · {c.nombre}
                          </SelectItem>
                        ))}
                      </SelectContent>
                    </Select>
                  </div>
                  <div className="flex items-center gap-2">
                    <Switch
                      checked={f.descontar_en_nomina}
                      onCheckedChange={(v) => setF({ ...f, descontar_en_nomina: v })}
                    />
                    <Label>Descontar en nómina automáticamente</Label>
                  </div>
                  <div>
                    <Label>Notas</Label>
                    <Textarea
                      value={f.notas}
                      onChange={(e) => setF({ ...f, notas: e.target.value })}
                    />
                  </div>
                  <Button onClick={guardar} className="w-full" disabled={guardando}>
                    {guardando ? "Guardando…" : "Guardar"}
                  </Button>
                </div>
              </DialogContent>
            </Dialog>
          </div>
        }
      />
      <Card className="p-0 overflow-x-auto">
        <table className="w-full text-sm">
          <thead className="bg-secondary">
            <tr>
              <th className="text-left p-3">Empleado</th>
              <th className="text-left p-3">Inicio</th>
              <th className="text-right p-3">Monto</th>
              <th className="text-right p-3">Saldo</th>
              <th className="text-right p-3">Cuota</th>
              <th className="text-left p-3">Estado</th>
              <th className="p-3"></th>
            </tr>
          </thead>
          <tbody>
            {(prestamos ?? []).map((p) => (
              <tr key={p.id} className="border-t border-border">
                <td className="p-3">
                  {p.empleados?.apellidos}, {p.empleados?.nombres}
                  <div className="text-xs text-muted-foreground font-mono">
                    {p.empleados?.cedula}
                  </div>
                </td>
                <td className="p-3 text-xs">{fmtDate(p.fecha_inicio)}</td>
                <td className="p-3 text-right">{fmtMoney(p.monto_original)}</td>
                <td className="p-3 text-right font-semibold">{fmtMoney(p.saldo)}</td>
                <td className="p-3 text-right">
                  {fmtMoney(p.cuota)}
                  {p.descontar_en_nomina && (
                    <div className="text-xs text-muted-foreground">auto</div>
                  )}
                </td>
                <td className="p-3">
                  <Badge variant={p.estado === "activo" ? "default" : "secondary"}>
                    {p.estado}
                  </Badge>
                </td>
                <td className="p-3 text-right">
                  {p.estado === "activo" && (
                    <Button variant="ghost" size="sm" onClick={() => abrirCancelar(p)}>
                      Cancelar
                    </Button>
                  )}
                </td>
              </tr>
            ))}
            {(!prestamos || prestamos.length === 0) && (
              <tr>
                <td colSpan={7} className="p-6 text-center text-muted-foreground">
                  No hay préstamos registrados.
                </td>
              </tr>
            )}
          </tbody>
        </table>
      </Card>
      <Dialog
        open={!!cancelando}
        onOpenChange={(o) => {
          if (!o) setCancelando(null);
        }}
      >
        <DialogContent>
          <DialogHeader>
            <DialogTitle>Cancelar préstamo</DialogTitle>
          </DialogHeader>
          {cancelando && (
            <div className="space-y-3">
              <p className="text-sm">
                {cancelando.empleados?.apellidos}, {cancelando.empleados?.nombres} · saldo pendiente{" "}
                <strong>{fmtMoney(cancelando.saldo)}</strong>
              </p>
              {Number(cancelando.saldo) > 0 ? (
                <>
                  <div>
                    <Label>¿Qué pasa con el saldo?</Label>
                    <Select
                      value={cancel.forma}
                      onValueChange={(v) => setCancel({ ...cancel, forma: v })}
                    >
                      <SelectTrigger>
                        <SelectValue />
                      </SelectTrigger>
                      <SelectContent>
                        <SelectItem value="devuelto">El empleado lo devolvió</SelectItem>
                        <SelectItem value="condonado">Se condona (gasto de personal)</SelectItem>
                      </SelectContent>
                    </Select>
                  </div>
                  {cancel.forma === "devuelto" && (
                    <div>
                      <Label>Entra en</Label>
                      <Select
                        value={cancel.cuenta}
                        onValueChange={(v) => setCancel({ ...cancel, cuenta: v })}
                      >
                        <SelectTrigger>
                          <SelectValue placeholder="Caja o banco…" />
                        </SelectTrigger>
                        <SelectContent>
                          {(cuentasPago ?? []).map((c) => (
                            <SelectItem key={c.id} value={c.id}>
                              {c.codigo} · {c.nombre}
                            </SelectItem>
                          ))}
                        </SelectContent>
                      </Select>
                    </div>
                  )}
                  {cancel.forma === "condonado" && (
                    <p className="text-xs text-muted-foreground">
                      El saldo se registra como gasto en 6.1.02.01 Sueldos y Salarios.
                    </p>
                  )}
                  <div>
                    <Label>Fecha</Label>
                    <Input
                      type="date"
                      value={cancel.fecha}
                      onChange={(e) => setCancel({ ...cancel, fecha: e.target.value })}
                    />
                  </div>
                </>
              ) : (
                <p className="text-sm text-muted-foreground">
                  No tiene saldo pendiente: solo cambia el estado.
                </p>
              )}
              <Button
                onClick={confirmarCancelar}
                className="w-full"
                variant="destructive"
                disabled={cancelGuardando}
              >
                {cancelGuardando ? "Guardando…" : "Cancelar préstamo"}
              </Button>
            </div>
          )}
        </DialogContent>
      </Dialog>
    </div>
  );
}
