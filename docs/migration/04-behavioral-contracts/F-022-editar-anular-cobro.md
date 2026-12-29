# Contrato F-022 — Editar o anular cobro

Módulo M04 Cobros · Prioridad P1 · Ruta `/cobros` (sección de cobros registrados) · Fuente: `cobros.tsx`, RPC `editar_cobro` y `anular_cobro`. **Estado tras ADR-005** (migración `20261221130000`, pendiente de aplicar en producción por el usuario).
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Actor y permisos
- Administrador y agente desde el menú (contador por URL). Tras ADR-005 las dos RPC exigen sesión y **empresa actual** (`current_tenant_id()`, que respeta la 2FA). **No comprueban el rol**, a propósito, para conservar el uso del agente [V].
- **Antes de ADR-005 (lo que hay hoy en producción):** un usuario de otra empresa podía editar y anular cobros ajenos (B-019) [V].

## Entradas
- **Editar:** monto (> 0, "Monto inválido"), fecha, método, banco (obligatorio si no es efectivo; **de la misma empresa** tras ADR-005: "Banco no válido") y nota [C][V].
- **Anular:** motivo de al menos 3 caracteres ("Debe indicar un motivo de anulacion") [C].

## Comportamiento esperado
**Editar** (`editar_cobro`):
1. Rechaza los cobros anulados ("No se puede editar un cobro anulado") y los de facturas anuladas o cerradas [C].
2. Borra el asiento del cobro [C].
3. `facturas.monto_pagado = monto_pagado − monto anterior + monto nuevo` [V].
4. **Intenta crear un asiento nuevo con las cuentas `'1101'` y `'1102'`, que no existen** → **el cobro editado queda sin asiento** (B-021) [C].
5. Actualiza el cobro (monto, fecha, método, banco, nota, `updated_at/by`); estado de la factura `pagada` o `pendiente` según el pagado [V].
6. `logs_auditoria` "editar_cobro" con el antes y el después [C].

**Anular** (`anular_cobro`):
1. Rechaza los ya anulados [C].
2. Cobro `estado = 'anulado'`, `motivo_estado`; **borra** su asiento (no hace reversión) [C].
3. `monto_pagado −= monto` (mínimo 0); la factura vuelve a `pendiente` si queda saldo (salvo anulada o cerrada) [V].
4. `logs_auditoria` "anular_cobro" [C].

## Efectos secundarios
- Webhooks `cobro.updated` (disparador sobre `cobros`) y `factura.updated` [C].
- **Contabilidad:** editar deja el cobro sin asiento (B-021); anular **borra** el asiento en lugar de revertirlo, a diferencia de F-016 [C].

## Errores
- Mensajes de las RPC y de la UI indicados arriba, en un toast [C].

## Casos límite
- Editar un cobro con un monto que deja la factura sobrepagada: se permite [C].
- Editar una vez basta para perder el asiento; anular tampoco lo recupera [C].

## Señales observables en la UI
- Diálogos "Guardar cambios" y "Confirmar anulación" (`cobros.tsx`) [C]. Captura `cobros.png` [V].

## Hallazgos (al backlog)
- B-021 (ya registrado): `editar_cobro` no recrea el asiento.
- B-033: anular borra el asiento en lugar de revertirlo (incoherente con F-016, sin rastro contable).

## Verificación
- En local, con ADR-005 aplicado: editar el monto y comprobar `monto_pagado`, el estado y que **no queda asiento**; anular y comprobar estado, pagado y asiento borrado; probar desde otra empresa ("Cobro no encontrado") y con un banco ajeno ("Banco no válido").

## Verificación en lote (2026-12-21)
- [V] V09: tras `editar_cobro`, `cobros.asiento_id` = **NULL** (B-021 confirmado).
- Evidencia: `.corpus/pruebas/verificacion-contratos-p1.txt` (local, esquema vivo + B-015 + B-018/B-019, fixtures, ROLLBACK).

## Verificación R2 (2026-12-23)
- [V] Editar (204, "Cobro actualizado") deja el cobro **sin asiento** (B-021); anular (204, "Cobro anulado") devuelve la factura a `pendiente` con pagado 0.
- Suite `e2e/r2-ventas-cobros.mjs`: **19/19 con la construcción propia y con la de Lovable** (local, entorno reiniciado) y 6/6 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r2-resultado.txt`.

## Cambio aprobado C2a (2026-12-28, ADR-018)
- **B-021:** editar un cobro **recrea su asiento** (cuenta según el método) y valida el nuevo importe contra el saldo. Los 15 cobros de producción que habían perdido su asiento se reparan en la migración (función `reparar_asientos_cobros`, auditada).
