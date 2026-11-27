# Sprint 5 — Perfiles multirol y navegación

## Objetivo
Consolidar los perfiles multirol, mejorar la navegación administrativa y estabilizar la experiencia de clubes y cuentas.

## Actividades realizadas

### 1. Perfiles multirol
**Qué se realizó:** Se permitió que una persona tenga simultáneamente roles de entrenador y jugador, además de los roles administrativos y arbitrales.

**Cómo se realizó:** Firebase Auth identifica la cuenta y Firestore conserva `roles`, `rol` y los datos específicos. Las actualizaciones usan unión de roles para no sobrescribir permisos existentes.

### 2. Primer acceso de entrenadores
**Qué se realizó:** Los entrenadores nuevos reciben un enlace para definir su contraseña.

**Cómo se realizó:** La Cloud Function crea una cuenta nueva a partir del correo del entrenador y envía el enlace de configuración. Si el correo ya pertenece a otra cuenta sin rol de entrenador, no le agrega ese rol y deja el caso para revisión administrativa.

### 3. Privacidad del perfil
**Qué se realizó:** Se restringió el acceso a perfiles personales y al directorio de perfiles.

**Cómo se realizó:** `users/{uid}` y `profile_directory/{profileId}` solo son legibles por el propietario o por administración. La aplicación no debe consultar perfiles de terceros por documento mediante lecturas públicas; las vistas públicas usan resúmenes deportivos sin datos de identidad.

### 4. Catálogo y detalle de clubes
**Qué se realizó:** Los clubes se pueden consultar, abrir y explorar.

**Cómo se realizó:** Cada club abre una pantalla con equipos, jugadores y entrenadores. Las fichas enlazan con información resumida de las personas.

La ficha del árbitro incluye sus datos y acreditaciones, más el conteo e historial de partidos que tiene asignados. El calendario de actividad se calcula a partir de los partidos públicos y detecta asignaciones por ID y alias multirol.

### 5. Estabilidad de formularios
**Qué se realizó:** Se corrigió el assertion `_dependents.isEmpty` al guardar clubes y se eliminó el campo de club libre de la inscripción.

**Cómo se realizó:** El diálogo de clubes se convirtió en un widget Stateful autónomo. El selector de clubes oficiales usa `isExpanded` para evitar overflow en móviles.

## Resultado
La aplicación mantiene una identidad coherente por persona, soporta varios roles y ofrece navegación estable entre clubes, equipos y perfiles.

## Flujo de identidad

```text
Cuenta Firebase Auth → perfil privado Firestore asociado al UID
→ combinación de roles → rutas y capacidades disponibles
```

## Decisiones técnicas

- `roles` se actualiza mediante unión para conservar permisos existentes.
- Una cuenta puede combinar roles deportivos y administrativos sin perder las capacidades de administración.
- Los roles base de Firestore no se añaden como roles del usuario cuando existen roles guardados en el perfil; así una cuenta de club no recibe accidentalmente el rol de jugador.
- `users` y `profile_directory` son privados; no se deben habilitar lecturas globales para resolver búsquedas por documento.
- Los datos deportivos públicos se leen desde `public_teams`, una proyección separada de las inscripciones privadas.
- El detalle de clubes obtiene la lista pública de torneos y consulta la subcolección `public_teams` de cada torneo; no depende de la regla recursiva para consultas `collectionGroup`.
- Si falla la carga de equipos, los datos del club y su personal permanecen visibles; el error y la opción de reintento quedan limitados a la sección de equipos.
- El catálogo de clubes es la fuente de selección para nuevas inscripciones.
- Los diálogos con formularios administran sus propios controladores para evitar ciclos de vida inválidos.
- La navegación se adapta a usuarios anónimos, autenticados y administradores.

## Criterios de aceptación

- Una persona no pierde roles al completar o editar su perfil.
- Un usuario no puede leer perfiles de otras personas sin autorización administrativa.
- El detalle de club navega a equipos, jugadores y entrenadores.
- El formulario de clubes no produce el assertion `_dependents.isEmpty`.

## Evidencia técnica
- `lib/features/auth/`
- `lib/features/teams/presentation/screens/club_detail_screen.dart`
- `lib/features/teams/presentation/screens/clubs_screen.dart`
- Commits relacionados: `2e17049`, `c4e49f1`, `3ebfc46`, `b0d1e00`, `426c37b`, `6509383`.

---

**Método de validación:** revisión de flujos de registro, reutilización por documento, navegación de fichas y pruebas visuales en pantalla móvil.

## Detalle funcional implementado

- Perfil muestra nombre, documento, correo, cambio de contraseña y cierre de sesión.
- Usuarios con múltiples roles acceden a fichas independientes de jugador, entrenador y árbitro.
- Se normalizan equivalencias `player/jugador`, `coach/entrenador`, `referee/arbitro` y `public/publico`.
- El formulario de perfil persiste correo, documento y datos específicos de cada rol.
- Se detectan perfiles ya completos mediante banderas de completitud o datos obligatorios guardados.
- Se conserva el array de roles existente durante la actualización de perfil.
- El registro de club solicita primero el correo oficial de un club creado por la liga. El nombre del club y los datos del representante se cargan desde el catálogo y son administrados por la liga; no se permite crear cuentas para clubes que no estén en él.
- Antes de crear la cuenta se busca una coincidencia única por correo en `clubs`. Se cargan el ID y todos los datos del registro al perfil privado, y el perfil muestra la información de entrenador y asistente. Los datos del catálogo no se modifican.
- El perfil del club consulta el catálogo oficial en vivo para mostrar representante y entrenador; solo el administrador de liga puede modificar esos datos.
- La pantalla «Mis equipos inscritos» consulta planillas por el correo oficial del club en todos los torneos. Permite editar y reenviar estados pendientes o rechazados; la regla de Firestore impide editar planillas aprobadas o ajenas.
- El banner se incorporó a listado, detalle y alta de árbitros, calendario, equipos y perfil.
- Visitantes ven Home, Calendario e Iniciar sesión; usuarios autenticados ven Perfil según permisos.
- Se resolvieron problemas de navegación con `go_router`, `Navigator.push` y limpieza de pila al volver a Home.

## Incidencias y soluciones

- Se corrigió la coma faltante de `AppBar` en `profile_screen.dart`.
- Se eliminó el argumento `bottomNavigationBar` duplicado del detalle de árbitro.
- Se corrigió el assertion `_dependents.isEmpty` convirtiendo el diálogo de clubes en un widget Stateful autónomo.
- La edición de perfil actualiza únicamente el documento propio `users/{uid}` y, cuando está autorizado, su entrada propia en `profile_directory/{uid}`.
- El correo del club (`clubEmail`) no se usa como correo de la cuenta del entrenador (`coachEmail`).
- El administrador puede asignar nombre y correo de asistente desde el catálogo de clubes.
- Se retiraron de formularios, fichas y sincronización los campos de experiencia y especialidad.
