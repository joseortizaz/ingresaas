# Contrato F-009 — Configuración fiscal (NCF, ITBIS, bancos, recordatorios)

Módulo M02 Empresa · Prioridad P3 · Ruta `/configuracion` · Fuente: `configuracion.tsx`.
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Actor
- **Solo administrador** (chequeo en la página y RLS de `tenants`) [V].

## Comportamiento esperado
1. **Datos fiscales:** RNC (validado: 9 u 11 dígitos), razón social, nombre comercial, régimen (ordinario o RST), dirección, teléfono, tasas de ITBIS principal y reducida, retenciones ISR de servicios y alquileres, días de aviso y recordatorios activos → `update tenants` → 'Configuración guardada' [C].
2. **Secuencias NCF** (`ncf_secuencias`): editar prefijo, secuencia actual, tope y activo → 'Secuencia NCF actualizada' [C].
3. **Bancos:** alta y activar/desactivar (los inactivos no salen al cobrar, F-021) [C].
4. **Facturación electrónica:** ver F-010 (fuera de la réplica) [V].

## Casos límite
- **Configuración sin efecto:** las tasas de ITBIS, las retenciones ISR y el régimen fiscal **se guardan pero ninguna función ni pantalla los usa** (la tasa se elige por línea: 18/16/0) [C] (B-054).
- Editar `secuencia_actual` hacia atrás puede repetir NCF; `siguiente_ncf_libre` salta los ya usados [C].
- `secuencia_hasta` no se comprueba al emitir: no hay aviso de NCF agotados [C].
- Los días de aviso y el interruptor de recordatorios alimentan F-025 [C].

## Verificación
- Captura `configuracion.png` (404 de `ecf_secuencias` en la red, B-007) [V].

## Verificación en lote (2026-12-21)
- [V] X04: con el tope de B02 en 2, la siguiente factura recibió **B0200000003**: el tope no se comprueba.
- Evidencia: `.corpus/pruebas/verificacion-contratos-p3.txt` (local, esquema vivo + B-015 + B-018/B-019, fixtures, ROLLBACK).

## Verificación R1 (2026-12-23)
- [V] RNC no válido rechazado; guardar (PATCH 204, "Configuración guardada"; las tasas no tienen efecto, B-054); tope de NCF B02 guardado al salir del campo ("Secuencia NCF actualizada"); banco creado y desactivado. El contador ve "Solo el administrador puede ver esta sección." (también en pruebas).
- Misma suite (`e2e/r1-acceso-empresa.mjs`) **23/23 con la construcción propia y con la de Lovable** (local) y 15/15 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r1-resultado.txt`.

## Cambio aprobado C2c (2026-12-28)
- **B-054 (parte):** con la secuencia **agotada** (actual ≥ hasta) o **vencida** no se emite la factura (app y API) y el error lo explica. Aviso en Configuración, Nueva factura y el diálogo de conversión cuando quedan **menos de 50** números o vence en **30 días** (RPC `estado_ncf`, para los roles que facturan). ITBIS, retenciones y régimen siguen sin uso.

## Cambio aprobado M5 (2026-12-30)
- **B-054:** las tasas de ITBIS principal y reducida son las que se ofrecen en las líneas de facturas, cotizaciones y productos (la principal, por defecto); las retenciones de ISR se proponen en Gastos; el régimen fiscal es informativo (nota en pantalla). Al guardar, las demás pantallas usan los valores nuevos sin recargar.
