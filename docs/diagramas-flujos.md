# Diagramas de flujo

## Autenticación y carga del perfil propio

```mermaid
flowchart TD
  A[Usuario crea cuenta o inicia sesión] --> B[Firebase Auth resuelve UID]
  B --> C[Leer users/{uid} propio]
  C --> D{¿Existe el perfil propio?}
  D -- Sí --> E[Conservar datos y roles del perfil]
  D -- No --> F[Crear perfil básico propio]
  E --> G[Completar datos del rol seleccionado]
  F --> G
  G --> H[Combinar roles autorizados]
  H --> I[Abrir rutas permitidas]
```

Las pantallas no buscan perfiles de terceros por documento mediante lecturas públicas. Las reglas permiten lectura de perfiles propios y de administración.

## Unificación manual de cuenta y ficha en el plan Spark

```mermaid
flowchart TD
  A[Jugador crea cuenta] --> B[Admin busca documento]
  B --> C[Leer users y profile_directory con permisos de admin]
  C --> D[Seleccionar cuenta destino y orígenes]
  D --> E{"¿Documentos coinciden y aprobaciones son compatibles?"}
  E -- No --> F[Cancelar sin cambios]
  E -- Sí --> G[Transacción combina perfil e inscripciones]
  G --> H[Marcar cuenta antigua como migrada]
  G --> I[Marcar ficha con linkedUid y linkedAt]
  H --> J[Conservar los registros de origen]
  I --> J
  J --> K[No trasladar roles ni eliminar cuenta Auth]
```

El registro e inicio de sesión no llaman a Cloud Functions, por lo que también funcionan en Spark. La herramienta solo está disponible para administración y las reglas de Firestore siguen protegiendo los datos. Los roles del perfil destino y sus aprobaciones no se modifican; tampoco se borra la cuenta Auth antigua.

Si el proyecto se actualiza a un plan que permita desplegar Cloud Functions, los triggers pueden sincronizar fichas automáticamente. `linkedUid` no equivale a `approvedUid`, y `normalizedDocument` no habilita lecturas públicas. Un ID `document_<documento>` representa una ficha de planilla, nunca un UID de cuenta.

## Inscripción y aprobación de equipos

```mermaid
flowchart TD
  A[Seleccionar torneo público] --> B[Capturar datos del equipo]
  B --> C[Correo del club, clubes oficiales y entrenador]
  C --> D[Capturar jugadores sin exigir correo]
  D --> E[Validar documentos, género, dorsales y conflictos]
  E --> F{¿Validación correcta?}
  F -- No --> E
  F -- Sí --> G[Crear registration con estado pending]
  G --> H[Administrador revisa solicitud]
  H --> I{Decisión}
  I -- Rechazar --> J[Guardar motivo y permitir reenvío]
  I -- Aprobar --> K[Crear equipo y plantilla]
  K --> L[Crear o sincronizar public_teams sanitizado]
  L --> M[Incluir datos deportivos en vistas públicas]
```

## Creación de torneo y fase 1

```mermaid
flowchart TD
  A[Administrador crea torneo] --> B{Formato}
  B -- Todos contra todos --> C[Guardar phaseOneRounds]
  B -- Por grupos --> D[Definir groupCount]
  D --> E[Definir advancingPositions]
  E --> F[Guardar configuración de fase 1]
  C --> G[Esperar cierre de inscripciones]
  F --> G
  G --> H[Administrador ejecuta asignación]
  H --> I[Tomar equipos aprobados]
  I --> J[Mezclar aleatoriamente]
  J --> K[Asignar phaseOneGroup]
  K --> L[Generar partidos entre equipos del mismo grupo]
  L --> M[Actualizar tabla de posiciones]
  M --> N[Administrador crea manualmente cruces de fase 2]
```

## Partido en vivo

```mermaid
flowchart TD
  A[Partido programado] --> B[Oficial autorizado abre planilla]
  B --> C[Iniciar período y cronómetro]
  C --> D[Registrar goles, tarjetas y tiempos]
  D --> E[Actualizar marcador y cronología]
  E --> F{¿Finalizó el partido?}
  F -- No --> C
  F -- Sí --> G[Guardar resultado definitivo]
  G --> H[Actualizar tabla y goleadores]
  H --> I{¿Planilla aprobada?}
  I -- Sí --> J[Bloquear cambios]
  I -- No --> K[Mantener editable para rol autorizado]
```
