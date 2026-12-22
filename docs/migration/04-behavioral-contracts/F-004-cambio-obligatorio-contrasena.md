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
