# Contrato F-044 — Panel del super administrador

Módulo M08 · Prioridad P3 · Ruta `/superadmin` · Fuente: `superadmin.tsx`, `superadmin.functions.ts`.
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Actor
- `super_admin` (página y server functions comprueban el rol) [V]. **La cuenta se podía tomar con B-049** hasta publicar #27 [V].

## Comportamiento esperado
1. Empresas con su suscripción, perfiles, roles, facturación y auditoría de altas [C][V].
2. `infoCuentasAcceso`: correos de registro y datos de acceso de las cuentas (Auth admin) [C].
3. **Activar / suspender suscripción** y **activar / suspender nómina** (`update suscripciones`) [C][V].
4. **Eliminar empresa** (`eliminarEmpresa`): solo si no tiene datos ('No se puede eliminar: la empresa tiene datos (…). Suspéndela en su lugar.'), nunca la de la plataforma; borra la empresa y las cuentas que queden sin perfil [C].

## Casos límite
- Suspender no tiene efecto en la app (F-043) [C].
- Por RLS, el super admin lee clientes, facturas, cobros y asientos de **todas** las empresas (U-021) [V].

## Verificación
- Captura `super.admin/superadmin.png` [V].

## Verificación R4 (2026-12-23)
- [V] El super admin ve **todas** las empresas (U-021); "Eliminar" está deshabilitado para la empresa de la plataforma y para las que tienen datos.
- [V] Sobre una empresa nueva: "Activar" → "Suscripción activada"; "Activar nómina" → "Nómina activada" (`activa/activa`); "Eliminar" (sin datos) → 200, "Empresa eliminada": se borran la empresa **y la cuenta que queda sin perfil**.
- Suite `e2e/r4-planes-api.mjs`: **11/11 con la construcción propia y con la de Lovable** (local, entorno reiniciado) y 5/5 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r4-resultado.txt`.

## Cambio aprobado C4b (2026-12-29)
- **B-059:** el panel incluye la tarjeta de cambio de contraseña (además de la verificación en dos pasos).

## Cambio aprobado D2 (2026-12-30, U-021)
- El super admin **ya no lee** facturas, cobros, clientes, asientos ni líneas de asiento de las empresas. «Facturas emitidas», «Volumen total» y el volumen por empresa (con el del mes) salen de `resumen_empresas_superadmin()`, que solo devuelve totales. «Eliminar» sigue habilitado solo en empresas sin facturas.
- Sigue viendo empresas, perfiles, roles y suscripciones de todas (administración de la plataforma).
