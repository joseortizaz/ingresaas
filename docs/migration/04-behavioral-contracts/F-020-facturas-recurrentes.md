# Contrato F-020 — Facturas recurrentes

Módulo M03 Ventas · Prioridad P1 · Ruta `/recurrentes` · Fuente: `recurrentes.tsx`, RPC `generar_facturas_recurrentes`, RLS de `facturas_recurrentes` y `factura_recurrente_lineas` (esquema vivo).
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

> **Resumen:** en producción esta funcionalidad **no emite facturas**. El "generador" es un esqueleto sin terminar que solo adelanta las fechas, y la lista de plantillas sale vacía por la falta de claves foráneas (B-016). La réplica debe conservar este comportamiento salvo que el usuario apruebe arreglarlo como slice aparte.

## Actor y permisos
| Rol | Menú | Ver | Crear / activar / pausar | Eliminar | "Ejecutar pendientes" |
|---|---|---|---|---|---|
| administrador | sí | su empresa (RLS) [C] | sí [C] | sí [C] | sí: afecta a **todas** las empresas [C] |
| agente | sí | su empresa [C] | sí [C] | **no** (`rec_delete` solo administrador y contador; la UI no muestra el error) [C] | sí: todas las empresas [C] |
| contador | **no** en el menú (entra por URL) | sí [C] | sí [C] | sí [C] | sí [C] |
| anónimo | — | — | — | — | sin acceso desde ADR-005 (antes, sí) |

## Entradas (nueva plantilla)
| Campo | Por defecto | Validación |
|---|---|---|
| Nombre, cliente | — | obligatorios ("Nombre y cliente requeridos") [C] |
| Tipo NCF, condición | B02, contado | listas [C] |
| Frecuencia | mensual | diaria, semanal, quincenal, mensual, bimestral, trimestral, anual [C] |
| Próxima emisión | hoy | también se guarda como `fecha_inicio` [C] |
| Fecha fin | vacía | opcional |
| Nº de cuotas | 1 | mínimo 1 en el input [C] |
| Líneas | — | descripción, cantidad, precio, ITBIS [C] |

## Comportamiento esperado (según el código)
1. **Lista** con nombre, cliente, frecuencia, próxima emisión, interruptor de activa y acciones, por `created_at` descendente [C].
   - **Comportamiento real:** la consulta usa el join `clientes(razon_social)`, que **falla con 400 (`PGRST200`)** porque `facturas_recurrentes` no tiene FK a `clientes` en el esquema vivo. La UI no muestra el error y enseña **"Sin plantillas recurrentes"** aunque existan [V] (B-016, captura `admin.alfa/recurrentes.png`).
2. **Crear:** `insert` de la plantilla (el `tenant_id` sale de `profiles`) y luego `insert` de las líneas **sin comprobar su error** → "Plantilla recurrente creada" [C].
3. **Activar / pausar:** `update activo` [C].
4. **Eliminar:** `confirm("¿Eliminar plantilla?")` → `delete` **sin comprobar el error** [C].
5. **"Ejecutar pendientes"** → `generar_facturas_recurrentes()` → "Proceso ejecutado: N plantillas avanzaron" [C].

## Comportamiento real de "Ejecutar pendientes" [C]
- Recorre **todas** las plantillas activas de **todas las empresas** con `proxima_emision ≤ hoy` (y dentro de `fecha_fin`).
- Arma las líneas y las cuotas (con monto 0), pero **no crea ninguna factura**. El código lo dice: `PERFORM 1; -- placeholder` y "llamar a crear_factura no es trivial sin auth context".
- Solo **adelanta `proxima_emision`** un intervalo según la frecuencia y cuenta las plantillas.
- Consecuencia: cualquier usuario de cualquier empresa que pulse el botón hace que **todas** las plantillas vencidas del sistema salten un período **sin facturar** (B-020, B-031).
- No hay cron que lo ejecute; solo el botón [C].

## Efectos secundarios
- `facturas_recurrentes` (insert, update, delete) y `factura_recurrente_lineas` (insert). El generador solo hace `UPDATE proxima_emision` [C].
- Ninguna factura, asiento, NCF, webhook ni correo [C].

## Errores
- "Nombre y cliente requeridos"; errores del insert de la plantilla en un toast; los errores de las líneas, del borrado y de la lista **se ignoran** [C].

## Casos límite
- Plantilla con fecha muy atrasada: cada ejecución avanza **un solo** intervalo, no hasta el presente [C].
- Una plantilla creada sin líneas (si falla el segundo insert) queda huérfana [C].

## Señales observables en la UI
- Título "Facturas recurrentes", subtítulo "Plantillas que se emiten automáticamente según la frecuencia" (no ocurre así), botones "Ejecutar pendientes" y "Nueva plantilla" [V].

## Hallazgos (al backlog)
- **B-031 (alta):** el generador no emite facturas (esqueleto), solo adelanta fechas, y lo hace para todas las empresas desde cualquier sesión; la UI afirma lo contrario. Junto con B-016 (lista vacía) y B-020 (alcance), la funcionalidad no está operativa en producción.
- Errores ignorados en las líneas, el borrado y la lista.

## Incertidumbres
- U-025 (nueva): ¿los usuarios saben que las recurrentes no funcionan, o las usan creyendo que facturan? Afecta a la prioridad del arreglo y a la comunicación. Conteo útil en producción, sin leer datos: `select count(*), count(*) filter (where activo) from facturas_recurrentes`.

## Verificación
- En local: crear una plantilla vencida en Alfa y otra en Beta; pulsar "Ejecutar pendientes" como Alfa; comprobar que no hay facturas nuevas y que **las dos** plantillas avanzaron.

## Verificación en lote (2026-12-21)
- [V] V03: "Ejecutar pendientes" pulsado por Alfa devolvió 2, **0 facturas nuevas** (11 → 11), y **avanzó la plantilla de Beta** (otra empresa).
- Evidencia: `.corpus/pruebas/verificacion-contratos-p1.txt` (local, esquema vivo + B-015 + B-018/B-019, fixtures, ROLLBACK).

## Verificación R2 (2026-12-23)
- [V] La lista falla con HTTP 400 (PGRST200, sin FK) y muestra "Sin plantillas recurrentes" (B-016); "Ejecutar pendientes" → 200, no crea facturas (B-031) y **avanza la plantilla de otra empresa** (B-020).
- Suite `e2e/r2-ventas-cobros.mjs`: **19/19 con la construcción propia y con la de Lovable** (local, entorno reiniciado) y 6/6 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r2-resultado.txt`.

## Cambio aprobado C1b (2026-12-26, ADR-017)
- **B-020:** "Generar" solo procesa las plantillas de la empresa del usuario (antes, las de todas las empresas) y exige administrador o agente.

## Cambio aprobado C2b (2026-12-28)
- **B-016:** con las claves foráneas, la lista **muestra sus registros** (antes, 400 PGRST200 y lista vacía).

## Cambio aprobado C2d (2026-12-29)
- **B-031:** el generador **emite la factura** de cada plantilla vencida (NCF con tope y vencimiento, asiento, cuotas iguales mensuales; a crédito sin cuotas vence a 30 días) con fecha de hoy y autor el creador de la plantilla. Se ejecuta **cada día a las 6:00 de RD** (cron `emitir-facturas-recurrentes`) y con **Ejecutar pendientes** (solo la empresa del usuario). Una plantilla atrasada emite **una** factura y salta al primer periodo futuro. Si falla, guarda el motivo (`ultimo_error`, visible en la lista) y se reintenta al día siguiente. Sin correo automático.

## Cambio aprobado D1 (2026-12-30, U-023)
- El **ITBIS se calcula después del descuento**: el descuento se reparte entre las líneas en proporción a su importe y cada línea guarda su ITBIS ya descontado (la suma de las líneas coincide con el del documento). Ejemplo: 1 000 al 18 % con 10 % de descuento → ITBIS 162, total 1 062 (antes 180 y 1 080). Sin descuento no cambia nada. Los documentos ya emitidos no se recalculan (decisión del usuario).
- Las recurrentes calculan el total (y las cuotas) igual, porque emiten con `crear_factura_api`.

## Cambio aprobado M6 (2026-12-31, B-080)
- El cliente de la plantilla es un **buscador predictivo**: al escribir se muestran las coincidencias por nombre (sin distinguir acentos ni mayúsculas) o por RNC o cédula (con o sin guiones, desde 3 dígitos); se elige con clic o con las flechas y Enter. Escape cierra la lista sin cerrar el formulario.
