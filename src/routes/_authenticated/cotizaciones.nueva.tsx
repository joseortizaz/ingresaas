import { createFileRoute, useNavigate } from "@tanstack/react-router";
import { useQuery } from "@tanstack/react-query";
import { supabase } from "@/integrations/supabase/client";
import { useEffect, useMemo, useState } from "react";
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
import { toast } from "sonner";
import { useConfigFiscal } from "@/hooks/use-config-fiscal";
import { opcionesItbis } from "@/lib/fiscal";
import { calcularTotales } from "@/lib/totales";
import { Plus, Trash2 } from "lucide-react";
import { fmtMoney, today } from "@/lib/format";

export const Route = createFileRoute("/_authenticated/cotizaciones/nueva")({
  component: NuevaCot,
  validateSearch: (s: Record<string, unknown>) => ({ id: (s.id as string) || undefined }),
});

type Linea = {
  descripcion: string;
  cantidad: number;
  precio: number;
  tasa_itbis: number;
  producto_id?: string | null;
};

function NuevaCot() {
  const cfg = useConfigFiscal(); // B-054
  const navigate = useNavigate();
  const { id: editId } = Route.useSearch();
  const isEdit = !!editId;
  const { data: clientes } = useQuery({
    queryKey: ["clientes-sel"],
    queryFn: async () =>
      (await supabase.from("clientes").select("id, razon_social, documento").order("razon_social"))
        .data ?? [],
  });
  const { data: productos } = useQuery({
    queryKey: ["productos-sel"],
    queryFn: async () =>
      (
        await supabase
          .from("productos")
          .select("id, nombre, codigo, precio, tasa_itbis")
          .eq("activo", true)
          .order("nombre")
      ).data ?? [],
  });
  const [clienteId, setClienteId] = useState("");
  const [fecha, setFecha] = useState(today());
  const [validez, setValidez] = useState(30);
  const [notas, setNotas] = useState("");
  const [tipoDescuento, setTipoDescuento] = useState<"monto" | "porcentaje">("monto");
  const [descuentoValor, setDescuentoValor] = useState(0);
  const [lineas, setLineas] = useState<Linea[]>([
    { descripcion: "", cantidad: 1, precio: 0, tasa_itbis: 18 },
  ]);
  // B-054: la línea vacía inicial toma la tasa principal de Configuración en cuanto se conoce
  useEffect(() => {
    if (isEdit) return;
    setLineas((ls) =>
      ls.map((l) =>
        !l.descripcion && !l.precio && !l.producto_id
          ? { ...l, tasa_itbis: cfg.itbisPrincipal }
          : l,
      ),
    );
  }, [cfg.itbisPrincipal, isEdit]);
  const [loading, setLoading] = useState(false);

  useEffect(() => {
    if (!editId) return;
    (async () => {
      const { data: cot } = await supabase
        .from("cotizaciones")
        .select("*")
        .eq("id", editId)
        .maybeSingle();
      if (!cot) return;
      if (cot.estado !== "borrador") {
        toast.error("Solo se editan cotizaciones en borrador");
        navigate({ to: "/cotizaciones" });
        return;
      }
      setClienteId(cot.cliente_id);
      setFecha(cot.fecha);
      setValidez(cot.validez_dias);
      setNotas(cot.notas ?? "");
      setTipoDescuento(cot.tipo_descuento);
      setDescuentoValor(Number(cot.descuento_valor));
      const { data: ls } = await supabase
        .from("cotizacion_lineas")
        .select("descripcion, cantidad, precio, tasa_itbis")
        .eq("cotizacion_id", editId);
      if (ls && ls.length)
        setLineas(
          ls.map((l) => ({
            descripcion: l.descripcion,
            cantidad: Number(l.cantidad),
            precio: Number(l.precio),
            tasa_itbis: Number(l.tasa_itbis),
          })),
        );
    })();
  }, [editId, navigate]);

  // D1 (U-023): ITBIS después del descuento, igual que la base
  const totales = useMemo(
    () => calcularTotales(lineas, tipoDescuento, descuentoValor),
    [lineas, descuentoValor, tipoDescuento],
  );

  const setLinea = (i: number, p: Partial<Linea>) =>
    setLineas(lineas.map((l, idx) => (idx === i ? { ...l, ...p } : l)));
  const seleccionarProducto = (i: number, productoId: string) => {
    const p = (productos ?? []).find((x) => x.id === productoId);
    if (!p) return;
    setLinea(i, {
      producto_id: p.id,
      descripcion: p.codigo ? `${p.codigo} — ${p.nombre}` : p.nombre,
      precio: Number(p.precio ?? 0),
      tasa_itbis: Number(p.tasa_itbis ?? cfg.itbisPrincipal),
    });
  };
  const addLinea = () =>
    setLineas([
      ...lineas,
      { descripcion: "", cantidad: 1, precio: 0, tasa_itbis: cfg.itbisPrincipal },
    ]);
  const delLinea = (i: number) => setLineas(lineas.filter((_, idx) => idx !== i));

  const guardar = async () => {
    if (!clienteId) return toast.error("Selecciona un cliente");
    if (lineas.some((l) => !l.descripcion || l.cantidad <= 0))
      return toast.error("Revisa las líneas");
    setLoading(true);
    const { error } = isEdit
      ? await supabase.rpc("actualizar_cotizacion", {
          _cotizacion_id: editId,
          _cliente_id: clienteId,
          _fecha: fecha,
          _validez_dias: validez,
          _tipo_descuento: tipoDescuento,
          _descuento_valor: descuentoValor,
          _notas: notas,
          _lineas: lineas,
        })
      : await supabase.rpc("crear_cotizacion", {
          _cliente_id: clienteId,
          _fecha: fecha,
          _validez_dias: validez,
          _tipo_descuento: tipoDescuento,
          _descuento_valor: descuentoValor,
          _notas: notas,
          _lineas: lineas,
        });
    setLoading(false);
    if (error) return toast.error(error.message);
    toast.success(isEdit ? "Cotización actualizada" : "Cotización creada");
    navigate({ to: "/cotizaciones" });
  };

  return (
    <div>
      <PageHeader
        title={isEdit ? "Editar cotización" : "Nueva cotización"}
        description="Presupuesto sin afectar inventario ni NCF"
      />
      <div className="grid lg:grid-cols-3 gap-4">
        <Card className="p-5 lg:col-span-2 space-y-4">
          <div className="grid grid-cols-2 gap-3">
            <div className="col-span-2">
              <Label>Cliente</Label>
              <Select value={clienteId} onValueChange={setClienteId}>
                <SelectTrigger>
                  <SelectValue placeholder="Selecciona cliente" />
                </SelectTrigger>
                <SelectContent>
                  {(clientes ?? []).map((c) => (
                    <SelectItem key={c.id} value={c.id}>
                      {c.razon_social} — {c.documento}
                    </SelectItem>
                  ))}
                </SelectContent>
              </Select>
            </div>
            <div>
              <Label>Fecha</Label>
              <Input type="date" value={fecha} onChange={(e) => setFecha(e.target.value)} />
            </div>
            <div>
              <Label>Validez (días)</Label>
              <Input
                type="number"
                value={validez}
                onChange={(e) => setValidez(Number(e.target.value))}
              />
            </div>
            <div>
              <Label>Tipo descuento</Label>
              <Select
                value={tipoDescuento}
                onValueChange={(v) => setTipoDescuento(v as typeof tipoDescuento)}
              >
                <SelectTrigger>
                  <SelectValue />
                </SelectTrigger>
                <SelectContent>
                  <SelectItem value="monto">Monto fijo (RD$)</SelectItem>
                  <SelectItem value="porcentaje">Porcentaje (%)</SelectItem>
                </SelectContent>
              </Select>
            </div>
            <div>
              <Label>Valor descuento</Label>
              <Input
                type="number"
                step="0.01"
                value={descuentoValor}
                onChange={(e) => setDescuentoValor(Number(e.target.value))}
              />
            </div>
            <div className="col-span-2">
              <Label>Notas</Label>
              <Textarea
                value={notas}
                onChange={(e) => setNotas(e.target.value)}
                placeholder="Condiciones, alcance, validez…"
              />
            </div>
          </div>

          <div>
            <div className="flex items-center justify-between mb-2">
              <Label>Líneas</Label>
              <Button size="sm" variant="outline" onClick={addLinea}>
                <Plus className="h-4 w-4 mr-1" />
                Agregar
              </Button>
            </div>
            <div className="space-y-2">
              {lineas.map((l, i) => (
                <div key={i} className="grid grid-cols-12 gap-2 items-end">
                  <div className="col-span-5 space-y-1">
                    <Select onValueChange={(v) => seleccionarProducto(i, v)}>
                      <SelectTrigger className="h-8 text-xs">
                        <SelectValue placeholder="Elegir producto…" />
                      </SelectTrigger>
                      <SelectContent>
                        {(productos ?? []).map((p) => (
                          <SelectItem key={p.id} value={p.id}>
                            {p.codigo ? `${p.codigo} — ` : ""}
                            {p.nombre} ({fmtMoney(p.precio)})
                          </SelectItem>
                        ))}
                        {(!productos || productos.length === 0) && (
                          <div className="px-2 py-1 text-xs text-muted-foreground">
                            Sin productos
                          </div>
                        )}
                      </SelectContent>
                    </Select>
                    <Input
                      placeholder="Descripción"
                      value={l.descripcion}
                      onChange={(e) => setLinea(i, { descripcion: e.target.value })}
                    />
                  </div>
                  <div className="col-span-2">
                    <Input
                      type="number"
                      step="0.001"
                      value={l.cantidad}
                      onChange={(e) => setLinea(i, { cantidad: Number(e.target.value) })}
                    />
                  </div>
                  <div className="col-span-2">
                    <Input
                      type="number"
                      step="0.01"
                      value={l.precio}
                      onChange={(e) => setLinea(i, { precio: Number(e.target.value) })}
                    />
                  </div>
                  <div className="col-span-2">
                    <Select
                      value={String(l.tasa_itbis)}
                      onValueChange={(v) => setLinea(i, { tasa_itbis: Number(v) })}
                    >
                      <SelectTrigger>
                        <SelectValue />
                      </SelectTrigger>
                      <SelectContent>
                        {/* B-054: tasas de Configuración (y la de la línea si es otra) */}
                        {opcionesItbis(cfg, l.tasa_itbis).map((t) => (
                          <SelectItem key={t} value={String(t)}>
                            {t === 0 ? "Exento 0%" : `ITBIS ${t}%`}
                          </SelectItem>
                        ))}
                      </SelectContent>
                    </Select>
                  </div>
                  <div className="col-span-1">
                    <Button variant="ghost" size="icon" onClick={() => delLinea(i)}>
                      <Trash2 className="h-4 w-4" />
                    </Button>
                  </div>
                </div>
              ))}
            </div>
          </div>
        </Card>

        <Card className="p-5 h-fit space-y-3">
          <h3 className="font-semibold">Resumen</h3>
          <div className="flex justify-between text-sm">
            <span>Subtotal</span>
            <span>{fmtMoney(totales.subtotal)}</span>
          </div>
          <div className="flex justify-between text-sm">
            <span>Descuento {tipoDescuento === "porcentaje" ? `(${descuentoValor}%)` : ""}</span>
            <span>− {fmtMoney(totales.descuento)}</span>
          </div>
          <div className="flex justify-between text-sm">
            <span>ITBIS</span>
            <span>{fmtMoney(totales.itbis)}</span>
          </div>
          <div className="flex justify-between text-lg font-bold border-t border-border pt-3">
            <span>Total</span>
            <span>{fmtMoney(totales.total)}</span>
          </div>
          <Button className="w-full" onClick={guardar} disabled={loading}>
            {loading ? "Guardando…" : "Guardar cotización"}
          </Button>
        </Card>
      </div>
    </div>
  );
}
