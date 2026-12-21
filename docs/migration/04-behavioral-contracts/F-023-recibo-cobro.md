# Contrato F-023 — Recibo de cobro (detalle y PDF)

Módulo M04 Cobros · Prioridad P1 · Ruta `/cobros/$id` (y el diálogo de recibo tras F-021) · Fuente: `cobros.$id.tsx`, `src/lib/recibo-pdf`.
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Actor y permisos
- Cualquier usuario de la empresa con acceso por RLS a `cobros` (`cobros_select` = su empresa) [C]; super_admin, todas las empresas (`super_admin_select_all_cobros`, U-021) [C]. Otra empresa → cobro no encontrado [C].

## Entradas
- `id` del cobro en la URL [V].

## Comportamiento esperado
1. Carga el cobro con su factura y cliente, y los datos de la empresa (`tenants … limit(1)`) con el logo firmado (1 h) [C].
2. Muestra el recibo: número y fecha del cobro, factura (NCF, total, pagado, pendiente), cliente, método, banco y nota [V] (captura `admin.alfa/cobros__ID-cobro.png`).
3. "Volver" y "Descargar PDF" (jsPDF, en el navegador) [V][C].

## Efectos secundarios
- Ninguno en la base [C].

## Errores
- "Error al generar PDF" o el mensaje de la excepción [C].

## Casos límite
- Super admin: el encabezado de la empresa puede ser de **otra** empresa (`limit(1)` sin filtro), igual que F-015 [C].
- Cobro anulado: se muestra igualmente; confirmar que el recibo lo indica [U].

## Hallazgos (al backlog)
- Incluido en B-026 (encabezado de empresa para el super admin).

## Verificación
- Comparar el recibo y el PDF con la captura de referencia, para un cobro activo y uno anulado.
