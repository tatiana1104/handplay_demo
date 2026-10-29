# Diagrama de base de datos

## Modelo lógico Firestore

Firestore utiliza una colección principal de torneos con subcolecciones operativas. Los perfiles se mantienen en `users` y `profile_directory` con acceso privado; las vistas públicas usan una proyección deportiva separada.

```mermaid
erDiagram
  USERS {
    string uid PK
    string displayName
    string email
    string document
    string documentNumber
    string[] roles
    timestamp createdAt
  }
  PROFILE_DIRECTORY {
    string id PK
    string uid FK
    string name
    string document
    string documentNumber
    string phone
    string role
  }
  CLUBS {
    string id PK
    string name
    string normalizedName
    timestamp createdAt
  }
  TOURNAMENTS {
    string id PK
    string name
    string format
    string status
    int groupCount
    int[] advancingPositions
    int phaseOneRounds
    timestamp registrationDeadline
  }
  REGISTRATIONS {
    string id PK
    string teamName
    string clubEmail
    string coachEmail
    string coachDocument
    string phaseOneGroup
    string status
    string tournamentId FK
  }
  PUBLIC_TEAMS {
    string registrationId PK
    string teamName
    string clubName
    string category
    string status
    int playerCount
  }
  TEAMS {
    string id PK
    string registrationId FK
    string name
    string status
  }
  MATCHES {
    string id PK
    string tournamentId FK
    string homeTeamId FK
    string awayTeamId FK
    int phase
    int round
    string status
    int homeScore
    int awayScore
  }
  USERS ||--o{ PROFILE_DIRECTORY : "perfil asociado"
  TOURNAMENTS ||--o{ REGISTRATIONS : contiene
  TOURNAMENTS ||--o{ PUBLIC_TEAMS : publica
  TOURNAMENTS ||--o{ MATCHES : programa
  REGISTRATIONS ||--o| TEAMS : construye
  REGISTRATIONS ||--o| PUBLIC_TEAMS : proyecta
  CLUBS ||--o{ REGISTRATIONS : asocia
  MATCHES }o--|| TEAMS : local
  MATCHES }o--|| TEAMS : visitante
```

## Rutas Firestore

```text
users/{uid}
users/club_{emailKey}  (usuario de club creado al inscribir)
clubs/{clubId}          (email, coachName, coachDocument, coachEmail, assistantName, assistantDocument, assistantEmail)
users/club_{emailKey}   (usuario Firestore asociado al correo del club)
profile_directory/{profileId}
clubs/{clubId}
tournaments/{tournamentId}
tournaments/{tournamentId}/registrations/{registrationId}
tournaments/{tournamentId}/teams/{registrationId}
tournaments/{tournamentId}/public_teams/{registrationId}  (proyección pública sanitizada)
tournaments/{tournamentId}/public_teams/{teamId}/matches/{matchId}  (estadísticas públicas del equipo)
tournaments/{tournamentId}/matches/{matchId}  (jornada, leg: ida|vuelta, homeTeamId, awayTeamId)
```

## Estados principales

```mermaid
stateDiagram-v2
  [*] --> pending: Inscripción creada
  pending --> approved: Administrador aprueba
  pending --> rejected: Administrador rechaza
  rejected --> pending: Reenvío o edición
  approved --> teamCreated: Equipo construido
  teamCreated --> active: Participa en partidos
```

## Integridad y seguridad

- `document` y `documentNumber` son datos personales y solo se consultan en flujos autorizados.
- `clubEmail` identifica al correo institucional del club, no al entrenador.
- `coachEmail` identifica la cuenta de entrenador asociada a una solicitud y no debe reutilizar `clubEmail`.
- `users` y `profile_directory` son privados; las vistas públicas consumen `public_teams`, que excluye documentos y contactos personales.
- `phaseOneGenerationId` identifica los partidos de una generación de fase 1; las generaciones previas no se borran ni reemplazan automáticamente.
- Las estadísticas se calculan con inscripciones y partidos aprobados/finalizados.
- Los partidos y planillas respetan roles y permisos de Firebase.
- Un registro pendiente no debe alimentar tablas públicas de posiciones.
