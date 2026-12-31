import { createFileRoute, Link } from "@tanstack/react-router";
import { useQuery, useMutation, useQueryClient } from "@tanstack/react-query";
import { supabase } from "@/integrations/supabase/client";
import { PageHeader } from "@/components/PageHeader";
import { Card } from "@/components/ui/card";
import { Button } from "@/components/ui/button";
import { Plus, FileCheck, Pencil, FileDown } from "lucide-react";
import { fmtMoney, fmtDate } from "@/lib/format";
import { toast } from "sonner";
import { useNavigate } from "@tanstack/react-router";
import { generateFacturaPdf } from "@/lib/factura-pdf";
import { useState } from "react";
import { Dialog, DialogContent, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import { Label } from "@/components/ui/label";
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from "@/components/ui/select";
import { AvisoNcf } from "@/components/AvisoNcf";
import { mensajeError } from "@/lib/errores";

export const Route = createFileRoute("/_authenticated/cotizaciones/")({ component: Cotizaciones });

function Cotizaciones() {
  const qc = useQueryClient();
  const navigate = useNavigate();
  const { data, error: errLista } = useQuery({
    queryKey: ["cotizaciones"],
    queryFn: async () => {
      const { data, error } = await supabase
        .from("cotizaciones")
        .select("*, clientes(razon_social)")
        .order("created_at", { ascending: false });
      if (error) throw error; // antes se ignoraba y la lista salía vacía sin avisar
      return data ?? [];
    },
  });

  const cambiarEstado = useMutation({
    mutationFn: async ({
      id,
      estado,
    }: {
      id: string;
      estado: "borrador" | "enviada" | "aprobada" | "rechazada" | "convertida" | "vencida";
    }) => {
      const { error } = await supabase.from("cotizaciones").update({ estado }).eq("id", id);
      if (error) throw error;
    },
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ["cotizaciones"] });
      toast.success("Estado actualizado");
    },
    onError: (e) => toast.error(e.message),
  });

  const descargarPdf = async (cotizacionId: string) => {
    try {
      const [{ data: cot }, { data: lineas }, { data: tenantRows }] = await Promise.all([
        supabase
          .from("cotizaciones")
          .select("*, clientes(razon_social, documento, email, telefono, direccion)")
          .eq("id", cotizacionId)
          .maybeSingle(),
        supabase
          .from("cotizacion_lineas")
          .select("descripcion, cantidad, precio, subtotal")
          .eq("cotizacion_id", cotizacionId),
        supabase
          .from("tenants")
          .select("razon_social, nombre_comercial, rnc, direccion, telefono, logo_url")
          .limit(1),
      ]);
      if (!cot) return toast.error("Cotización no encontrada");
      const t = tenantRows?.[0];
      const c = cot.clientes;
      let logoUrl: string | null = null;
      if (t?.logo_url) {
        const { data: sig } = await supabase.storage
          .from("tenant-assets")
          .createSignedUrl(t?.logo_url, 3600);
        logoUrl = sig?.signedUrl ?? null;
      }
      const validoHasta = new Date(
        new Date(cot.fecha + "T00:00:00Z").getTime() + Number(cot.validez_dias || 0) * 86400000,
      )
        .toISOString()
        .slice(0, 10);
      const doc = await generateFacturaPdf({
        documentTitle: "COTIZACIÓN",
        clienteLabel: "COTIZAR A",
        companyName: t?.nombre_comercial || t?.razon_social || "",
        companyRnc: t?.rnc,
        companyAddress: t?.direccion,
        companyPhone: t?.telefono,
        companyEmail: null,
        companyLogoUrl: logoUrl,
        ncf: cot.numero,
        fechaEmision: fmtDate(cot.fecha),
        condicionTexto: `Válida por ${cot.validez_dias} días (vence ${fmtDate(validoHasta)})`,
        estadoTitulo: "VÁLIDA HASTA",
        estado: fmtDate(validoHasta),
        clienteNombre: c?.razon_social || "—",
        clienteDocumento: c?.documento,
        clienteEmail: c?.email,
        clienteTelefono: c?.telefono,
        clienteDireccion: c?.direccion,
        lineas: (lineas ?? []).map((l) => ({
          descripcion: l.descripcion,
          cantidad: Number(l.cantidad),
          precio: Number(l.precio),
          subtotal: Number(l.subtotal),
        })),
        subtotal: Number(cot.subtotal),
        descuento: Number(cot.descuento ?? 0),
        itbis: Number(cot.itbis ?? 0),
        total: Number(cot.total),
      });
      doc.save(`${cot.numero}.pdf`);
    } catch (e) {
      toast.error(mensajeError(e) ?? "Error al generar PDF");
    }
  };

  // C2c (B-029): se eligen tipo NCF y condición; el botón se desactiva mientras se factura (sin doble clic)
  const [convirtiendo, setConvirtiendo] = useState<{ id: string; numero: string } | null>(null);
  const [tipoNcf, setTipoNcf] = useState<"B01" | "B02" | "B15">("B02");
  const [condicion, setCondicion] = useState<"contado" | "credito">("contado");
  const [enviando, setEnviando] = useState(false);
  const abrirConvertir = (c: { id: string; numero: string }) => {
    setTipoNcf("B02");
    setCondicion("contado");
    setConvirtiendo({ id: c.id, numero: c.numero });
  };
  const convertir = async () => {
    if (!convirtiendo || enviando) return;
    setEnviando(true);
    const { error } = await supabase.rpc("convertir_cotizacion_a_factura", {
      _cotizacion_id: convirtiendo.id,
      _tipo_ncf: tipoNcf,
      _condicion: condicion,
      _cuotas: null,
    });
    setEnviando(false);
    if (error) {
      qc.invalidateQueries({ queryKey: ["cotizaciones"] });
      return toast.error(error.message);
    }
    setConvirtiendo(null);
    toast.success("Cotización convertida a factura");
    qc.invalidateQueries({ queryKey: ["cotizaciones"] });
    qc.invalidateQueries({ queryKey: ["estado-ncf"] });
    navigate({ to: "/facturas" });
  };

  const colorEstado = (e: string) =>
    (
      ({
        borrador: "text-muted-foreground",
        enviada: "text-blue-600",
        aprobada: "text-green-600",
        rechazada: "text-destructive",
        convertida: "text-primary",
        vencida: "text-amber-600",
      }) as Record<string, string>
    )[e] ?? "";

  return (
    <div>
      <PageHeader
        title="Cotizaciones"
        description="Presupuestos enviados a clientes antes de facturar"
        action={
          <Link to="/cotizaciones/nueva" search={{ id: undefined }}>
            <Button>
              <Plus className="h-4 w-4 mr-2" />
              Nueva cotización
            </Button>
          </Link>
        }
      />
      <Card className="p-0 overflow-x-auto">
        <table className="w-full text-sm">
          <thead className="bg-secondary">
            <tr>
              <th className="text-left p-3">Número</th>
              <th className="text-left p-3">Fecha</th>
              <th className="text-left p-3">Cliente</th>
              <th className="text-right p-3">Total</th>
              <th className="text-left p-3">Estado</th>
              <th className="text-right p-3">Acciones</th>
            </tr>
          </thead>
          <tbody>
            {(data ?? []).map((c) => (
              <tr key={c.id} className="border-t border-border">
                <td className="p-3 font-mono">{c.numero}</td>
                <td className="p-3">{fmtDate(c.fecha)}</td>
                <td className="p-3">{c.clientes?.razon_social}</td>
                <td className="p-3 text-right font-semibold">{fmtMoney(c.total)}</td>
                <td className="p-3">
                  <span className={colorEstado(c.estado)}>{c.estado}</span>
                </td>
                <td className="p-3 text-right space-x-1">
                  <Button size="sm" variant="ghost" onClick={() => descargarPdf(c.id)}>
                    <FileDown className="h-3 w-3 mr-1" />
                    PDF
                  </Button>
                  {c.estado === "borrador" && (
                    <Link to="/cotizaciones/nueva" search={{ id: c.id }}>
                      <Button size="sm" variant="ghost">
                        <Pencil className="h-3 w-3 mr-1" />
                        Editar
                      </Button>
                    </Link>
                  )}
                  {c.estado === "borrador" && (
                    <Button
                      size="sm"
                      variant="outline"
                      onClick={() => cambiarEstado.mutate({ id: c.id, estado: "enviada" })}
                    >
                      Enviar
                    </Button>
                  )}
                  {c.estado === "enviada" && (
                    <Button
                      size="sm"
                      variant="outline"
                      onClick={() => cambiarEstado.mutate({ id: c.id, estado: "aprobada" })}
                    >
                      Aprobar
                    </Button>
                  )}
                  {(c.estado === "aprobada" || c.estado === "enviada") && (
                    <Button
                      size="sm"
                      variant="outline"
                      onClick={() => cambiarEstado.mutate({ id: c.id, estado: "rechazada" })}
                    >
                      Rechazar
                    </Button>
                  )}
                  {(c.estado === "aprobada" || c.estado === "enviada") && (
                    <Button
                      size="sm"
                      variant="outline"
                      onClick={() => cambiarEstado.mutate({ id: c.id, estado: "vencida" })}
                    >
                      Vencida
                    </Button>
                  )}
                  {(c.estado === "rechazada" || c.estado === "vencida") && (
                    <Button
                      size="sm"
                      variant="outline"
                      onClick={() => cambiarEstado.mutate({ id: c.id, estado: "enviada" })}
                    >
                      Reabrir
                    </Button>
                  )}
                  {(c.estado === "aprobada" || c.estado === "enviada") && (
                    <Button size="sm" onClick={() => abrirConvertir(c)}>
                      <FileCheck className="h-3 w-3 mr-1" />
                      Facturar
                    </Button>
                  )}
                </td>
              </tr>
            ))}
            {errLista && (
              <tr>
                <td colSpan={6} className="p-6 text-center text-destructive">
                  No se pudieron cargar las cotizaciones: {errLista.message}
                </td>
              </tr>
            )}
            {!errLista && (!data || data.length === 0) && (
              <tr>
                <td colSpan={6} className="p-6 text-center text-muted-foreground">
                  Sin cotizaciones
                </td>
              </tr>
            )}
          </tbody>
        </table>
      </Card>

      <Dialog
        open={!!convirtiendo}
        onOpenChange={(o) => {
          if (!o && !enviando) setConvirtiendo(null);
        }}
      >
        <DialogContent>
          <DialogHeader>
            <DialogTitle>Facturar {convirtiendo?.numero}</DialogTitle>
          </DialogHeader>
          <div className="space-y-4">
            <div>
              <Label htmlFor="conv-tipo-ncf">Tipo NCF</Label>
              <Select value={tipoNcf} onValueChange={(v) => setTipoNcf(v as typeof tipoNcf)}>
                <SelectTrigger id="conv-tipo-ncf">
                  <SelectValue />
                </SelectTrigger>
                <SelectContent>
                  <SelectItem value="B01">B01 - Crédito Fiscal</SelectItem>
                  <SelectItem value="B02">B02 - Consumo</SelectItem>
                  <SelectItem value="B15">B15 - Gubernamental</SelectItem>
                </SelectContent>
              </Select>
              <div className="mt-2">
                <AvisoNcf tipo={tipoNcf} />
              </div>
            </div>
            <div>
              <Label htmlFor="conv-condicion">Condición</Label>
              <Select value={condicion} onValueChange={(v) => setCondicion(v as typeof condicion)}>
                <SelectTrigger id="conv-condicion">
                  <SelectValue />
                </SelectTrigger>
                <SelectContent>
                  <SelectItem value="contado">Contado</SelectItem>
                  <SelectItem value="credito">Crédito (vence a 30 días)</SelectItem>
                </SelectContent>
              </Select>
            </div>
            <p className="text-xs text-muted-foreground">
              La factura se emite con fecha de hoy y descuenta el stock de los productos.
            </p>
            <div className="flex justify-end gap-2">
              <Button variant="outline" onClick={() => setConvirtiendo(null)} disabled={enviando}>
                Cancelar
              </Button>
              <Button onClick={convertir} disabled={enviando}>
                {enviando ? "Facturando…" : "Emitir factura"}
              </Button>
            </div>
          </div>
        </DialogContent>
      </Dialog>
    </div>
  );
}
