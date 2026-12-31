import { createFileRoute, useNavigate } from "@tanstack/react-router";
import { useQuery } from "@tanstack/react-query";
import { supabase } from "@/integrations/supabase/client";
import { useEffect, useMemo, useState } from "react";
import { PageHeader } from "@/components/PageHeader";
import { Card } from "@/components/ui/card";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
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
import { fmtMoney, fmtDate, today } from "@/lib/format";
import { AvisoNcf } from "@/components/AvisoNcf";

export const Route = createFileRoute("/_authenticated/facturas/nueva")({
  component: NuevaFactura,
  validateSearch: (s: Record<string, unknown>) => ({ id: (s.id as string) || undefined }),
});

type Linea = {
  descripcion: string;
  cantidad: number;
  precio: number;
  tasa_itbis: number;
  producto_id?: string | null;
};
type Cuota = { fecha: string; monto: number };

function NuevaFactura() {
  const cfg = useConfigFiscal(); // B-054
  const navigate = useNavigate();
  const { id: editId } = Route.useSearch();
  const isEdit = !!editId;
  const [ncfActual, setNcfActual] = useState<string>("");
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
          .select("id, nombre, codigo, precio, tasa_itbis, stock, controla_inventario")
          .eq("activo", true)
          .order("nombre")
      ).data ?? [],
  });
  const [clienteId, setClienteId] = useState("");
  const [tipoNcf, setTipoNcf] = useState<"B01" | "B02" | "B04" | "B15">("B02");
  const [condicion, setCondicion] = useState<"contado" | "credito">("contado");
  const [fecha, setFecha] = useState(today());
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
  const [cuotas, setCuotas] = useState<Cuota[]>([]);
  const [pagoInicial, setPagoInicial] = useState<number>(0);
  const [diasCredito, setDiasCredito] = useState<number>(30);
  const [loading, setLoading] = useState(false);

  useEffect(() => {
    if (!editId) return;
    (async () => {
      const { data: f } = await supabase
        .from("facturas")
        .select("*")
        .eq("id", editId)
        .maybeSingle();
      if (!f) return;
      if (f.estado === "anulada" || f.estado === "cerrada") {
        toast.error(`Factura ${f.estado} no puede editarse`);
        navigate({ to: "/facturas" });
        return;
      }
      setNcfActual(f.ncf);
      setClienteId(f.cliente_id);
      setTipoNcf(f.tipo_ncf);
      setCondicion(f.condicion_pago);
      setFecha(f.fecha);
      setTipoDescuento(f.tipo_descuento);
      setDescuentoValor(Number(f.descuento_valor));
      if (f.condicion_pago === "credito" && f.fecha_vencimiento) {
        const dias = Math.round(
          (new Date(f.fecha_vencimiento + "T00:00:00Z").getTime() -
            new Date(f.fecha + "T00:00:00Z").getTime()) /
            86400000,
        );
        if (dias > 0) setDiasCredito(dias);
      }
      const { data: ls } = await supabase
        .from("factura_lineas")
        .select("descripcion, cantidad, precio, tasa_itbis, producto_id")
        .eq("factura_id", editId);
      if (ls && ls.length)
        setLineas(
          ls.map((l) => ({
            descripcion: l.descripcion,
            cantidad: Number(l.cantidad),
            precio: Number(l.precio),
            tasa_itbis: Number(l.tasa_itbis),
            producto_id: l.producto_id,
          })),
        );
      const { data: cs } = await supabase
        .from("factura_cuotas")
        .select("fecha_vencimiento, monto, numero_cuota")
        .eq("factura_id", editId)
        .order("numero_cuota");
      if (cs && cs.length)
        setCuotas(cs.map((c) => ({ fecha: c.fecha_vencimiento, monto: Number(c.monto) })));
    })();
  }, [editId, navigate]);

  // D1 (U-023): ITBIS después del descuento, igual que la base
  const totales = useMemo(
    () => calcularTotales(lineas, tipoDescuento, descuentoValor),
    [lineas, descuentoValor, tipoDescuento],
  );

  const setLinea = (i: number, patch: Partial<Linea>) =>
    setLineas(lineas.map((l, idx) => (idx === i ? { ...l, ...patch } : l)));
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

  const addCuota = () => setCuotas([...cuotas, { fecha: today(), monto: 0 }]);
  const setCuota = (i: number, patch: Partial<Cuota>) =>
    setCuotas(cuotas.map((c, idx) => (idx === i ? { ...c, ...patch } : c)));
  const delCuota = (i: number) => setCuotas(cuotas.filter((_, idx) => idx !== i));
  const distribuirCuotas = (n: number) => {
    if (n < 1) return;
    const inicial = Math.max(0, Math.min(pagoInicial || 0, totales.total));
    const restante = Math.max(0, totales.total - inicial);
    const monto = Number((restante / n).toFixed(2));
    const base = new Date(fecha);
    setCuotas(
      Array.from({ length: n }, (_, i) => {
        const d = new Date(base);
        d.setMonth(d.getMonth() + i + 1);
        return { fecha: d.toISOString().slice(0, 10), monto };
      }),
    );
  };

  const guardar = async () => {
    if (!clienteId) return toast.error("Selecciona un cliente");
    if (lineas.some((l) => !l.descripcion || l.cantidad <= 0 || l.precio < 0))
      return toast.error("Revisa las líneas");
    const inicial = Math.max(0, Math.min(pagoInicial || 0, totales.total));
    if (condicion === "credito" && cuotas.length > 0) {
      const suma = cuotas.reduce((s, c) => s + Number(c.monto), 0);
      const saldoAFinanciar = Math.max(0, totales.total - inicial);
      if (Math.abs(suma - saldoAFinanciar) > 0.05) {
        return toast.error(
          `La suma de las cuotas (${suma.toFixed(2)}) no coincide con el saldo a financiar (${saldoAFinanciar.toFixed(2)}) = total (${totales.total.toFixed(2)}) − pago inicial (${inicial.toFixed(2)})`,
        );
      }
    }
    setLoading(true);
    const { data, error } = isEdit
      ? await supabase.rpc("actualizar_factura", {
          _factura_id: editId,
          _cliente_id: clienteId,
          _condicion: condicion,
          _fecha: fecha,
          _tipo_descuento: tipoDescuento,
          _descuento_valor: descuentoValor,
          _lineas: lineas,
          _cuotas: condicion === "credito" && cuotas.length > 0 ? cuotas : null,
        })
      : await supabase.rpc("crear_factura", {
          _cliente_id: clienteId,
          _tipo_ncf: tipoNcf,
          _condicion: condicion,
          _fecha: fecha,
          _tipo_descuento: tipoDescuento,
          _descuento_valor: descuentoValor,
          _lineas: lineas,
          _cuotas: condicion === "credito" && cuotas.length > 0 ? cuotas : null,
        });
    if (error) {
      setLoading(false);
      return toast.error(error.message);
    }

    const facturaId = (isEdit ? editId : (data as string)) as string;

    // Vencimiento / plazo de crédito: crear_factura y actualizar_factura no
    // guardan facturas.fecha_vencimiento (no está en su firma), así que se
    // completa aquí con un UPDATE directo. Si hay plan de cuotas, el
    // vencimiento "real" de la factura es el de la última cuota; si es
    // crédito a pago único, se calcula a partir de los días de crédito.
    let fechaVencimientoFinal: string | null = null;
    if (condicion === "credito") {
      if (cuotas.length > 0) {
        fechaVencimientoFinal = cuotas.reduce(
          (max, c) => (c.fecha > max ? c.fecha : max),
          cuotas[0].fecha,
        );
      } else if (diasCredito > 0) {
        const base = new Date(fecha + "T00:00:00Z");
        base.setUTCDate(base.getUTCDate() + diasCredito);
        fechaVencimientoFinal = base.toISOString().slice(0, 10);
      }
    }
    const { error: errVenc } = await supabase
      .from("facturas")
      .update({ fecha_vencimiento: fechaVencimientoFinal })
      .eq("id", facturaId);
    if (errVenc) {
      console.error("No se pudo guardar el vencimiento de la factura", errVenc);
    }

    // Factura nueva a crédito con pago inicial: registrarlo ya mismo como un
    // cobro real (entra a caja y cancela parte de la cuenta por cobrar). Sin
    // esto la factura queda registrada como si se debiera el total completo,
    // aunque ya se haya cobrado parte por adelantado. Solo aplica al crear
    // (no al editar) para no duplicar el cobro en cada guardado.
    if (!isEdit && condicion === "credito" && inicial > 0) {
      const { error: errCobro } = await supabase.rpc("registrar_cobro", {
        _factura_id: data as string,
        _monto: inicial,
        _metodo: "Pago inicial",
        _fecha: fecha,
      });
      if (errCobro) {
        setLoading(false);
        toast.error(
          `Factura creada, pero no se pudo registrar el pago inicial (${errCobro.message}). Regístralo manualmente desde Cobros.`,
        );
        navigate({ to: "/facturas" });
        return;
      }
    }

    setLoading(false);
    toast.success(
      isEdit
        ? "Factura actualizada"
        : `Factura creada con NCF asignado${inicial > 0 ? " y pago inicial registrado" : ""}`,
    );
    navigate({ to: "/facturas" });
  };

  return (
    <div>
      <PageHeader
        title={isEdit ? `Editar factura ${ncfActual}` : "Nueva factura"}
        description={
          isEdit
            ? "El NCF se conserva. El asiento contable se regenera."
            : "El NCF se asigna automáticamente al guardar"
        }
      />
      <div className="grid lg:grid-cols-3 gap-4">
        <Card className="p-5 lg:col-span-2 space-y-4">
          <div className="grid grid-cols-2 gap-3">
            <div className="col-span-2">
              <Label htmlFor="fac-cliente">Cliente</Label>
              <Select value={clienteId} onValueChange={setClienteId}>
                <SelectTrigger id="fac-cliente">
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
              <Label htmlFor="fac-tipo-ncf">Tipo NCF</Label>
              <Select
                value={tipoNcf}
                onValueChange={(v) => setTipoNcf(v as typeof tipoNcf)}
                disabled={isEdit}
              >
                <SelectTrigger id="fac-tipo-ncf">
                  <SelectValue />
                </SelectTrigger>
                <SelectContent>
                  <SelectItem value="B01">B01 - Crédito Fiscal</SelectItem>
                  <SelectItem value="B02">B02 - Consumo</SelectItem>
                  <SelectItem value="B15">B15 - Gubernamental</SelectItem>
                </SelectContent>
              </Select>
              {!isEdit && (
                <div className="mt-2">
                  <AvisoNcf tipo={tipoNcf} />
                </div>
              )}
            </div>
            <div>
              <Label htmlFor="fac-condicion">Condición</Label>
              <Select value={condicion} onValueChange={(v) => setCondicion(v as typeof condicion)}>
                <SelectTrigger id="fac-condicion">
                  <SelectValue />
                </SelectTrigger>
                <SelectContent>
                  <SelectItem value="contado">Contado</SelectItem>
                  <SelectItem value="credito">Crédito</SelectItem>
                </SelectContent>
              </Select>
            </div>
            <div>
              <Label htmlFor="fac-fecha">Fecha</Label>
              <Input
                id="fac-fecha"
                type="date"
                value={fecha}
                onChange={(e) => setFecha(e.target.value)}
              />
            </div>
            <div>
              <Label htmlFor="fac-tipo-desc">Tipo descuento</Label>
              <Select
                value={tipoDescuento}
                onValueChange={(v) => setTipoDescuento(v as typeof tipoDescuento)}
              >
                <SelectTrigger id="fac-tipo-desc">
                  <SelectValue />
                </SelectTrigger>
                <SelectContent>
                  <SelectItem value="monto">Monto fijo (RD$)</SelectItem>
                  <SelectItem value="porcentaje">Porcentaje (%)</SelectItem>
                </SelectContent>
              </Select>
            </div>
            <div>
              <Label htmlFor="fac-desc-valor">Valor descuento</Label>
              <Input
                id="fac-desc-valor"
                type="number"
                step="0.01"
                value={descuentoValor}
                onChange={(e) => setDescuentoValor(Number(e.target.value))}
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
                      placeholder="Cant"
                      value={l.cantidad}
                      onChange={(e) => setLinea(i, { cantidad: Number(e.target.value) })}
                    />
                  </div>
                  <div className="col-span-2">
                    <Input
                      type="number"
                      step="0.01"
                      placeholder="Precio"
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
                    <Button
                      variant="ghost"
                      size="icon"
                      aria-label="Eliminar línea"
                      onClick={() => delLinea(i)}
                    >
                      <Trash2 className="h-4 w-4" />
                    </Button>
                  </div>
                </div>
              ))}
            </div>
          </div>

          {condicion === "credito" && (
            <div className="border-t border-border pt-4">
              <div className="flex items-center justify-between mb-2">
                <Label>Plan de cuotas</Label>
                <div className="flex gap-2">
                  <Select onValueChange={(v) => distribuirCuotas(Number(v))}>
                    <SelectTrigger className="w-40">
                      <SelectValue placeholder="Dividir en…" />
                    </SelectTrigger>
                    <SelectContent>
                      {Array.from({ length: 11 }, (_, i) => i + 2).map((n) => (
                        <SelectItem key={n} value={String(n)}>
                          {n} cuotas
                        </SelectItem>
                      ))}
                    </SelectContent>
                  </Select>
                  <Button size="sm" variant="outline" onClick={addCuota}>
                    <Plus className="h-4 w-4 mr-1" />
                    Cuota
                  </Button>
                </div>
              </div>
              <div className="grid grid-cols-12 gap-2 items-end mb-3">
                <div className="col-span-4">
                  <Label className="text-xs">Pago inicial (opcional)</Label>
                </div>
                <div className="col-span-5">
                  <Input
                    type="number"
                    step="0.01"
                    min={0}
                    value={pagoInicial}
                    onChange={(e) => setPagoInicial(Number(e.target.value))}
                    placeholder="0.00"
                  />
                </div>
                <div className="col-span-3 text-xs text-muted-foreground pb-2">
                  Saldo a financiar: {fmtMoney(Math.max(0, totales.total - (pagoInicial || 0)))}
                </div>
              </div>
              {cuotas.length === 0 && (
                <div className="grid grid-cols-12 gap-2 items-end mb-3">
                  <div className="col-span-4">
                    <Label htmlFor="fac-dias-credito" className="text-xs">
                      Días de crédito
                    </Label>
                    <Input
                      id="fac-dias-credito"
                      type="number"
                      min={0}
                      step="1"
                      value={diasCredito}
                      onChange={(e) => setDiasCredito(Number(e.target.value))}
                    />
                  </div>
                  <div className="col-span-8 text-xs text-muted-foreground pb-2">
                    {diasCredito > 0
                      ? `Pago único a crédito. Vence el ${fmtDate(new Date(new Date(fecha + "T00:00:00Z").getTime() + diasCredito * 86400000).toISOString().slice(0, 10))}.`
                      : "Sin plazo definido: la factura queda a crédito sin fecha de vencimiento."}
                  </div>
                </div>
              )}
              <div className="space-y-2">
                {cuotas.map((c, i) => (
                  <div key={i} className="grid grid-cols-12 gap-2 items-end">
                    <div className="col-span-2 text-sm text-muted-foreground pb-2">
                      Cuota {i + 1}
                    </div>
                    <div className="col-span-4">
                      <Input
                        type="date"
                        value={c.fecha}
                        onChange={(e) => setCuota(i, { fecha: e.target.value })}
                      />
                    </div>
                    <div className="col-span-5">
                      <Input
                        type="number"
                        step="0.01"
                        value={c.monto}
                        onChange={(e) => setCuota(i, { monto: Number(e.target.value) })}
                      />
                    </div>
                    <div className="col-span-1">
                      <Button
                        variant="ghost"
                        size="icon"
                        aria-label="Eliminar cuota"
                        onClick={() => delCuota(i)}
                      >
                        <Trash2 className="h-4 w-4" />
                      </Button>
                    </div>
                  </div>
                ))}
              </div>
            </div>
          )}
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
            {loading ? "Guardando…" : "Guardar factura"}
          </Button>
        </Card>
      </div>
    </div>
  );
}
