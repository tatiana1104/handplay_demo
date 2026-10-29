# Sprint 6 — Fases de torneo y automatización inicial

## Objetivo
Configurar torneos por grupos, definir clasificados y permitir que administración genere la fase 1 cuando las inscripciones estén cerradas.

## Actividades realizadas

### 1. Configuración de grupos
**Qué se realizó:** Al crear un torneo por grupos se puede indicar cuántos grupos tendrá la fase 1.

**Cómo se realizó:** El formulario guarda `groupCount` en el modelo del torneo y valida que existan al menos dos grupos.

### 2. Posiciones clasificadas
**Qué se realizó:** Se pueden definir las posiciones que pasan a la fase 2, por ejemplo primero y segundo de cada grupo.

**Cómo se realizó:** El administrador escribe posiciones separadas por coma; el sistema las normaliza, elimina duplicados y las ordena en `advancingPositions`.

### 3. Sorteo de grupos
**Qué se realizó:** Al cerrar la inscripción, el administrador puede distribuir aleatoriamente los equipos entre los grupos.

**Cómo se realizó:** `TournamentPhaseService` obtiene las inscripciones aprobadas, mezcla la lista con una fuente aleatoria y asigna nombres de grupo de forma balanceada. El resultado se guarda en `phaseOneGroup`.

### 4. Jornadas de fase 1
**Qué se realizó:** Se generan las jornadas y partidos de fase 1 según el formato.

**Cómo se realizó:** Se usa un calendario circular que distribuye las parejas en jornadas, con una fecha libre por jornada cuando hay un número impar de equipos. Cada pareja juega ida y vuelta; en torneos por grupos solo se enfrentan equipos del mismo grupo. El número estimado de jornadas se guarda en `phaseOneRounds`.

### 5. Fase 2 manual
**Qué se realizó:** Se dejó la creación de cruces de fase 2 bajo control del administrador.

**Cómo se realizó:** La configuración solo registra posiciones clasificadas; no crea cruces automáticamente. Esto permite que el administrador decida los enfrentamientos según el reglamento.

### 6. Correcciones de compilación
**Qué se realizó:** Se corrigieron tipos numéricos y sintaxis del formulario de configuración.

**Cómo se realizó:** Se convirtió explícitamente el resultado de `clamp()` a `int`, se sustituyó una cascada inválida dentro del ternario por una función local y se movió `helperText` dentro de `InputDecoration`.

## Resultado
El administrador puede preparar la fase 1 de un torneo por grupos y conservar la información necesaria para mostrarla en la tabla de posiciones. La fase 2 queda lista para cruces manuales.

## Flujo funcional

```text
Crear torneo por grupos → definir grupos y posiciones clasificadas
→ cerrar inscripciones → administrador ejecuta asignación
→ grupos y jornadas de fase 1 → resultados alimentan tabla
→ administrador crea cruces de fase 2
```

## Reglas de distribución

- Solo se consideran inscripciones aprobadas.
- La mezcla aleatoria se ejecuta al solicitar la asignación, no al registrar cada equipo.
- Los equipos se reparten de forma balanceada y reciben identificadores como Grupo A, Grupo B, etc.
- En grupos, los emparejamientos se limitan a equipos del mismo grupo.
- Cada pareja se genera una vez en la ida y una vez con localía invertida en la vuelta.
- Si un grupo tiene un número impar de equipos, cada jornada incluye un descanso para uno de ellos.
- Cada grupo necesita al menos dos equipos; si no se cumple, la generación falla con un mensaje visible.
- Los lotes se escriben por bloques inferiores al máximo de escrituras de Firestore.
- La generación se identifica con `phaseOneGenerationId`; si ocurre un error, se eliminan únicamente los partidos y asignaciones parciales de esa generación.
- Una fase generada o con partidos existentes no se reemplaza automáticamente: se conservan fechas, sedes, árbitros y resultados.

## Criterios de aceptación

- El formulario exige al menos dos grupos cuando el formato es por grupos.
- Las posiciones clasificadas se guardan ordenadas y sin duplicados.
- La acción de fase 1 está disponible a administración cuando la inscripción está cerrada o desactivada, aunque no exista fecha límite.
- La fase 2 no genera cruces automáticamente: quedan bajo decisión administrativa.

## Evidencia técnica
- `lib/features/tournaments/domain/models/tournament_models.dart`
- `lib/features/tournaments/data/tournament_phase_service.dart`
- `lib/features/tournaments/presentation/screens/create_tournament_screen.dart`
- Commits relacionados: `3235a18`, `9dc3e9a`, `ae5c336`.

## Riesgos y pendientes
- Validar el cálculo de jornadas con el reglamento oficial de la Liga.
- Integrar la visualización de `phaseOneGroup` directamente en todos los componentes de tabla de posiciones.
- Para volver a sortear una fase ya generada hace falta un flujo explícito de reinicio con confirmación y autorización; el botón de generación no borra partidos existentes.

---

**Método de validación:** `git diff --check`, revisión de tipos Dart y verificación del flujo de cierre de inscripciones.

## Detalle funcional implementado

- El formulario de creación muestra grupos y posiciones clasificadas únicamente cuando el formato es `por_grupos`.
- `advancingPositions` se normaliza, ordena y guarda sin duplicados.
- La acción de asignar fase 1 se muestra a administración cuando la inscripción está cerrada o desactivada.
- Se consideran únicamente solicitudes con `status: approved`.
- Los equipos se mezclan aleatoriamente y se reparten de manera balanceada.
- Se guarda `phaseOneGroup` en cada inscripción para mostrar Grupo A, Grupo B, etc. en la tabla.
- Se calculan enfrentamientos sin repetir parejas y jornadas dentro del grupo correspondiente.
- Todos-contra-todos usa un grupo general con ida y vuelta y una jornada distinta por fecha; en grupos impares se genera un descanso por jornada.
- La fase 2 no crea cruces: el administrador conserva el control manual.
- Una segunda solicitud de generación no elimina ni reemplaza los partidos existentes.
- La generación parcial puede limpiarse mediante su identificador sin tocar datos de generaciones previas.

## Incidencias y soluciones

- Se corrigió el tipo de `clamp()` convirtiendo su resultado a `int`.
- Se reemplazó una cascada inválida dentro de un ternario por una función local con ordenamiento explícito.
- Se movió `helperText` dentro de `InputDecoration` para corregir la compilación.
- Se dejó documentada la necesidad de probar con `flutter analyze` cuando Flutter esté disponible.
