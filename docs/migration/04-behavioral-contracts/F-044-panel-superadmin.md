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
