# Contrato F-034 — Préstamos a empleados

Módulo M06 Nómina · Prioridad P2 · Ruta `/nomina/prestamos` · Fuente: `nomina.prestamos.tsx`. Fixtures: 1 préstamo activo [V].
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

> **Resumen:** la lista **sale vacía en producción**: el join con `empleados` falla (400 `PGRST200`) porque `prestamos_empleado` no tiene FK (B-016) [V]. Registrar sigue funcionando.

## Actor y permisos
- Administrador y contador [C].

## Entradas
- Empleado, monto (> 0: "Empleado y monto requeridos"), cuota, fecha de inicio, descontar en nómina (sí/no), notas → `insert` con `saldo = monto` → "Préstamo registrado" [C].

## Comportamiento esperado
1. Lista con empleado, monto, saldo, cuota y estado [C] (**rota**, ver resumen).
2. "Cancelar" (activos) → `update estado = 'cancelado'` → "Préstamo cancelado" [C].
3. La nómina descuenta la cuota y baja el saldo al **cerrarse** (F-033); el préstamo pasa a `pagado` al llegar a 0 [V].

## Efectos secundarios
- `prestamos_empleado` [C]. **Sin asiento al prestar el dinero** (la salida de caja no se contabiliza) [C].

## Hallazgos (al backlog)
- B-046: el préstamo no genera asiento de desembolso; junto con B-013, la contabilidad de préstamos está incompleta.

## Verificación
- En local: registrar y cancelar; comprobar el saldo tras cerrar una nómina; comprobar el 400 de la lista sin FK.

## Verificación R3 (2026-12-23)
- [V] La lista falla con HTTP 400 (PGRST200, sin FK) y sale vacía (B-016); registrar un préstamo sigue funcionando (201, "Préstamo registrado").
- Suite `e2e/r3-gastos-nomina.mjs`: **18/18 con la construcción propia y con la de Lovable** (local, entorno reiniciado) y 6/6 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r3-resultado.txt`.

## Cambio aprobado C2b (2026-12-28)
- **B-016:** con las claves foráneas, la lista **muestra sus registros** (antes, 400 PGRST200 y lista vacía).

## Cambio aprobado C3 (2026-12-29)
- **B-013:** el préstamo se registra con su **asiento** (débito 1.1.02.02 Préstamos a Empleados, crédito la caja o banco elegido en «Sale de»); la cuota no puede superar el monto. El cierre de nómina acredita las cuotas descontadas a 1.1.02.02 y el asiento cuadra. Cancelar sigue sin asiento (B-077).

## Cambio aprobado C4b (2026-12-29)
- **B-077:** «Cancelar» abre un diálogo. Con saldo pendiente se elige si el empleado lo devolvió (entra en Caja o Banco) o se condona (gasto 6.1.02.01 Sueldos y Salarios); se registra el asiento con haber 1.1.02.02 y el préstamo queda cancelado con saldo 0 (RPC `cancelar_prestamo_empleado`). Sin saldo, solo cambia el estado. Los préstamos ya no se modifican ni borran directamente.
