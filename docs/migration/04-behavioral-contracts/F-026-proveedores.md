# Contrato F-026 — Proveedores

Módulo M05 Compras y contabilidad · Prioridad P2 · Ruta `/proveedores` · Fuente: `proveedores.tsx`, RLS de `proveedores`.
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Actor y permisos
| Rol | Menú | Ver (RLS `prov_select`) | Crear / editar (`prov_manage`) |
|---|---|---|---|
| administrador, contador | sí | su empresa [V] | sí [C] |
| agente_facturacion | no (entra por URL) | **no ve nada** (lista vacía) [V] | no [C] |
| super_admin | no | no ve proveedores de otras empresas (sin política) [V] | — |
- La RLS permite borrar a administrador y contador; la UI no tiene botón de borrar [C].

## Entradas
| Campo | Validación |
|---|---|
| Tipo de documento | RNC Empresa, RNC Persona o Cédula [C] |
| Documento | obligatorio; **sin validación de formato** (a diferencia de los clientes, F-011); único por empresa (`proveedores_tenant_id_documento_key`) [C] |
| Razón social | obligatoria ("Razón social y documento obligatorios") [C] |
| Nombre comercial, dirección, teléfono, email | opcionales; vacíos se guardan como `null`; email sin validar [C] |
| Activo | sí / no (los inactivos no salen al registrar gastos, F-027) [C] |

## Comportamiento esperado
1. Lista por razón social [V]. "Nuevo" o editar → `insert` / `update` → "Proveedor creado" / "Proveedor actualizado" [C].

## Efectos secundarios
- Solo `proveedores`. Sin webhooks, auditoría ni asiento [C].

## Errores
- Validación de la UI; documento duplicado → mensaje crudo de Postgres [C].

## Casos límite
- Documento sin normalizar ni validar (guiones, longitud) [C].
- Los gastos con un proveedor que luego se desactiva conservan la referencia [C].

## Hallazgos (al backlog)
- B-037: sin validación de documento (incoherente con clientes); errores crudos.

## Verificación
- Captura `proveedores.png` por rol (el agente ve la lista vacía) [V]; crear, editar y duplicar en local.

## Verificación R3 (2026-12-23)
- [V] El contador crea (201, "Proveedor creado") y edita (204, "Proveedor actualizado"); validación de razón social y documento. El agente, por URL, recibe la lista vacía (RLS).
- Suite `e2e/r3-gastos-nomina.mjs`: **18/18 con la construcción propia y con la de Lovable** (local, entorno reiniciado) y 6/6 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r3-resultado.txt`.
