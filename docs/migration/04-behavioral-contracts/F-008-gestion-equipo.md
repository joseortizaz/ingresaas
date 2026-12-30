# Contrato F-008 — Gestión del equipo

Módulo M02 Empresa · Prioridad P3 · Ruta `/perfil-empresa` (pestaña Equipo) · Fuente: `team.functions.ts` (server functions con `requireSupabaseAuth` y `supabaseAdmin`).
Marcas: **[V]** verificado · **[C]** leído en el código o el esquema · **[U]** incierto.

## Actor
- Administrador. La comprobación de rol es `roles.some(r => r.role === 'administrador')` **en cualquier empresa**, no en la actual [C] (B-053).

## Acciones (todas registran en `logs_auditoria` salvo indicación)
| Acción | Comportamiento | Restricciones |
|---|---|---|
| Agregar miembro (`addMember`) | crea la cuenta en Auth con una contraseña provisional, `invited_to_tenant`, perfil en la empresa con `debe_cambiar_password`, borra roles de otras empresas de la cuenta nueva y asigna el rol | **Desde ADR-006:** si el correo ya existe → 'Ese correo ya tiene una cuenta en IngreSaaS…' [V]. **Antes (en producción hasta publicar #27):** tomaba la cuenta existente (B-049) [V] |
| Cambiar rol (`updateMemberRole`) | borra los roles del miembro en la empresa e inserta el nuevo | miembro de la misma empresa ('Miembro de otro tenant') [C] |
| Quitar miembro (`removeMember`) | borra roles y perfil; borra la cuenta si no le queda perfil | no a sí mismo; no a un super_admin; misma empresa [C] |
| Restablecer contraseña (`resetMemberPassword`) | fija una contraseña y `debe_cambiar_password` | misma empresa [C] |
| Quitar 2FA (`resetMemberMfa`) | borra los factores del miembro | misma empresa [C] |

## Efectos secundarios
- Cada alta crea una **empresa huérfana** "Mi Empresa" (B-050) [V].

## Verificación
- `.corpus/pruebas/toma-cuenta-resultado.txt` (antes) y `b049-despues.txt` (después) [V].

## Verificación R1 (2026-12-23)
- [V] Alta de miembro (server function 200, "Miembro creado…"): misma empresa, `debe_cambiar_password`, **rol por defecto del formulario: Agente de Facturación**, empresa huérfana "Mi Empresa" (B-050). Correo existente rechazado (ADR-006). Cambio de rol, restablecer contraseña.
- [V] **Quitar acceso borra perfil y roles pero no la cuenta de Auth:** `deleteUser` falla por `logs_auditoria` (B-064) y `removeMember` oculta el error.
- Misma suite (`e2e/r1-acceso-empresa.mjs`) **23/23 con la construcción propia y con la de Lovable** (local) y 15/15 en modo humo en pruebas. Evidencia: `.corpus/pruebas/r1-resultado.txt`.

## Cambio aprobado B-070 (slice M1, 2026-12-25)
- Los correos de autenticación (alta, invitación, enlace de acceso, recuperación, cambio de correo y reautenticación) pasan a **español**, con el nombre **IngreSaaS** en el texto, el asunto y el remitente. El original estaba en inglés y usaba el nombre antiguo «balanceactivo». Enlaces, caducidades y flujo, sin cambios.

## Cambio aprobado C1c (2026-12-26)
- **B-053:** agregar, cambiar el rol o quitar miembros exige ser administrador **de la empresa actual** (antes bastaba con serlo en cualquiera) y con la 2FA superada si está activa.
- **B-050:** agregar un miembro ya no crea una empresa huérfana "Mi Empresa": el servidor deja una invitación (tabla solo de servidor) que el disparador de alta consume por el correo.

## Cambio aprobado C4b (2026-12-29)
- **B-064:** se puede borrar la cuenta de un miembro aunque figure como autor (auditoría, facturas, cobros, claves de API, certificados): esos registros se conservan con el autor en blanco y la auditoría conserva su correo. Si el borrado de la cuenta falla, se informa: «Se quitó del equipo, pero su cuenta de acceso no se pudo eliminar: …».
