# handplay


Aplicación móvil para la gestión de torneos de balonmano de la **Liga de
Balonmano del Caquetá**: creación de torneos, inscripción y aprobación de
equipos, calendario y arbitraje, partido en vivo, y estadísticas.

> 📄 Documento de producto completo (PRD, RF-01–RF-25, RN-01–RN-06,
> casos de uso UC-01–UC-11): `Cancha-Documento-Consolidado.docx`.
> Planificación técnica y backlog: `Seguimiento_de_item.docx`.
> Registro histórico de cambios: `CHANGELOG.md`.
> Historial de versiones Mayor.Menor.Parche y fechas: [`docs/versiones.md`](docs/versiones.md).

La aplicación admite cuentas con varios roles. Las pantallas y reglas aplican permisos de acuerdo con la combinación de roles y los custom claims de Firebase Auth; las reglas de Firestore son la autorización final y no se sustituyen por controles de interfaz.

---

## Stack tecnológico

| Capa | Tecnología |
| --- | --- |
| App | Flutter / Dart |
| Backend | Firebase (Auth, Firestore, Storage, Cloud Functions, FCM) |
| Asistente IA | Gemini API (vía Cloud Function segura) |
| Estado | `flutter_bloc` |
| Navegación | `go_router` |
| Inyección de dependencias | `get_it` |
| Manejo de errores funcional | `dartz` (`Either<Failure, T>`) |

## Arquitectura actual

La aplicación usa **Clean Architecture + Feature-First**, con Firebase como backend y un flujo de autenticación centralizado en `AuthBloc`. La navegación está controlada por `go_router`, que escucha los cambios del bloc y resuelve splash, inicio público, autenticación y perfil sin depender de temporizadores.

Cada feature mantiene sus responsabilidades separadas:

- `data/`: Firebase Auth/Firestore, datasources, modelos y repositorios.
- `domain/`: entidades, contratos y casos de uso.
- `presentation/`: BLoCs, pantallas y widgets de cada flujo.
- `core/`: rutas, constantes, tema, errores e inyección con `get_it`.
- `shared/`: componentes transversales, especialmente el banner inferior persistente.

El documento `users/{uid}` es la fuente de datos del perfil multirol; conserva `roles`, `rol`, correo y datos específicos de jugador, entrenador o árbitro. Calendario y partidos consumen sus repositorios y resuelven los nombres de equipos a partir de las inscripciones. En partido en vivo, la planilla digital se renderiza únicamente para roles de árbitro.

### Flujo de arranque y sesión

1. `main.dart` inicializa Firebase y registra dependencias sin bloquear el primer frame por el permiso de notificaciones; GoRouter abre primero el splash.
2. `AuthBloc` escucha `authStateChanges` como única fuente de verdad.
3. `GoRouter` permanece en splash solo mientras el estado es inicial/loading; después redirige a Home público o Perfil.
4. El splash permanece visible al menos 2 segundos y, si la sesión tarda más en resolverse, espera ese resultado antes de continuar.

### Datos y permisos de Firestore

- `users/{uid}` y `profile_directory/{profileId}` contienen información privada; su lectura se limita al propietario y a administración. El directorio no es una búsqueda pública por documento.
- Las planillas pueden crear fichas de personas que todavía no tienen cuenta en `profile_directory/document_<documento>`. Son fichas válidas de plantilla, no cuentas de Firebase Auth, y deben conservarse.
- En el plan gratuito Spark, el registro y el inicio de sesión no dependen de Cloud Functions. Desde la sección administrativa de árbitros se puede buscar por documento y unificar manualmente cuentas duplicadas y fichas de jugador con la cuenta elegida.
- La unificación manual requiere permisos administrativos de Firestore, combina inscripciones y datos deportivos sin copiar correo o roles de otras cuentas, conserva las fuentes marcadas como migradas y no elimina cuentas de Firebase Authentication. El acceso a la app con una cuenta ya migrada se bloquea. Si se despliegan los triggers de Cloud Functions en un proyecto compatible, también se puede automatizar la sincronización de fichas.
- La coincidencia normaliza espacios, puntuación y mayúsculas, y valida todos los campos de documento presentes. Un documento contradictorio no se enlaza. La sincronización automática importa datos de planilla, pero no concede roles de acceso: estos requieren el flujo de aprobación administrativa por documento.
- `normalizedDocument` es una clave técnica para acelerar la coincidencia del backend; no reemplaza los campos de documento originales ni habilita búsquedas desde clientes. No se debe conceder lectura global de `users` o `profile_directory`.
- El registro permite crear cuentas independientes de jugador o club. Para una cuenta de club, el primer dato solicitado es el correo oficial definido por la liga; el nombre del club y su representante se cargan del catálogo y los gestiona el administrador. El perfil recibe el rol `club`, sin permisos administrativos.
- Si no existe un club del administrador de liga con ese correo, el registro de club no continúa. Una coincidencia única enlaza los datos existentes al perfil sin duplicar ni modificar el catálogo.
- El perfil de club muestra en vivo los datos oficiales y un resumen de sus planillas por torneo. Desde «Ver planillas» puede consultar el detalle y editar/re-enviar las pendientes o rechazadas.
- Las solicitudes de `tournaments/{tournamentId}/registrations/{registrationId}` son visibles para la administración del torneo, el entrenador vinculado y el usuario autenticado de su club oficial. El club solo puede editar planillas pendientes o rechazadas y debe reenviarlas como pendientes.
- `public_teams` es una proyección separada para las vistas públicas. Incluye el nombre del entrenador/director técnico, pero excluye documentos y datos de contacto personales.
- El detalle de clubes lee `public_teams` por la ruta de cada torneo y no depende de una consulta `collectionGroup`; si falla esa carga, la información propia del club permanece visible.
- La vista de jornadas permite cambiar de fase y fecha, con estadísticas del día y tarjetas de partidos con marcador, sede y estado.
- El calendario global reutiliza las tarjetas de partido, agrupa por torneo y fecha, y permite filtrar para mostrar un torneo o todos; no muestra estadísticas de jornada.
- La vista de jornadas de un torneo agrupa los partidos de la misma fecha aunque pertenezcan a rondas distintas y muestra el número de encuentros de cada día.
- La creación de partidos requiere permisos administrativos del torneo. Los oficiales asignados solo pueden actualizar los campos de operación del partido permitidos por las reglas.
- La generación de fase 1 no reemplaza partidos ya existentes: bloquea regeneraciones para conservar programación, arbitraje y resultados.
- Los playoffs avanzan por confirmación administrativa solo con resultados finalizados y planillas aprobadas; se generan semifinales 1.º vs. 4.º y 2.º vs. 3.º, y luego final y tercer puesto.

Para validar cambios de reglas antes de desplegarlos, inicia el emulador:

```powershell
firebase emulators:exec --only firestore --project demo-handplay "echo Firestore rules loaded"
```

Después de validar, el despliegue explícito de reglas al proyecto configurado es:

```powershell
firebase deploy --only firestore:rules --project handplaydemo
```

Las consultas globales de planillas del club requieren también el índice de grupo `registrations.clubEmail`:

```powershell
firebase deploy --only firestore:indexes --project handplaydemo
```

Espera a que el índice figure como habilitado en Firebase Console antes de volver a probar la pantalla.

### Estructura de carpetas

Clean Architecture + Feature-First:

```
lib/
├── core/                 # Transversal a toda la app
│   ├── constants/        # Constantes de negocio (RF/RN), colecciones Firestore
│   ├── theme/             # Colores y tipografías de marca
│   ├── routing/          # go_router
│   ├── errors/            # Failure / Exception
│   └── di/                 # Service locator (get_it)
├── features/
│   ├── auth/              # Login, registro, recuperar contraseña (RF-24, RF-25)
│   ├── matches/            # Calendario, oficiales, partido en vivo (RF-09–RF-17)
│   ├── referees/           # Arbitros
│   ├── teams/              # Inscripción y planilla de equipos (RF-05–RF-08)
│   ├── tournaments/       # Torneos (RF-01–RF-03)
│   ├── statistics/         # Posiciones, goleadores, valla menos vencida (RF-18–RF-20)
│   ├── notifications/      # Push (RF-27)
│   └── ai_assistant/       # Resumen de partido con Gemini (RF-26)
└── shared/                 # Widgets y servicios reutilizables entre features
```

Cada feature sigue tres capas internas:

```text
lib/features/<feature>/
├── data/
│   ├── datasources/       # Firebase, APIs y fuentes externas
│   ├── models/            # DTOs y serialización
│   └── repositories/      # Implementaciones de contratos
├── domain/
│   ├── entities/          # Modelos de negocio independientes de Flutter
│   ├── repositories/      # Contratos del dominio
│   └── usecases/          # Reglas y casos de uso
└── presentation/
    ├── bloc/              # Estado, eventos y estados
    ├── screens/           # Pantallas de la feature
    └── widgets/           # Componentes específicos
```

Las dependencias apuntan hacia el dominio: `presentation` consume casos de uso, `data` implementa contratos de `domain` y `core/shared` contiene capacidades transversales. Esta separación evita concentrar lógica de negocio en las pantallas y facilita probar cada feature.

## Reglas de negocio implementadas en el dominio

| Regla | Descripción | Tratamiento |
| --- | --- | --- |
| RN-01 / RN-02 | Conflicto de interés jugador/árbitro | Bloqueo duro, sin excepción, en los 4 roles oficiales |
| RN-05 | Color de uniforme único por categoría/torneo | Bloqueo al guardar inscripción |
| RN-06 | Cuota mínima de género en categoría Mixto | Valor de referencia 2/7 — **pendiente de confirmación oficial de la Liga** |

## Documentación

El detalle de cada sprint se mantiene en su documento correspondiente para evitar duplicación y conservar una documentación completa:

- [`docs/manual-usuario.md`](docs/manual-usuario.md) — guía práctica de acceso, perfiles, torneos, clubes, partidos y vinculación manual de fichas.
- [`docs/sprint-1-configuracion.md`](docs/sprint-1-configuracion.md) — configuración inicial, Firebase, autenticación y arquitectura.
- [`docs/sprint-2-torneos-inscripciones.md`](docs/sprint-2-torneos-inscripciones.md) — torneos, inscripciones, perfiles y aprobaciones.
- [`docs/sprint-3-arbitros-calendario.md`](docs/sprint-3-arbitros-calendario.md) — árbitros, oficiales, calendario y partidos.
- [`docs/sprint-4-partido-estadisticas.md`](docs/sprint-4-partido-estadisticas.md) — partido en vivo, planilla y estadísticas.
- [`docs/sprint-5-perfiles-navegacion.md`](docs/sprint-5-perfiles-navegacion.md) — perfiles multirol, clubes y navegación.
- [`docs/sprint-6-fases-torneo.md`](docs/sprint-6-fases-torneo.md) — grupos, clasificados y jornadas de fase 1.

Los documentos explican el objetivo, las actividades, la implementación, el resultado y la validación de cada sprint. El README conserva únicamente este índice y la información general del proyecto.

### Diagramas técnicos

- [`docs/diagrama-arquitectura.md`](docs/diagrama-arquitectura.md) — arquitectura por capas, features y flujo de datos.
- [`docs/diagrama-base-datos.md`](docs/diagrama-base-datos.md) — modelo lógico de Firestore y relaciones principales.
- [`docs/diagramas-flujos.md`](docs/diagramas-flujos.md) — autenticación, inscripción, fases y partido en vivo.
- [`docs/diagrama-roles-permisos.md`](docs/diagrama-roles-permisos.md) — roles, capacidades y matriz de autorización.
- [`docs/versiones.md`](docs/versiones.md) — versiones Mayor.Menor.Parche, fechas de release y convención de build.

Los diagramas están escritos en Mermaid dentro de Markdown para que se rendericen en GitHub y otros visores compatibles.

- [`docs/cancha-todas-las-vistas.html`](docs/cancha-todas-las-vistas.html) — referencia visual de las vistas de cancha en tema claro y oscuro.

## Puesta en marcha local

```bash
git clone https://github.com/tatiana1104/handplay
cd handplay
flutter pub get
flutterfire configure   # genera lib/firebase_options.dart
firebase emulators:exec --only firestore --project demo-handplay "echo Firestore rules loaded"
# Despliega solo después de validar las reglas:
firebase deploy --only firestore:rules --project handplaydemo
flutter run
```

`main.dart` inicializa Firebase con `DefaultFirebaseOptions`; después de ejecutar `flutterfire configure`, verifica que `lib/firebase_options.dart` esté generado para la plataforma objetivo. No es necesario descomentar código adicional en `main.dart`.


### Regla de actualización documental

Después de cada commit funcional se deben revisar y actualizar, cuando aplique, `README.md`, `CHANGELOG.md`, el documento del sprint correspondiente y los diagramas afectados (`docs/diagrama-*.md` o `docs/diagramas-*.md`). Así la documentación, los flujos y el modelo de datos permanecen alineados con el código.

La edición de clubes usa una pantalla desplazable para evitar overflow con el teclado, permite recuperar nombre y correo del personal por documento y muestra esa información en el detalle. El formulario de inscripción separa el correo del entrenador (`coachEmail`) del correo del club (`clubEmail`); los perfiles privados no se consultan públicamente.

Los partidos generados conservan su fase y jornada al abrir el editor. La fase 1 se distribuye en jornadas de todos contra todos, con ida y vuelta; la regeneración se rechaza si ya hay partidos existentes. Los cruces de fase 2 siguen siendo manuales.

La entidad `clubs` guarda `email` como correo oficial, `coachDocument`/`coachEmail` para su entrenador y `assistantDocument`/`assistantEmail` para su asistente. El administrador de liga puede asignar esos datos y el detalle del club los muestra junto al resumen, incluso cuando todavía no tiene equipos. Los perfiles de personas se gestionan de forma privada; la aplicación no debe abrir lectura pública de `users` ni `profile_directory` para facilitar búsquedas.

## Convenciones

- **Ramas:** `feature/RF-XX-descripcion`, `fix/RN-XX-descripcion`.
- **Commits:** `[RF-XX|RN-XX] verbo en infinitivo + qué cambia`, para
  trazar cada cambio a un requerimiento del PRD.
- **Diseño:** mockup HTML consolidado (`cancha-todas-las-vistas.html`),
  20 pantallas, tema claro/oscuro.
- **Comentarios de código:** todo el código nuevo (y el ya existente,
  a medida que se toca) lleva comentarios **en español** explicando
  qué hace cada parte y, cuando aplica, a qué RF/RN del PRD responde.
  El objetivo es que cualquiera pueda entender el "por qué" de una
  decisión sin tener que preguntar, no solo el "qué" del código.
