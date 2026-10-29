# Diagrama de roles y permisos

```mermaid
flowchart LR
  AUTH[Firebase Auth] --> SESSION[Sesión activa]
  SESSION --> CLAIMS[Custom claims y roles]
  CLAIMS --> ADMIN[Administrador]
  CLAIMS --> LIGA[Administrador de liga]
  CLAIMS --> COACH[Entrenador]
  CLAIMS --> PLAYER[Jugador]
  CLAIMS --> REF[Árbitro]

  ADMIN --> A1[Gestionar torneos]
  ADMIN --> A2[Gestionar usuarios]
  LIGA --> L1[Gestionar clubes]
  LIGA --> L2[Aprobar inscripciones]
  LIGA --> L3[Asignar grupos y generar fase 1]
  COACH --> C1[Inscribir equipo]
  COACH --> C2[Gestionar plantilla]
  PLAYER --> P1[Consultar perfil y equipos]
  REF --> R1[Gestionar planilla autorizada]
  REF --> R2[Registrar eventos del partido]
```

## Matriz de autorización

| Capacidad | Admin | Admin liga | Entrenador | Jugador | Árbitro |
| --- | :---: | :---: | :---: | :---: | :---: |
| Consultar información pública | Sí | Sí | Sí | Sí | Sí |
| Crear y editar torneos | Sí | Sí | No | No | No |
| Gestionar clubes | Sí | Sí | No | No | No |
| Aprobar inscripciones | Sí | Sí | No | No | No |
| Inscribir equipo | Sí | Sí | Sí | No | No |
| Administrar plantilla propia | No | No | Sí | No | No |
| Registrar partido en vivo | No | No | No | No | Sí |
| Aprobar y bloquear planilla | Sí | Sí | No | No | Sí |
| Crear cruces de fase 2 | Sí | Sí | No | No | No |

Una cuenta puede tener más de un rol. Las acciones administrativas están disponibles si la sesión tiene `admin` o `admin_liga`, incluso cuando también tiene roles de jugador, entrenador o árbitro. El enrutador, los controles de pantalla y las reglas usan la misma autorización; la regla de Firestore es la protección definitiva.

## Límites de acceso a datos

- `users/{uid}` y `profile_directory/{profileId}`: lectura del propietario o de administración; no son directorios públicos para búsquedas por documento.
- `tournaments/{tournamentId}/registrations/{registrationId}`: lectura por administración del torneo o entrenador vinculado a esa solicitud. Los reenvíos conservan el vínculo al correo del entrenador.
- `tournaments/{tournamentId}/public_teams/{teamId}`: proyección pública con datos deportivos limitados, separada del documento privado de inscripción.
- `tournaments/{tournamentId}/matches/{matchId}`: creación y eliminación por administración; los oficiales asignados solo modifican campos operativos permitidos y no pueden editar un partido finalizado.

Validar las reglas localmente con el emulador antes de desplegar:

```powershell
firebase emulators:exec --only firestore --project demo-handplay "echo Firestore rules loaded"
firebase deploy --only firestore:rules --project handplaydemo
```
