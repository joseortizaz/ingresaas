# Contrato F-007 — Perfil de empresa (datos, logo y firma)

Módulo M02 Empresa · Prioridad P3 · Ruta `/perfil-empresa` (pestaña Empresa) · Fuente: `perfil-empresa.tsx`, RLS de `tenants`, bucket `tenant-assets`.
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Actor y permisos
- Editar: **administrador** (`tenant_update_admin`; la UI deshabilita la edición a los demás: `canEdit = isAdmin`) [C][V]. Contador y agente ven [V].

## Comportamiento esperado
1. Datos de la empresa (razón social, nombre comercial, RNC, dirección, teléfono…) → `update tenants` → 'Guardar' [C].
2. **Logo y firma:** subida al bucket `tenant-assets` y ruta guardada en `tenants.logo_url` / `firma_url`; se muestran con URL firmada de 1 h (menú, PDF de facturas, cotizaciones, conduces y recibos) [C].

## Incertidumbres
- U-028 (nueva): políticas del bucket `tenant-assets` (¿un usuario puede leer o sobrescribir los archivos de otra empresa?). El esquema exportado no incluye `storage.objects`; hace falta exportar las políticas de storage.

## Verificación
- Captura `perfil-empresa.png` por rol [V]; subida en local con storage (no levantado en las pruebas).

## Verificación R1 (2026-12-23)
- [V] El administrador edita (PATCH `tenants` 204, "Datos guardados") y sube el logo (storage 200, "Logo actualizada", ruta en la carpeta de su empresa). El contador ve los 5 campos deshabilitados y sin Guardar.
- Misma suite (`e2e/r1-acceso-empresa.mjs`) **23/23 con la construcción propia y con la de Lovable** (local) y 15/15 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r1-resultado.txt`.
