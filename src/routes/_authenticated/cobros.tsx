import { createFileRoute, Link } from "@tanstack/react-router";
import { useQuery, useQueryClient } from "@tanstack/react-query";
import { supabase } from "@/integrations/supabase/client";
import { useState, useMemo } from "react";
import { PageHeader } from "@/components/PageHeader";
import { Card } from "@/components/ui/card";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Textarea } from "@/components/ui/textarea";
import { Dialog, DialogContent, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from "@/components/ui/select";
import {
  Accordion,
  AccordionContent,
  AccordionItem,
  AccordionTrigger,
} from "@/components/ui/accordion";
import { toast } from "sonner";
import { fmtMoney, fmtDate, today } from "@/lib/format";
import { useAuth } from "@/hooks/use-auth";
import { generateReciboPdf } from "@/lib/recibo-pdf";
import { sendTransactionalEmail } from "@/lib/email/send";
import { Download, Mail, Pencil, Ban, Eye, Search, FileDown } from "lucide-react";
import { mensajeError } from "@/lib/errores";
import { NULO } from "@/lib/rpc";

export const Route = createFileRoute("/_authenticated/cobros")({ component: Cobros });

function Cobros() {
  const qc = useQueryClient();
  const auth = useAuth();
  type FacturaPendiente = NonNullable<typeof pendientes>[number];
  type CobroReg = NonNullable<typeof cobrosReg>[number];
  type Recibo = {
    id: string;
    factura: FacturaPendiente;
    monto: number;
    pendiente: number;
    totalFact: number;
    fecha: string;
    metodo: string;
    bancoNombre: string | null;
    nota: string;
  };
  const [sel, setSel] = useState<FacturaPendiente | null>(null);
  const [monto, setMonto] = useState(0);
  const [metodo, setMetodo] = useState<string>("efectivo");
  const [fecha, setFecha] = useState<string>(today());
  const [bancoId, setBancoId] = useState<string>("");
  const [nota, setNota] = useState<string>("");
  const [recibo, setRecibo] = useState<Recibo | null>(null);
  const [emailTo, setEmailTo] = useState<string>("");
  const [sending, setSending] = useState(false);

  // --- Edición / anulación de cobros registrados ---
  const [editCobro, setEditCobro] = useState<CobroReg | null>(null);
  const [eMonto, setEMonto] = useState(0);
  const [eFecha, setEFecha] = useState(today());
  const [eMetodo, setEMetodo] = useState("efectivo");
  const [eBancoId, setEBancoId] = useState<string>("");
  const [eNota, setENota] = useState("");
  const [anulCobro, setAnulCobro] = useState<CobroReg | null>(null);
  const [anulMotivo, setAnulMotivo] = useState("");

  // Filtros para cobros registrados
  const [search, setSearch] = useState("");
  const [fDesde, setFDesde] = useState("");
  const [fHasta, setFHasta] = useState("");
  const [fMetodo, setFMetodo] = useState<string>("todos");
  const [fEstado, setFEstado] = useState<string>("todos");

  const { data: pendientes } = useQuery({
    queryKey: ["facturas-pendientes"],
    queryFn: async () =>
      (
        await supabase
          .from("facturas")
          .select("*, clientes(razon_social, email)")
          .eq("estado", "pendiente")
          .order("fecha")
      ).data ?? [],
  });

  const { data: cobrosReg } = useQuery({
    queryKey: ["cobros-registrados"],
    queryFn: async () =>
      (
        await supabase
          .from("cobros")
          .select(
            "*, facturas(ncf, total, estado, monto_pagado, clientes(razon_social, email)), bancos(nombre)",
          )
          .order("fecha", { ascending: false })
          .order("created_at", { ascending: false })
          .limit(1000)
      ).data ?? [],
  });

  const { data: bancos } = useQuery({
    queryKey: ["bancos-activos"],
    queryFn: async () =>
      (await supabase.from("bancos").select("id, nombre").eq("activo", true).order("nombre"))
        .data ?? [],
  });

  const { data: tenant } = useQuery({
    queryKey: ["tenant-info", auth.tenantId],
    enabled: !!auth.tenantId,
    queryFn: async () =>
      (await supabase.from("tenants").select("*").eq("id", auth.tenantId!).maybeSingle()).data,
  });

  const requiereBanco = metodo !== "efectivo";

  const registrar = async () => {
    if (!sel || monto <= 0) return toast.error("Monto inválido");
    if (!fecha) return toast.error("Selecciona la fecha del cobro");
    if (requiereBanco && !bancoId) return toast.error("Selecciona el banco");
    const { data: cobroId, error } = await supabase.rpc("registrar_cobro", {
      _factura_id: sel.id,
      _monto: monto,
      _metodo: metodo,
      _fecha: fecha,
      _banco_id: requiereBanco ? bancoId : NULO,
      _nota: nota || NULO,
    });
    if (error) return toast.error(error.message);
    toast.success("Cobro registrado");
    const totalFact = Number(sel.total);
    const pagadoPrev = Number(sel.monto_pagado);
    const nuevoPagado = pagadoPrev + Number(monto);
    const bancoNombre = (bancos ?? []).find((b) => b.id === bancoId)?.nombre ?? null;
    setRecibo({
      id: cobroId,
      factura: sel,
      monto: Number(monto),
      pendiente: Math.max(totalFact - nuevoPagado, 0),
      totalFact,
      fecha,
      metodo,
      bancoNombre,
      nota,
    });
    let correo: string = sel.clientes?.email ?? "";
    if (!correo && sel.cliente_id) {
      const { data: cli } = await supabase
        .from("clientes")
        .select("email")
        .eq("id", sel.cliente_id)
        .maybeSingle();
      correo = cli?.email ?? "";
    }
    setEmailTo(correo);
    setSel(null);
    qc.invalidateQueries({ queryKey: ["facturas-pendientes"] });
    qc.invalidateQueries({ queryKey: ["cobros-registrados"] });
  };

  const openCobro = (f: FacturaPendiente) => {
    setSel(f);
    setMonto(Number(f.total) - Number(f.monto_pagado));
    setFecha(today());
    setMetodo("efectivo");
    setBancoId("");
    setNota("");
  };

  const METODOS: Record<string, string> = {
    efectivo: "Efectivo",
    transferencia: "Transferencia",
    deposito: "Depósito",
    cheque: "Cheque",
  };
  const metodoLabel = (m: string | null) => (m ? (METODOS[m] ?? m) : "");

  const openEdit = (c: CobroReg) => {
    setEditCobro(c);
    setEMonto(Number(c.monto));
    setEFecha(c.fecha);
    setEMetodo(c.metodo ?? "efectivo");
    setEBancoId(c.banco_id ?? "");
    setENota(c.nota ?? "");
  };

  const guardarEdicion = async () => {
    if (!editCobro) return;
    if (eMonto <= 0) return toast.error("Monto inválido");
    if (eMetodo !== "efectivo" && !eBancoId) return toast.error("Selecciona el banco");
    const { error } = await supabase.rpc("editar_cobro", {
      _cobro_id: editCobro.id,
      _monto: eMonto,
      _fecha: eFecha,
      _metodo: eMetodo,
      _banco_id: eMetodo === "efectivo" ? NULO : eBancoId,
      _nota: eNota || NULO,
    });
    if (error) return toast.error(error.message);
    toast.success("Cobro actualizado");
    setEditCobro(null);
    qc.invalidateQueries({ queryKey: ["cobros-registrados"] });
    qc.invalidateQueries({ queryKey: ["facturas-pendientes"] });
  };

  const confirmarAnulacion = async () => {
    if (!anulCobro) return;
    if (!anulMotivo || anulMotivo.trim().length < 3) return toast.error("Indica el motivo");
    const { error } = await supabase.rpc("anular_cobro", {
      _cobro_id: anulCobro.id,
      _motivo: anulMotivo,
    });
    if (error) return toast.error(error.message);
    toast.success("Cobro anulado");
    setAnulCobro(null);
    setAnulMotivo("");
    qc.invalidateQueries({ queryKey: ["cobros-registrados"] });
    qc.invalidateQueries({ queryKey: ["facturas-pendientes"] });
  };

  const buildPdfData = () => {
    if (!recibo) return null;
    const recNum = `REC-${String(recibo.id ?? "")
      .slice(0, 8)
      .toUpperCase()}`;
    return {
      companyName: tenant?.razon_social ?? "Empresa",
      companyRnc: tenant?.rnc ?? null,
      companyAddress: tenant?.direccion ?? null,
      companyPhone: tenant?.telefono ?? null,
      clientName: recibo.factura.clientes?.razon_social ?? "Cliente",
      invoiceNcf: recibo.factura.ncf,
      invoiceTotal: fmtMoney(recibo.totalFact),
      amountPaid: fmtMoney(recibo.monto),
      amountPending: fmtMoney(recibo.pendiente),
      paymentDate: fmtDate(recibo.fecha),
      paymentMethod: metodoLabel(recibo.metodo),
      bankName: recibo.bancoNombre,
      note: recibo.nota || null,
      receiptNumber: recNum,
    };
  };

  const descargarPdf = async () => {
    const d = buildPdfData();
    if (!d) return;
    let logoUrl: string | null = null;
    if (tenant?.logo_url) {
      const { data: sig } = await supabase.storage
        .from("tenant-assets")
        .createSignedUrl(tenant.logo_url, 3600);
      logoUrl = sig?.signedUrl ?? null;
    }
    const doc = await generateReciboPdf({ ...d, companyLogoUrl: logoUrl, estado: "PAGADO" });
    doc.save(`${d.receiptNumber}-${d.invoiceNcf}.pdf`);
  };

  const descargarPdfCobro = async (c: CobroReg) => {
    const recNum = `REC-${String(c.id ?? "")
      .slice(0, 8)
      .toUpperCase()}`;
    const totalFact = Number(c.facturas?.total ?? 0);
    const pagadoFact = Number(c.facturas?.monto_pagado ?? 0);
    const pendiente = Math.max(totalFact - pagadoFact, 0);
    let logoUrl: string | null = null;
    if (tenant?.logo_url) {
      const { data: sig } = await supabase.storage
        .from("tenant-assets")
        .createSignedUrl(tenant.logo_url, 3600);
      logoUrl = sig?.signedUrl ?? null;
    }
    const doc = await generateReciboPdf({
      companyName: tenant?.razon_social ?? "Empresa",
      companyRnc: tenant?.rnc ?? null,
      companyAddress: tenant?.direccion ?? null,
      companyPhone: tenant?.telefono ?? null,
      companyLogoUrl: logoUrl,
      clientName: c.facturas?.clientes?.razon_social ?? "Cliente",
      invoiceNcf: c.facturas?.ncf ?? "",
      invoiceTotal: fmtMoney(totalFact),
      amountPaid: fmtMoney(c.monto),
      amountPending: fmtMoney(pendiente),
      paymentDate: fmtDate(c.fecha),
      paymentMethod: metodoLabel(c.metodo),
      bankName: c.bancos?.nombre ?? null,
      note: c.nota ?? null,
      receiptNumber: recNum,
      estado: c.estado === "anulado" ? "ANULADO" : "PAGADO",
    });
    doc.save(`${recNum}-${c.facturas?.ncf ?? ""}.pdf`);
  };

  // Filtrado + agrupación
  const grupos = useMemo(() => {
    const q = search.trim().toLowerCase();
    const desde = fDesde ? new Date(fDesde) : null;
    const hasta = fHasta ? new Date(fHasta) : null;
    const filtrados = (cobrosReg ?? []).filter((c) => {
      if (fMetodo !== "todos" && c.metodo !== fMetodo) return false;
      if (fEstado !== "todos" && (c.estado ?? "activo") !== fEstado) return false;
      if (desde && new Date(c.fecha) < desde) return false;
      if (hasta && new Date(c.fecha) > hasta) return false;
      if (q) {
        const recNum = `REC-${String(c.id ?? "")
          .slice(0, 8)
          .toUpperCase()}`.toLowerCase();
        const cliente = (c.facturas?.clientes?.razon_social ?? "").toLowerCase();
        const ncf = (c.facturas?.ncf ?? "").toLowerCase();
        if (!cliente.includes(q) && !ncf.includes(q) && !recNum.includes(q)) return false;
      }
      return true;
    });
    type Cobro = NonNullable<typeof cobrosReg>[number];
    type Grupo = {
      facturaId: string;
      ncf: string;
      cliente: string;
      total: number;
      estado: string | undefined;
      cobros: Cobro[];
      totalAbonos: number;
    };
    const map = new Map<string, Grupo>();
    for (const c of filtrados) {
      const key = c.factura_id ?? "sin-factura";
      if (!map.has(key)) {
        map.set(key, {
          facturaId: key,
          ncf: c.facturas?.ncf ?? "—",
          cliente: c.facturas?.clientes?.razon_social ?? "—",
          total: Number(c.facturas?.total ?? 0),
          estado: c.facturas?.estado,
          cobros: [],
          totalAbonos: 0,
        });
      }
      const g = map.get(key)!;
      g.cobros.push(c);
      if ((c.estado ?? "activo") !== "anulado") g.totalAbonos += Number(c.monto);
    }
    return Array.from(map.values());
  }, [cobrosReg, search, fDesde, fHasta, fMetodo, fEstado]);

  const enviarEmail = async () => {
    const d = buildPdfData();
    if (!d || !recibo) return;
    if (!emailTo) return toast.error("Indica el correo del cliente");
    setSending(true);
    try {
      await sendTransactionalEmail({
        templateName: "recibo-cobro",
        recipientEmail: emailTo.trim(),
        documentoId: recibo.id,
      });
      toast.success("Recibo enviado por correo");
    } catch (e) {
      toast.error(mensajeError(e) ?? "No se pudo enviar el correo");
    } finally {
      setSending(false);
    }
  };

  const q = search.trim().toLowerCase();
  const pendientesFiltradas = useMemo(() => {
    return (pendientes ?? []).filter((f) => {
      if (!q) return true;
      const cliente = (f.clientes?.razon_social ?? "").toLowerCase();
      const ncf = (f.ncf ?? "").toLowerCase();
      return cliente.includes(q) || ncf.includes(q);
    });
  }, [pendientes, q]);

  return (
    <div>
      <PageHeader title="Cobros" description="Registra pagos de facturas pendientes" />

      <Card className="p-4 mb-4">
        <div className="grid grid-cols-1 md:grid-cols-12 gap-3">
          <div className="md:col-span-4 relative">
            <Label className="text-xs">Buscar</Label>
            <div className="relative">
              <Search className="h-4 w-4 absolute left-3 top-1/2 -translate-y-1/2 text-muted-foreground" />
              <Input
                className="pl-9"
                placeholder="Cliente, NCF o N° de recibo…"
                value={search}
                onChange={(e) => setSearch(e.target.value)}
              />
            </div>
          </div>
          <div className="md:col-span-2">
            <Label className="text-xs">Desde</Label>
            <Input type="date" value={fDesde} onChange={(e) => setFDesde(e.target.value)} />
          </div>
          <div className="md:col-span-2">
            <Label className="text-xs">Hasta</Label>
            <Input type="date" value={fHasta} onChange={(e) => setFHasta(e.target.value)} />
          </div>
          <div className="md:col-span-2">
            <Label className="text-xs">Vía</Label>
            <Select value={fMetodo} onValueChange={setFMetodo}>
              <SelectTrigger>
                <SelectValue />
              </SelectTrigger>
              <SelectContent>
                <SelectItem value="todos">Todas</SelectItem>
                <SelectItem value="efectivo">Efectivo</SelectItem>
                <SelectItem value="transferencia">Transferencia</SelectItem>
                <SelectItem value="deposito">Depósito</SelectItem>
                <SelectItem value="cheque">Cheque</SelectItem>
              </SelectContent>
            </Select>
          </div>
          <div className="md:col-span-2">
            <Label className="text-xs">Estado</Label>
            <Select value={fEstado} onValueChange={setFEstado}>
              <SelectTrigger>
                <SelectValue />
              </SelectTrigger>
              <SelectContent>
                <SelectItem value="todos">Todos</SelectItem>
                <SelectItem value="activo">Activos</SelectItem>
                <SelectItem value="anulado">Anulados</SelectItem>
              </SelectContent>
            </Select>
          </div>
        </div>
        <p className="text-xs text-muted-foreground mt-2">
          La búsqueda aplica a facturas pendientes y cobros registrados. Los filtros de fecha, vía y
          estado aplican solo a los cobros registrados.
        </p>
      </Card>

      <h2 className="text-lg font-semibold mb-3">Facturas pendientes</h2>
      <Card className="p-0 overflow-x-auto">
        <table className="w-full text-sm">
          <thead className="bg-secondary">
            <tr>
              <th className="text-left p-3">NCF</th>
              <th className="text-left p-3">Cliente</th>
              <th className="text-left p-3">Fecha</th>
              <th className="text-right p-3">Total</th>
              <th className="text-right p-3">Pagado</th>
              <th className="text-right p-3">Pendiente</th>
              <th></th>
            </tr>
          </thead>
          <tbody>
            {pendientesFiltradas.map((f) => (
              <tr key={f.id} className="border-t border-border">
                <td className="p-3 font-mono">{f.ncf}</td>
                <td className="p-3">{f.clientes?.razon_social}</td>
                <td className="p-3">{fmtDate(f.fecha)}</td>
                <td className="p-3 text-right">{fmtMoney(f.total)}</td>
                <td className="p-3 text-right">{fmtMoney(f.monto_pagado)}</td>
                <td className="p-3 text-right font-semibold">
                  {fmtMoney(Number(f.total) - Number(f.monto_pagado))}
                </td>
                <td className="p-3">
                  <Button size="sm" onClick={() => openCobro(f)}>
                    Cobrar
                  </Button>
                </td>
              </tr>
            ))}
            {pendientesFiltradas.length === 0 && (
              <tr>
                <td colSpan={7} className="p-6 text-center text-muted-foreground">
                  {!pendientes || pendientes.length === 0
                    ? "Sin facturas pendientes"
                    : "No hay pendientes que coincidan con la búsqueda"}
                </td>
              </tr>
            )}
          </tbody>
        </table>
      </Card>

      <h2 className="text-lg font-semibold mt-8 mb-3">Cobros registrados</h2>

      <Card className="p-2">
        {grupos.length === 0 ? (
          <div className="p-6 text-center text-muted-foreground text-sm">
            {!cobrosReg || cobrosReg.length === 0
              ? "Aún no hay cobros registrados"
              : "No hay cobros que coincidan con los filtros"}
          </div>
        ) : (
          <Accordion type="multiple" className="w-full">
            {grupos.map((g) => (
              <AccordionItem key={g.facturaId} value={g.facturaId}>
                <AccordionTrigger className="px-3 hover:no-underline">
                  <div className="flex flex-1 items-center justify-between gap-3 pr-3 text-sm">
                    <div className="text-left">
                      <div className="font-mono font-semibold">{g.ncf}</div>
                      <div className="text-muted-foreground text-xs">{g.cliente}</div>
                    </div>
                    <div className="flex items-center gap-4 text-xs">
                      <div className="hidden sm:block text-muted-foreground">
                        {g.cobros.length} {g.cobros.length === 1 ? "abono" : "abonos"}
                      </div>
                      <div className="text-right">
                        <div className="text-muted-foreground">Total factura</div>
                        <div className="font-medium text-foreground">{fmtMoney(g.total)}</div>
                      </div>
                      <div className="text-right">
                        <div className="text-muted-foreground">Abonado</div>
                        <div className="font-semibold text-emerald-600">
                          {fmtMoney(g.totalAbonos)}
                        </div>
                      </div>
                    </div>
                  </div>
                </AccordionTrigger>
                <AccordionContent>
                  <div className="overflow-x-auto">
                    <table className="w-full text-sm">
                      <thead className="bg-secondary/50">
                        <tr>
                          <th className="text-left p-2">Fecha</th>
                          <th className="text-left p-2">N° Recibo</th>
                          <th className="text-right p-2">Monto</th>
                          <th className="text-left p-2">Vía</th>
                          <th className="text-left p-2">Estado</th>
                          <th></th>
                        </tr>
                      </thead>
                      <tbody>
                        {g.cobros.map((c) => {
                          const anulado = c.estado === "anulado";
                          const factAnul = c.facturas?.estado === "anulada";
                          const recNum = `REC-${String(c.id ?? "")
                            .slice(0, 8)
                            .toUpperCase()}`;
                          return (
                            <tr key={c.id} className="border-t border-border">
                              <td className="p-2">{fmtDate(c.fecha)}</td>
                              <td className="p-2 font-mono text-xs">{recNum}</td>
                              <td className="p-2 text-right">{fmtMoney(c.monto)}</td>
                              <td className="p-2">
                                {metodoLabel(c.metodo)}
                                {c.bancos?.nombre ? ` — ${c.bancos.nombre}` : ""}
                              </td>
                              <td className="p-2">
                                <span
                                  className={
                                    anulado ? "text-destructive font-medium" : "text-foreground"
                                  }
                                >
                                  {anulado ? "Anulado" : "Activo"}
                                </span>
                                {anulado && c.motivo_estado && (
                                  <div
                                    className="text-xs text-muted-foreground"
                                    title={c.motivo_estado}
                                  >
                                    {c.motivo_estado}
                                  </div>
                                )}
                              </td>
                              <td className="p-2 text-right whitespace-nowrap">
                                <Link to="/cobros/$id" params={{ id: c.id }}>
                                  <Button size="sm" variant="ghost">
                                    <Eye className="h-3.5 w-3.5 mr-1" />
                                    Ver
                                  </Button>
                                </Link>
                                <Button
                                  size="sm"
                                  variant="ghost"
                                  onClick={() => descargarPdfCobro(c)}
                                >
                                  <FileDown className="h-3.5 w-3.5 mr-1" />
                                  PDF
                                </Button>
                                <Button
                                  size="sm"
                                  variant="outline"
                                  disabled={anulado || factAnul}
                                  onClick={() => openEdit(c)}
                                >
                                  <Pencil className="h-3.5 w-3.5 mr-1" />
                                  Editar
                                </Button>
                                <Button
                                  size="sm"
                                  variant="ghost"
                                  className="ml-1 text-destructive"
                                  disabled={anulado}
                                  onClick={() => setAnulCobro(c)}
                                >
                                  <Ban className="h-3.5 w-3.5 mr-1" />
                                  Anular
                                </Button>
                              </td>
                            </tr>
                          );
                        })}
                      </tbody>
                    </table>
                  </div>
                </AccordionContent>
              </AccordionItem>
            ))}
          </Accordion>
        )}
      </Card>

      <Dialog open={!!sel} onOpenChange={(o) => !o && setSel(null)}>
        <DialogContent>
          <DialogHeader>
            <DialogTitle>Registrar cobro — {sel?.ncf}</DialogTitle>
          </DialogHeader>
          <div className="space-y-3">
            <div>
              <Label>Monto</Label>
              <Input
                type="number"
                step="0.01"
                value={monto}
                onChange={(e) => setMonto(Number(e.target.value))}
              />
            </div>
            <div>
              <Label>Fecha del cobro</Label>
              <Input type="date" value={fecha} onChange={(e) => setFecha(e.target.value)} />
            </div>
            <div>
              <Label>Vía de recepción</Label>
              <Select
                value={metodo}
                onValueChange={(v) => {
                  setMetodo(v);
                  if (v === "efectivo") setBancoId("");
                }}
              >
                <SelectTrigger>
                  <SelectValue />
                </SelectTrigger>
                <SelectContent>
                  <SelectItem value="efectivo">Efectivo</SelectItem>
                  <SelectItem value="transferencia">Transferencia</SelectItem>
                  <SelectItem value="deposito">Depósito</SelectItem>
                  <SelectItem value="cheque">Cheque</SelectItem>
                </SelectContent>
              </Select>
            </div>
            {requiereBanco && (
              <div>
                <Label>Banco</Label>
                <Select value={bancoId} onValueChange={setBancoId}>
                  <SelectTrigger>
                    <SelectValue
                      placeholder={
                        (bancos ?? []).length === 0
                          ? "Registra bancos en Configuración"
                          : "Selecciona un banco"
                      }
                    />
                  </SelectTrigger>
                  <SelectContent>
                    {(bancos ?? []).map((b) => (
                      <SelectItem key={b.id} value={b.id}>
                        {b.nombre}
                      </SelectItem>
                    ))}
                  </SelectContent>
                </Select>
              </div>
            )}
            <div>
              <Label>Nota (opcional)</Label>
              <Textarea
                value={nota}
                onChange={(e) => setNota(e.target.value)}
                placeholder="Observaciones sobre este cobro"
                rows={3}
              />
            </div>
            <Button onClick={registrar} className="w-full">
              Registrar cobro
            </Button>
          </div>
        </DialogContent>
      </Dialog>

      <Dialog open={!!recibo} onOpenChange={(o) => !o && setRecibo(null)}>
        <DialogContent className="max-w-md">
          <DialogHeader>
            <DialogTitle>Recibo de pago</DialogTitle>
          </DialogHeader>
          {recibo && (
            <div className="space-y-3 text-sm">
              <div className="rounded-md border p-4 space-y-2 bg-secondary/30">
                <div className="flex justify-between">
                  <span className="text-muted-foreground">Factura</span>
                  <span className="font-mono">{recibo.factura.ncf}</span>
                </div>
                <div className="flex justify-between">
                  <span className="text-muted-foreground">Cliente</span>
                  <span>{recibo.factura.clientes?.razon_social}</span>
                </div>
                <div className="flex justify-between">
                  <span className="text-muted-foreground">Fecha</span>
                  <span>{fmtDate(recibo.fecha)}</span>
                </div>
                <div className="flex justify-between">
                  <span className="text-muted-foreground">Vía</span>
                  <span>
                    {metodoLabel(recibo.metodo)}
                    {recibo.bancoNombre ? ` — ${recibo.bancoNombre}` : ""}
                  </span>
                </div>
                <div className="flex justify-between border-t pt-2">
                  <span className="text-muted-foreground">Total factura</span>
                  <span>{fmtMoney(recibo.totalFact)}</span>
                </div>
                <div className="flex justify-between">
                  <span className="text-muted-foreground">Monto abonado</span>
                  <span className="font-semibold">{fmtMoney(recibo.monto)}</span>
                </div>
                <div className="flex justify-between">
                  <span className="text-muted-foreground">Pendiente</span>
                  <span>{fmtMoney(recibo.pendiente)}</span>
                </div>
                {recibo.nota && (
                  <div className="border-t pt-2">
                    <div className="text-muted-foreground text-xs">Nota</div>
                    <div>{recibo.nota}</div>
                  </div>
                )}
              </div>
              <div>
                <Label>Correo del cliente</Label>
                <Input
                  type="email"
                  value={emailTo}
                  onChange={(e) => setEmailTo(e.target.value)}
                  placeholder="cliente@correo.com"
                />
              </div>
              <div className="flex gap-2">
                <Button variant="outline" className="flex-1" onClick={descargarPdf}>
                  <Download className="h-4 w-4 mr-2" />
                  Descargar PDF
                </Button>
                <Button className="flex-1" onClick={enviarEmail} disabled={sending}>
                  <Mail className="h-4 w-4 mr-2" />
                  {sending ? "Enviando…" : "Enviar por correo"}
                </Button>
              </div>
            </div>
          )}
        </DialogContent>
      </Dialog>

      <Dialog open={!!editCobro} onOpenChange={(o) => !o && setEditCobro(null)}>
        <DialogContent>
          <DialogHeader>
            <DialogTitle>Editar cobro — {editCobro?.facturas?.ncf}</DialogTitle>
          </DialogHeader>
          <div className="space-y-3">
            <div>
              <Label>Monto</Label>
              <Input
                type="number"
                step="0.01"
                value={eMonto}
                onChange={(e) => setEMonto(Number(e.target.value))}
              />
            </div>
            <div>
              <Label>Fecha del cobro</Label>
              <Input type="date" value={eFecha} onChange={(e) => setEFecha(e.target.value)} />
            </div>
            <div>
              <Label>Vía de recepción</Label>
              <Select
                value={eMetodo}
                onValueChange={(v) => {
                  setEMetodo(v);
                  if (v === "efectivo") setEBancoId("");
                }}
              >
                <SelectTrigger>
                  <SelectValue />
                </SelectTrigger>
                <SelectContent>
                  <SelectItem value="efectivo">Efectivo</SelectItem>
                  <SelectItem value="transferencia">Transferencia</SelectItem>
                  <SelectItem value="deposito">Depósito</SelectItem>
                  <SelectItem value="cheque">Cheque</SelectItem>
                </SelectContent>
              </Select>
            </div>
            {eMetodo !== "efectivo" && (
              <div>
                <Label>Banco</Label>
                <Select value={eBancoId} onValueChange={setEBancoId}>
                  <SelectTrigger>
                    <SelectValue placeholder="Selecciona un banco" />
                  </SelectTrigger>
                  <SelectContent>
                    {(bancos ?? []).map((b) => (
                      <SelectItem key={b.id} value={b.id}>
                        {b.nombre}
                      </SelectItem>
                    ))}
                  </SelectContent>
                </Select>
              </div>
            )}
            <div>
              <Label>Nota</Label>
              <Textarea value={eNota} onChange={(e) => setENota(e.target.value)} rows={3} />
            </div>
            <p className="text-xs text-muted-foreground">
              Al guardar se reversará el asiento contable anterior y se generará uno nuevo. Quedará
              registro en auditoría.
            </p>
            <Button onClick={guardarEdicion} className="w-full">
              Guardar cambios
            </Button>
          </div>
        </DialogContent>
      </Dialog>

      <Dialog
        open={!!anulCobro}
        onOpenChange={(o) => {
          if (!o) {
            setAnulCobro(null);
            setAnulMotivo("");
          }
        }}
      >
        <DialogContent>
          <DialogHeader>
            <DialogTitle>Anular cobro — {anulCobro?.facturas?.ncf}</DialogTitle>
          </DialogHeader>
          <div className="space-y-3">
            <p className="text-sm text-muted-foreground">
              Esta acción revertirá el asiento contable y restará {fmtMoney(anulCobro?.monto ?? 0)}{" "}
              del monto pagado de la factura.
            </p>
            <div>
              <Label>Motivo de anulación</Label>
              <Textarea
                value={anulMotivo}
                onChange={(e) => setAnulMotivo(e.target.value)}
                rows={3}
                placeholder="Explica por qué se anula este cobro"
              />
            </div>
            <Button variant="destructive" onClick={confirmarAnulacion} className="w-full">
              Confirmar anulación
            </Button>
          </div>
        </DialogContent>
      </Dialog>
    </div>
  );
}
