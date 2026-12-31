# Contrato F-046 — Auditoría

Módulo M08 · Prioridad P3 · Ruta `/auditoria` · Fuente: `auditoria.tsx`.
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Actor
- Solo administrador (página: 'Solo administrador.'; RLS de `logs_auditoria`) [V].

## Comportamiento esperado
- Últimos **200** registros de `logs_auditoria` (fecha, usuario, acción, tabla, detalle) [C].

## Qué se audita (y qué no)
- Sí: registro de empresa, creación, edición, anulación y cierre de facturas, cobros (registro, edición y anulación), edición de gastos, cierre de nómina, alta de miembros y eliminación de empresas [C].
- **No:** clientes, productos, gastos nuevos, pagos de gastos, cotizaciones, conduces, configuración fiscal, secuencias NCF, envíos de correo, inicios de sesión [C] (B-056).

## Verificación
- Captura `admin.alfa/auditoria.png` (19 registros en los fixtures) [V].

## Verificación R4 (2026-12-23)
- [V] El administrador carga `logs_auditoria` con `limit=200`; el contador ve "Solo administrador.".
- Suite `e2e/r4-planes-api.mjs`: **11/11 con la construcción propia y con la de Lovable** (local, entorno reiniciado) y 5/5 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r4-resultado.txt`.

## Cambio aprobado C4b (2026-12-29)
- **B-064:** nueva columna «Usuario» con el correo del autor, guardado al registrar la acción (`logs_auditoria.usuario_email`); se conserva aunque se borre la cuenta.

## Cambio aprobado D2 (2026-12-30, U-021)
- El super admin solo puede leer de otras empresas los eventos de plataforma: `registro_empresa`, `empresa_eliminada`, `miembro_agregado` y `solicitar_plan`.
