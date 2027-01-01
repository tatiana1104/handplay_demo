# Changelog

Registro de cambios del proyecto **handplay**. Este documento resume la evolución funcional a partir del historial de commits del repositorio.

## [Unreleased]

### Interfaz

- La búsqueda de usuario por documento en el formulario de árbitro ahora se ejecuta desde la lupa dentro del campo.

### Vinculación de personas de planilla con cuentas

- Se documentó que `profile_directory/document_<documento>` es una ficha válida de planilla incluso cuando la persona todavía no tiene cuenta; no debe tratarse como una cuenta Auth ni eliminarse por ese ID.
- En el plan Spark, el registro y el inicio de sesión no llaman a Cloud Functions. La administración puede buscar por documento y seleccionar manualmente la cuenta destino y las fuentes de datos.
- La unificación manual combina los campos del perfil y las inscripciones, mantiene el correo y los roles de la cuenta destino, marca las cuentas antiguas con `mergedIntoUid`/`mergedAt` y las fichas con `linkedUid`/`linkedAt`, sin borrar los registros originales ni las cuentas Auth.
- No se trasladan roles desde las fuentes ni se modifican aprobaciones `approvedUid`; una ficha aprobada para otra cuenta no se puede reasignar desde esta herramienta.
- Si se despliegan Cloud Functions en un proyecto compatible con ese servicio, los triggers pueden realizar sincronización automática además del flujo manual.
- La normalización admite diferencias de espacios, puntuación y mayúsculas; documentos contradictorios no se vinculan. La importación de datos no otorga roles: el permiso de cada rol sigue sujeto a aprobación administrativa.
- `normalizedDocument` se usa como índice técnico interno y no modifica las reglas de privacidad de `users` ni `profile_directory`.

### Inscripciones y perfiles

- Se habilitó la inscripción pública y para entrenadores.
- Se agregaron datos de equipos, escudos, jugadores, posiciones, género, clubes y números de camiseta.
- Se configuraron límites de jugadores y validación de números de camiseta entre 1 y 99.
- Al agregar jugadores a la inscripción de un equipo, el club del jugador ahora se toma de la misma lista de clubes asociados del equipo para mantener consistencia entre la inscripción y la plantilla.
- Se agregó la consulta y reutilización de perfiles existentes durante la inscripción.
- Se permitió registrar jugadores sin perfil previo y crear perfiles buscables para entrenadores y jugadores.
- Se normalizaron los números de documento y se impidieron duplicados entre jugadores de una misma planilla.
- El entrenador puede participar o no como jugador: cuando participa conserva los roles `entrenador` y `jugador`, sin obligar a que todos los entrenadores sean jugadores.
- Se agregaron validaciones y reglas de Firestore para perfiles creados mediante inscripción pública.
- Se implementó el enlace de primer acceso para entrenadores nuevos: se crea la cuenta de Firebase Auth con una contraseña temporal aleatoria y se envía un enlace para establecer una contraseña propia; si la cuenta ya existe, se envía recuperación.

### Torneos

- Se implementó la creación, edición, eliminación y consulta pública de torneos.
- Se agregaron categorías, ramas, formatos, fechas de inicio y finalización opcional.
- Se incorporaron fechas límite de inscripción, filtros de estado y ordenamiento.
- El estado del torneo distingue `Por iniciar`, `En curso` y `Finalizado`, considerando la fecha de inicio y la finalización administrativa.
- Se agregaron equipos aprobados, conteos, detalle responsive y acciones administrativas.
- Las tablas de goleadores se muestran según la rama: masculino muestra goleador, femenino muestra goleadora y mixto muestra ambas.

### Solicitudes y equipos

- Se creó el flujo de solicitudes pendientes, aprobación, rechazo, historial y reenvío de inscripciones.
- Se agregó edición de solicitudes rechazadas y visualización de motivos.
- Se construyen equipos a partir de inscripciones aprobadas y se muestran sus detalles y plantillas.
- Se agregaron advertencias para posibles equipos duplicados y conflictos de datos.

### Usuarios, roles y árbitros

- Se agregó al perfil del administrador un directorio de jugadores con búsqueda y ficha detallada, unificando cuentas, fichas de liga e inscripciones de equipos.
- Se implementó autenticación con Firebase y arquitectura por capas alrededor de `AuthBloc`.
- Se agregaron perfiles multirol para administradores, entrenadores, jugadores y árbitros.
- Se sincronizan roles y perfiles entre Firebase Auth y Firestore.
- Se agregaron perfiles de árbitros, niveles de acreditación, certificaciones y edición administrativa.
- La búsqueda de árbitros revisa perfiles de usuarios y directorio, incluyendo jugadores registrados.
- Se deduplican árbitros y oficiales cuando existen varios documentos para la misma persona.
- Se impiden conflictos de interés entre jugadores, árbitros y oficiales del mismo partido.

### Calendario y partidos

- Se implementó la creación y edición administrativa de partidos.
- Se agregó calendario global y calendario por torneo con nombres de equipos, uniformes, sedes, fechas y estados.
- Se asignaron árbitros, anotadores y cronometradores con validación de roles.
- Se implementó el detalle de partido y la planilla digital para roles autorizados.
- Se agregó partido en vivo con períodos, prórroga, cronómetro, goles, tarjetas, suspensiones, tiempos muertos y cronología.
- Se agregó finalización definitiva del partido y persistencia del resultado.
- Se implementó el bloqueo de planillas aprobadas: se registra quién y cuándo aprobó, se bloquean cambios posteriores en la interfaz y se refuerza la restricción con reglas de Firestore.

### Estadísticas

- Se creó la tabla de posiciones con PJ, PG, PE, PP, GF, GC, DG y puntos.
- Se reconstruyó el cálculo de posiciones desde inscripciones y partidos finalizados para evitar datos transitorios en cero.
- Se extrajo el cálculo reutilizable de estadísticas por equipo y tabla de posiciones.
- Se agregaron tablas completas de posiciones y destacados de goleadores y valla menos vencida.
- Se agregaron filtros de goleadores por rama masculina y femenina.
- El género de cada jugador es obligatorio durante la inscripción para clasificar correctamente las tablas de goleadores y goleadoras.

### Navegación, interfaz y arquitectura

- Se adoptó Clean Architecture con organización Feature-First.
- Se separaron repositorios, modelos, widgets y utilidades de equipos, partidos, torneos, árbitros y autenticación.
- Se centralizó la navegación con `go_router` y se estabilizó la navegación pública y autenticada.
- Se agregaron navegación inferior persistente, banners por rol y pantallas responsive.
- Se unificaron tema, colores, estados, filtros, botones y tarjetas de la aplicación.
- Se corrigieron problemas de splash, overflow, formularios, navegación y persistencia de perfiles.
- Se refactorizaron widgets repetidos de cabeceras y tarjetas de acción hacia `lib/shared/widgets`, reduciendo la longitud de pantallas complejas y unificando el estilo visual.
- Se continuó el refactor de fichas y secciones con tarjetas de resumen compartidas, reduciendo duplicación en el detalle de clubes y manteniendo una misma estructura visual en todo el flujo de equipos.
- Se ajustó la vista de detalle de clubes del administrador de liga para mostrar equipos y jugadores sin desaparecer durante la carga, usando comparación más tolerante entre nombres de clubes.
- Se compactó la interfaz de posiciones y destacados para pantallas pequeñas con `SafeArea`, truncado y reducción de márgenes.

### Reglas de Firebase y validaciones

- Se desplegaron las reglas de Firestore del proyecto `handplaydemo` con la validación actualizada de `clubEmail`.
- Se exigió que el torneo tenga `publicRegistration: true` antes de permitir la inscripción pública.
- Se eliminó la dependencia de `coachEmail` en la validación de creación de registros.
- Se documentó el flujo de publicación de reglas tras cualquier cambio en `firestore.rules`.

### Estadísticas aprobadas

- Se restringió la tabla de posiciones, goleadores, goleadoras y valla menos vencida a registros y planillas aprobadas.
- Se eliminó la generación de estadísticas a partir de datos pendientes o no validados.
- Se mantiene la fuente de verdad en `registrations` y `matches` con `lineupStatus`/`status` aprobados.

## Historial por etapas

- **Sprint 1:** configuración inicial, autenticación, Firebase, arquitectura base y navegación.
- **Sprint 2:** torneos, inscripción de equipos, jugadores, solicitudes y aprobación de equipos.
- **Sprint 3:** árbitros, acreditaciones, calendario, oficiales y creación de partidos.
- **Sprint 4:** partido en vivo, planilla digital, eventos, cronología, estadísticas y bloqueo de planillas aprobadas.
- **Sprint 5:** perfiles multirol, estadísticas reutilizables, deduplicación y mejoras de navegación/documentación.
- **Sprint 6 en preparación:** automatización de calendario, notificaciones y asistente con IA.

## Cambios recientes

- La edición de clubes pasó de modal a pantalla scrollable para evitar overflow con teclado; la búsqueda de personal acepta `displayName`, `nombre`, `name` y `fullName`; el detalle muestra nombre, documento y correo.
- La edición de partidos reconoce `homeTeamId`/`awayTeamId` de partidos generados y conserva jornada, ronda y fase ida/vuelta.

- Corregido un argumento posicional duplicado en `ClubModel.fromDocument` que impedía compilar la aplicación.

- El formato todos contra todos genera ahora jornada 1 de ida y jornada 2 de vuelta, invirtiendo local y visitante; para tres equipos respeta A-B, B-C, C-A y luego B-A, C-B, A-C.

- Los clubes ahora permiten asignar entrenador y asistente mediante búsqueda por número de documento, guardando nombre, documento y correo en `clubs`; el detalle del club muestra ambos perfiles.

- La entidad `clubs` ahora almacena el correo oficial y la vista de detalle muestra ese correo junto con el estado de equipos y jugadores. y lo utiliza para crear o actualizar el usuario de club en Firestore; se actualizaron formulario, repositorio y reglas.

- La inscripción crea un perfil de club en Firestore, las ediciones sincronizan `users` y `profile_directory`, la ficha del entrenador muestra club asociado recuperándolo por documento cuando es necesario, los clubes admiten asistentes y se eliminaron experiencia y especialidad.

## Documentación

- Se agregó `docs/cancha-todas-las-vistas.html` como referencia visual con las vistas de cancha en temas claro y oscuro.

- Se amplió nuevamente la documentación de los Sprints 1, 2, 3, 4, 5 y 6 con el detalle funcional del historial, evidencias, incidencias y decisiones. Cada commit de implementación deberá actualizar README, CHANGELOG, sprint correspondiente y diagramas afectados.

- Se ampliaron los documentos de Sprint 1 a Sprint 6 con alcance, flujo funcional, decisiones técnicas, seguridad, criterios de aceptación, evidencia y pendientes específicos de cada sprint.

- Se reorganizó `README.md`: la estructura de carpetas ahora documenta explícitamente Clean Architecture + Feature-First y el detalle de actividades de cada sprint quedó en su documento `docs/sprint-*.md` correspondiente.

- Se agregaron diagramas Mermaid de arquitectura, base de datos Firestore, flujos operativos y roles/permisos dentro de `docs/`. El README incluye enlaces a cada diagrama.

- Se documentaron los Sprints 2 a 6 en archivos independientes dentro de `docs/`, explicando actividades, implementación, resultados, evidencia técnica y validación. El README incluye el índice completo de documentación.

## Nuevas funciones

- Los torneos permiten configurar grupos de fase 1, posiciones clasificadas a fase 2 y jornadas de todos-contra-todos; tras cerrar inscripciones, el administrador puede asignar equipos aleatoriamente y generar los partidos. Los cruces de fase 2 se crean manualmente.

## Correcciones recientes

- Se alineó la regla de creación de inscripciones con el campo `clubEmail` que escribe la app; ya no exige `coachEmail`, porque ese correo pertenece al club.

- Se restauró el splash como ruta inicial de GoRouter, con una duración mínima de 2 segundos y espera de la sesión antes de continuar a Home o Perfil.

- Se corrigió la inscripción para identificar explícitamente el correo como correo del club (`clubEmail`) y mostrarlo dentro de `Datos del equipo`; ya no se usa ese correo para vincular o invitar la cuenta del entrenador.

- El registro de cuenta ahora solicita el número de documento y busca perfiles existentes en `profile_directory` y `users` para vincular sus datos al nuevo UID; esto permite asociar jugadores inscritos sin correo electrónico.

- Se eliminó el campo `Otro club asociado` de la inscripción para centralizar los clubes en el catálogo oficial y se hizo expansible el selector para evitar overflow horizontal en pantallas pequeñas.

- Se agregó el detalle interactivo de cada club, con sus equipos inscritos, jugadores y entrenadores, además de fichas resumidas para cada persona.

- Se corrigió definitivamente el error de Flutter `_dependents.isEmpty` al guardar clubes: el diálogo ahora es un widget Stateful aut��nomo que crea y libera su controlador dentro de su propio ciclo de vida, evitando dependencias activas al desmontar la ruta.

## Commits de referencia recientes

- `2e17049` — Enviar al entrenador un enlace para establecer su contraseña inicial.
- `0a17626` — Exigir género para cada jugador inscrito.
- `210b31d` — Permitir que el entrenador también se registre como jugador.
- `2de05fd` — Permitir la creación de perfiles durante la inscripción pública.
- `379dfc9` — Mostrar tablas de goleadores según la rama del torneo.
- `dea4470` — Evitar números de documento repetidos.
- `916091f` — Bloquear planillas aprobadas.
- `fa3946c` — Soportar entrenadores que también juegan.
- `fe2cb2f` — Crear usuarios buscables desde las inscripciones.
- `209e507` — Actualizar la arquitectura documentada.
- `1324ed3` — Deduplicar árbitros y oficiales.
- `697fa31` — Incorporar cálculo de estadísticas por equipo.
- `3d1c146` — Reconstruir tabla de posiciones desde partidos finalizados.
- `0079d86` — Refactorizar el detalle del torneo y estabilizar estadísticas.

> Para consultar el detalle completo y cronológico de cada cambio, usar `git log --oneline` del repositorio.

## Convenciones

- Los cambios nuevos se agregan bajo `Unreleased`.
- Cada entrada debe describir el comportamiento visible o la corrección realizada.
- Los cambios de seguridad y reglas de Firestore deben documentarse junto con su impacto funcional.
- El README debe mantenerse actualizado cuando se incorpora una funcionalidad relevante.

[Keep a Changelog](https://keepachangelog.com/es-ES/1.1.0/) · [Versionado semántico](https://semver.org/lang/es/)
