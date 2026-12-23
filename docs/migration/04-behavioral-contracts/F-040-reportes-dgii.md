# Contrato F-040 — Reportes DGII (606, 607, 608, IT-1, IR-17)

Módulo M07 Reportes · Prioridad P1 · Ruta `/reportes` · Fuente: `reportes.tsx`, `src/lib/dgii.ts` (formato TXT, nombres de archivo, `categoriaA606`; con pruebas en `src/lib/__tests__`).
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

> No se afirma aquí que los formatos cumplan la especificación vigente de la DGII: el contrato describe lo que la app genera. La conformidad es U-027.

## Actor y permisos
- Todos los roles de empresa (sin `roles` en el menú) [V]. Cada reporte lee con la RLS del usuario, así que el **agente** obtiene un 606 y un IT-1 de compras **vacíos** (no ve `gastos`) y un IR-17 vacío (no ve nómina), sin aviso de por qué [C].

## Entradas
- Período mes y año (por defecto, el mes actual) → `rango del mes` (inicio, fin) y `periodoDgii` (AAAAMM) [C].
- RNC de la empresa (`tenants.rnc` de su empresa) para la cabecera y el nombre de archivo [C].

## Comportamiento esperado (por pestaña; por defecto, 607)
| Reporte | Origen | Filtro | Exporta |
|---|---|---|---|
| **606 Compras** | `gastos` + proveedor | `fecha` en el mes, `estado ≠ anulado` | TXT (cabecera `606|RNC|PERIODO|N|TOTAL`, líneas con categoría 606, NCF, fecha, fecha de pago **solo si está pagado**, montos y retenciones) y Excel [C] |
| **607 Ventas** | `facturas` + cliente | `fecha` en el mes, `estado ≠ anulada` (las **cerradas sí entran**) | TXT (cabecera con el total = **Σ subtotal**) y Excel; resumen "N comprobantes · Subtotal · ITBIS · Total" [C] |
| **608 Anulados** | `facturas` | **`fecha` de la factura** en el mes, `estado = anulada` | TXT y Excel con NCF, fecha y motivo [C] |
| **IT-1 ITBIS** | facturas y gastos | no anulados del mes | ITBIS débito (ventas) − crédito (compras) − retenido a terceros = saldo [C] |
| **IR-17 Retenciones** | `nominas` cerradas o pagadas con `fecha_pago` en el mes + `nomina_detalle` + empleados | — | por empleado: ingresos, AFP, SFS, ISR retenido; Excel [C] |
- TXT con fin de línea `\r\n`; archivos nombrados con `nombreArchivo(tipo, rnc, periodo)` [C].
- Si falla la carga del 606, se muestra el error en la pantalla ("No se pudieron cargar los gastos para el 606: …") [C].

## Efectos secundarios
- Ninguno en la base; las descargas se generan en el navegador [C].

## Casos límite
- **608 por fecha de la factura:** una factura de un mes anterior anulada hoy aparece en el 608 **de su mes de emisión**, que puede estar ya declarado, y no en el del mes de anulación [C][U].
- Facturas de contado de F-013: `monto_pagado = 0`, pero en el 607 solo se usan subtotal, ITBIS y total [C].
- Notas de crédito (B04): la app no las emite (F-013), así que no aparecen [C].
- Facturas de meses futuros: no entran en el mes actual (aquí el filtro sí tiene `lte fin`) [C].
- Gastos con NCF B11 (proveedor informal) se reportan en el 606 con su categoría [C][V].

## Señales observables en la UI
- Descripción: "Formatos 606, 607, 608, IT-1 e IR-17 con exportación en TXT (Oficina Virtual) o Excel"; selector de período; pestañas [C]. Captura `reportes.png` (pestaña 607) [V].

## Incertidumbres
- **U-027 (nueva):** conformidad de los TXT con la especificación vigente de la DGII (campos, orden, formatos de monto y fecha, cabeceras) y criterio de período del 608. Requiere una fuente oficial actualizada o la revisión del contador del usuario. **No se modifica en la réplica.**

## Hallazgos (al backlog)
- B-036: reportes vacíos sin explicación para roles sin acceso (agente); el 608 por fecha de emisión (a confirmar con U-027).

## Verificación
- Con los fixtures del mes: generar los cinco reportes como administrador y comparar las **cifras** con las calculadas en SQL; guardar los TXT y Excel de referencia en el corpus y compararlos **byte a byte** con la réplica.

## Verificación R2 (2026-12-23)
- [V] 607: resumen y TXT `DGII_607_<RNC>_<AAAAMM>.txt` con cabecera `607|RNC|periodo|N|Σ subtotal`, N líneas y CRLF, igual al cálculo desde la base; 608 con su resumen; el agente obtiene un 606 vacío sin aviso. Igual en pruebas.
- Suite `e2e/r2-ventas-cobros.mjs`: **19/19 con la construcción propia y con la de Lovable** (local, entorno reiniciado) y 6/6 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r2-resultado.txt`.
