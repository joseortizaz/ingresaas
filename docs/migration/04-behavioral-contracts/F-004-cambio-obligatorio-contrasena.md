# Contrato F-004 — Cambio obligatorio de contraseña

Módulo M01 Acceso · Prioridad P3 · Ruta `/cambiar-password` · Fuente: `cambiar-password.tsx`, `AppShell`, `profiles.debe_cambiar_password`.
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Comportamiento esperado
1. Los miembros creados por un administrador (F-008) tienen `debe_cambiar_password = true` [V]. `AppShell` los lleva a `/cambiar-password` en cualquier ruta privada [V] (captura `nuevo.alfa`).
2. Nueva contraseña (≥ 8 y repetida) → `updateUser` → `profiles.debe_cambiar_password = false` → 'Contraseña actualizada' [C].

## Casos límite
- **Solo en el cliente:** la política `profiles_update_self` permite al usuario poner `debe_cambiar_password = false` sin cambiar la contraseña, y nada impide usar la API con la contraseña provisional [C] (B-051).
- Si `updateUser` va bien pero falla el `update` del perfil, se vuelve a pedir el cambio [C].

## Verificación
- Captura `nuevo.alfa/cambiar-password.png` [V]; en local, intentar el `update` directo del indicador.

## Verificación en lote (2026-12-21)
- [V] X02: el propio usuario pone `debe_cambiar_password = false` con un `UPDATE` directo (1 fila), sin cambiar la contraseña (B-051).
- Evidencia: `.corpus/pruebas/verificacion-contratos-p3.txt` (local, esquema vivo + B-015 + B-018/B-019, fixtures, ROLLBACK).

## Verificación R1 (2026-12-23)
- [V] `nuevo.alfa` va a `/cambiar-password` desde cualquier ruta privada; validaciones; `PUT /auth/v1/user` 200 → `/dashboard`; indicador en `false`; ya navega libremente.
- [V] Detalle: tras el cambio la página hace una **recarga completa** (`window.location.href`), así que el aviso "Contraseña actualizada" apenas se ve (B-065).
- Misma suite (`e2e/r1-acceso-empresa.mjs`) **23/23 con la construcción propia y con la de Lovable** (local) y 15/15 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r1-resultado.txt`.

## Cambio aprobado C1c (2026-12-26)
- **B-051:** el usuario ya no puede quitarse `debe_cambiar_password` (solo puede modificar nombre y correo de su perfil). La pantalla de cambio obligatorio llama a una función de servidor que cambia la contraseña y quita el indicador a la vez.

## Cambio aprobado C4b (2026-12-29)
- **B-065:** tras el cambio se navega al panel sin recarga completa; el aviso «Contraseña actualizada» se ve.
