# Contrato F-015 — Consultar facturas (lista, detalle, PDF y envío por correo)

Módulo M03 Ventas · Prioridad P1 · Rutas `/facturas` y `/facturas/$id` · Fuente: `facturas.index.tsx`, `facturas.$id.tsx`, `src/lib/factura-pdf`, `src/lib/email/send.ts`, ruta de servidor `/lovable/email/transactional/send`, plantilla `factura`.
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Actor y permisos
| Rol | Menú | Lista y detalle (RLS `fact_select`) | PDF | Correo |
|---|---|---|---|---|
| administrador, contador, agente | sí | su empresa [V] | sí [C] | sí [C] |
| super_admin | no (entra por URL) | **todas las empresas** (U-021) [V] | ver "Casos límite" | sí [C] |
| otra empresa (detalle por URL) | — | "Factura no encontrada" [V] | — | — |

## Precondiciones
- Sesión. Para el correo: sesión válida en el servidor (Bearer) y destinatario fuera de `suppressed_emails` [C].

## Entradas
- Búsqueda (en el cliente) por los campos de la factura, del cliente y las descripciones de sus líneas [C].
- Correo: destinatario (por defecto, el email del cliente; obligatorio: "Indica un correo de destino") [C].

## Comportamiento esperado
1. **Lista:** todas las facturas de la empresa, de la más reciente a la más antigua (por `created_at`), con NCF, fecha, cliente, subtotal, ITBIS, total y estado. Las anuladas y cerradas muestran su motivo bajo el estado [V].
2. Acciones por factura [V][C]:
   - todas: "Ver" (`/facturas/$id`);
   - pagadas y pendientes: además "PDF", "Email", "Editar" (`/facturas/nueva?id=`, F-014) y **"Anular"** (F-016);
   - solo pendientes: además "Cerrar" (F-016);
   - anuladas y cerradas: solo "Ver".
3. **Detalle:** datos de la empresa (con logo firmado de `tenant-assets`, válido 1 h), del cliente, las líneas, los totales y la condición de pago con el vencimiento. Botones: Volver, Imprimir (`window.print()`), Descargar PDF, "Crear conduce" (F-019), Cerrar y Anular según el estado [C].
4. **PDF** (jsPDF, en el navegador): se descarga como `<NCF>.pdf`. Si la factura está `pagada`, el PDF muestra pagado = total y saldo = 0 aunque `monto_pagado` sea 0 (contado) [C].
5. **Correo:** diálogo → `sendTransactionalEmail({templateName: "factura", recipientEmail, idempotencyKey: "factura:<id>:<email>", templateData})` → `POST /lovable/email/transactional/send` con el token de sesión → la ruta comprueba la sesión, la plantilla y la lista de supresión, crea o reutiliza un token de baja y **encola** el correo (`enqueue_email`, cola `transactional_emails`). El despachador lo envía por Lovable (F-050) → toast "Factura enviada por correo" [C].

## Efectos secundarios
- PDF: ninguno en la base [C].
- Correo: `email_send_log`, `email_unsubscribe_tokens` (uno por dirección) y un mensaje en la cola `pgmq`. Si el destinatario está suprimido, no se envía y se registra `suppressed` [C].
- Sin `logs_auditoria` del envío [C].

## Errores
- "Factura no encontrada" (detalle de otra empresa o inexistente) [V].
- "Error al generar PDF" o el mensaje de la excepción [C].
- Correo: errores de la ruta (401 sin sesión, 404 plantilla no encontrada, 400 sin destinatario) mostrados como texto crudo [C].
- Destinatario suprimido: la ruta responde `{success:false, reason:'email_suppressed'}` con 200, y **la UI muestra "Factura enviada por correo" igualmente** [C].

## Casos límite
- **Super admin:** los datos de la empresa para el PDF y el correo se leen con `tenants … limit(1)` **sin filtrar por empresa**. Para el super admin, que por RLS ve todas, el encabezado puede salir con **otra empresa** [C].
- El idempotency key evita reenviar la misma factura al mismo correo; un segundo intento no envía nada nuevo [U].
- La lista carga todas las facturas y todas sus líneas para la búsqueda, sin paginar [C].
- El orden es por `created_at`, no por fecha de factura ni por NCF [C].

## Señales observables en la UI
- Capturas: `.corpus/screenshots/2026-12-21/<usuario>/facturas.png`, `facturas__ID-factura-mora.png`; para otra empresa, `admin.alfa/facturas__ID-factura-de-BETA.png` ("Factura no encontrada") [V].

## Hallazgos (al backlog)
- **B-025 (seguridad):** la ruta de envío solo exige sesión. **El destinatario y todo el contenido del correo (`templateData`) los pone el navegador**, y cualquiera puede crear una cuenta (F-001). Con eso se envían "facturas" falsas desde `noreply@ingresaas.net` a cualquier dirección, con cualquier empresa e importes (phishing con el dominio de la app). Tampoco hay límite de envíos. Arreglo propuesto: que el servidor arme `templateData` a partir del `id` de la factura, verificando la empresa del usuario, y limite la frecuencia.
- B-026: éxito falso con el destinatario suprimido; encabezado de otra empresa para el super admin; lista sin paginar.

## Verificación
- Lista y detalle por rol contra las capturas; descargar el PDF de cada estado y compararlo visualmente; correo en local hacia una cola `pgmq` sintética (comprobar el payload encolado); probar B-025 en local con una cuenta sintética recién creada.

## Verificación R2 (2026-12-23)
- [V] Lista (200); otra empresa por URL → "Factura no encontrada"; PDF `<NCF>.pdf`; correo → ruta transaccional 200 `{success, queued}`, "Factura enviada por correo", `email_send_log` en `pending` (con correo propio, S4, llega por Resend).
- Suite `e2e/r2-ventas-cobros.mjs`: **19/19 con la construcción propia y con la de Lovable** (local, entorno reiniciado) y 6/6 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r2-resultado.txt`.

## Cambio aprobado B-071 (slice M2, 2026-12-25)
- Al enviar una factura por correo, el **servidor** genera el PDF (los mismos datos que "Descargar PDF", módulo `factura-pdf-datos.ts`) y lo **adjunta** con el nombre `<NCF>.pdf`; el cuerpo añade "Adjuntamos la factura en PDF.". El PDF solo se genera si la RLS deja ver la factura al usuario que envía (404 si no; 400 si se pide adjunto con otra plantilla). El navegador no envía ningún archivo.

## Cambio aprobado C1a (2026-12-26)
- **B-025:** el navegador solo indica plantilla (`factura` o `recibo-cobro`), documento y destinatario; el **servidor** monta el contenido desde la base con la sesión del usuario (RLS) e ignora cualquier `templateData` recibido. Otra plantilla → 403; documento ajeno o inexistente → 404; destinatario no válido → 400. **Límite:** 60 envíos por usuario y hora y 500 por empresa y día (configurables con `EMAIL_LIMITE_USUARIO_HORA` y `EMAIL_LIMITE_EMPRESA_DIA`); al superarlo, 429 "Demasiados envíos. Inténtalo más tarde.". Si el límite no se puede comprobar, no se envía (503). La factura lleva siempre su PDF adjunto.
