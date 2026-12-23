# Contrato F-011 — Clientes

Módulo M03 Ventas · Prioridad P1 · Ruta `/clientes` · Fuente: `src/routes/_authenticated/clientes.tsx` (`9cfa3c4`), esquema vivo, fixtures y capturas del 2026-12-21.
Marcas: **[V]** verificado en local o en capturas · **[C]** leído en el código o el esquema, sin ejecutar · **[U]** incierto (ver el registro de incertidumbres).

## Actor y permisos
| Rol | Menú | Ver (RLS `clientes_select`) | Crear / editar (RLS `clientes_write`) |
|---|---|---|---|
| administrador | sí | sí, su empresa [V] | sí [V] |
| contador | sí | sí, su empresa [V] | sí [C] |
| agente_facturacion | **sí** | sí, su empresa [V] | **no**: la RLS lo rechaza aunque la UI muestra "Nuevo cliente" y el lápiz de editar [C] |
| super_admin | no (se abre por URL) | **todas las empresas** (`super_admin_select_all_clientes`, U-021) [V] | solo en su propia empresa [C] |
| anónimo | — | redirige a `/login` (guarda solo en el cliente) [V] | — |

No hay borrado: ni la UI ni otra ruta borran clientes [C]. La columna `activo` existe, pero la UI no la muestra ni la cambia [C].

## Precondiciones
- Sesión con empresa (`current_tenant_id()` no nulo; con 2FA activa exige aal2) [C].

## Entradas
| Campo | Obligatorio | Validación en la UI | Validación en la BD |
|---|---|---|---|
| `tipo_documento` | sí (por defecto `rnc_empresa`) | lista: `rnc_empresa`, `rnc_persona`, `cedula` | enum `tipo_documento` |
| `documento` | sí | se quitan espacios y guiones **solo para validar**. RNC (empresa **o** persona): 9 **u** 11 dígitos. Cédula: 11 dígitos. Sin dígito verificador [C] | `NOT NULL`; **único por empresa** (`clientes_tenant_id_documento_key`) |
| `razon_social` | sí | no vacío | `NOT NULL` |
| `direccion`, `telefono`, `telefono_secundario` | no | ninguna | — |
| `provincia` | no | lista `PROVINCIAS_RD` | — |
| `email` | no | campo `type="email"`, pero **no se valida al guardar** (el botón no es un submit de formulario) [C] | — |

Entradas inválidas y su resultado:
- Falta razón social o documento → toast "Razón social y documento obligatorios" [C].
- Documento con formato incorrecto → toast "Documento con formato inválido" [C].
- Documento repetido en la misma empresa → toast con el mensaje crudo de Postgres (`duplicate key value violates unique constraint "clientes_tenant_id_documento_key"`) [C].

## Comportamiento esperado
1. Lista de los clientes de la empresa ordenados por `razon_social`, activos e inactivos sin distinción [C][V].
2. Búsqueda en el cliente (sin consulta nueva) por razón social, documento, email, teléfonos y provincia [C].
3. "Nuevo cliente" → diálogo → Guardar → `insert` con `tenant_id` del usuario → toast "Cliente creado" → la lista se recarga [C].
4. Lápiz → diálogo con los datos → Actualizar → `update` por `id` → toast "Cliente actualizado" [C].
5. Expandir un cliente muestra su tipo de documento, provincia, dirección, **sus cotizaciones y sus facturas** (número o NCF, fecha, estado, total). Cada una enlaza al formulario de edición (`/cotizaciones/nueva?id=` o `/facturas/nueva?id=`) [C].

## Efectos secundarios
- `INSERT` y `UPDATE` en `clientes` [C].
- Disparadores `trg_wh_cliente_ins` / `trg_wh_cliente_upd` → `emit_webhook(tenant, 'cliente.created' | 'cliente.updated', {id, razon_social, documento, tipo_documento, email, telefono})` → una fila en `webhook_deliveries` por endpoint activo suscrito al evento (o a `*`) [C].
- Sin asiento contable, sin correo y sin registro en `logs_auditoria` [C].

## Errores
- Los errores de Supabase se muestran **tal cual** en un toast (en inglés y con nombres técnicos), por ejemplo la violación de unicidad o, para el agente, `new row violates row-level security policy for table "clientes"` [C]. El diálogo queda abierto.

## Casos límite
- El documento se **guarda tal como se escribió** (con guiones o espacios), pero se valida sin ellos. "101-00000-1" y "101000001" cuentan como clientes distintos para la restricción única [C].
- Un RNC de 11 dígitos se acepta con el tipo `rnc_empresa`, y uno de 9 con `rnc_persona` (la validación no distingue) [C].
- Un email inválido se guarda [C].
- Los clientes inactivos (`activo=false`) aparecen igual en la lista; si se pueden facturar lo define F-013 [U].
- Lista vacía o sin resultados de búsqueda → "Sin clientes" [V].
- La lista carga **todas** las cotizaciones y facturas de la empresa para el desplegable, sin paginar [C].

## Señales observables en la UI
- Título "Clientes", subtítulo "Gestiona tu cartera de clientes", botón "Nuevo cliente" (también para el agente) [V].
- Columnas: Razón social, Documento, Teléfonos ("principal / secundario" o "—"), Email, Acciones [V].
- Diálogo "Nuevo cliente" / "Editar cliente"; botón "Guardar" / "Actualizar" [C].
- Captura de referencia: `.corpus/screenshots/2026-12-21/<usuario>/clientes.png`.

## Incertidumbres
- U-022: confirmar en local que el agente recibe el error de RLS al crear o editar (de momento solo leído en el código).
- ¿Se usa la columna `activo` en algún sitio (por ejemplo, para filtrar en la factura)? Se revisa en F-013.

## Hallazgos (al backlog, no a la réplica)
- B-022: el agente ve botones que la RLS le rechaza; errores crudos de Postgres en la UI; documento guardado sin normalizar (duplicados con y sin guiones); email sin validar.

## Verificación
- **Réplica:** con los fixtures, comparar con las capturas de referencia de `clientes` por rol; crear, editar, duplicar y meter documentos inválidos como admin, contador y agente; comprobar las filas de `webhook_deliveries` con un endpoint sintético activo.
- **Datos:** `select count(*) from clientes` por empresa y rol (RLS), igual que la verificación de los fixtures.

## Verificación en lote (2026-12-21)
- [V] V04: el agente **no** puede crear clientes → `new row violates row-level security policy for table "clientes"` (el error crudo que verá en el toast). U-022 resuelta para clientes.
- Evidencia: `.corpus/pruebas/verificacion-contratos-p1.txt` (local, esquema vivo + B-015 + B-018/B-019, fixtures, ROLLBACK).

## Verificación R2 (2026-12-23)
- [V] Alta (201, "Cliente creado"), edición (204, "Cliente actualizado"), validaciones ("Razón social y documento obligatorios", "Documento con formato inválido"), duplicado con el error crudo `clientes_tenant_id_documento_key`; webhooks `cliente.created` y `cliente.updated` con un endpoint activo; el agente ve el botón y la RLS lo rechaza con el error crudo (B-022).
- Suite `e2e/r2-ventas-cobros.mjs`: **19/19 con la construcción propia y con la de Lovable** (local, entorno reiniciado) y 6/6 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r2-resultado.txt`.
