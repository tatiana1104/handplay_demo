# Manual de usuario de Handplay

Este manual describe las funciones disponibles en la aplicación y está dirigido a jugadores, entrenadores, árbitros, clubes y administradores de liga. La navegación y las acciones visibles dependen de los roles asignados a cada cuenta.

## 1. Acceso a la aplicación

### Crear una cuenta

1. En la pantalla de inicio, selecciona **Iniciar sesión** y luego la opción para crear una cuenta.
2. Selecciona **Jugador** o **Club**, según corresponda.
3. Completa los campos solicitados y crea una contraseña.
4. Inicia sesión con el correo y la contraseña registrados.

El registro de club utiliza el correo oficial del club que ya debe estar en el catálogo de la liga. Los roles de entrenador, árbitro y administrador son gestionados por la liga; no selecciones un rol distinto para intentar obtener esos permisos.

### Cuentas con varios roles

Una misma cuenta puede tener más de un rol. El perfil reúne las fichas disponibles para esos roles y la aplicación muestra las opciones de navegación que correspondan. Tener un rol no concede automáticamente los permisos de otro: las acciones administrativas requieren la autorización correspondiente.

## 2. Navegación

La barra inferior cambia según la sesión y los roles:

| Tipo de acceso | Secciones principales |
| --- | --- |
| Visitante | **Home**, **Calendario**, **Iniciar sesión** |
| Cuenta sin rol administrativo | **Home**, **Calendario**, **Perfil** |
| Cuenta de club | Secciones anteriores y **Planillas** |
| Administrador de liga | **Home**, **Árbitros**, **Clubes** y **Perfil** |
| Administrador de liga y club | También puede acceder a **Planillas** |

El administrador puede abrir calendarios y partidos desde las vistas de torneos, aunque su barra inferior priorice las herramientas administrativas.

## 3. Consultar torneos e inscribir un equipo

1. Desde **Home**, abre el torneo que quieres consultar.
2. Revisa sus datos, estado, fechas y la información de jornadas y partidos.
3. Si la inscripción pública está habilitada y el plazo no ha vencido, abre la opción de inscripción.
4. Completa los datos del equipo, club o clubes participantes, categoría, color de uniforme y datos de contacto.
5. Ingresa los datos del entrenador y agrega los jugadores solicitados. Revisa los documentos antes de enviar.
6. Envía la solicitud. La inscripción queda pendiente hasta que la liga la revise.

La liga puede aprobarla, rechazarla o solicitar correcciones. Si se solicitan cambios, revisa el motivo, edita la inscripción y vuelve a enviarla. Una inscripción aprobada puede consultarse desde las vistas de equipos del torneo; las cuentas de club también tienen acceso a **Planillas**.

Si un documento no encuentra una ficha, confirma que esté escrito correctamente. En Firebase Spark la vinculación de una ficha de jugador con una cuenta se completa manualmente por un administrador (ver la sección 7).

## 4. Perfil

Abre **Perfil** para consultar la información asociada a la cuenta. Si tienes varios roles, se muestran las secciones de perfil disponibles, por ejemplo:

- Información de cuenta: nombre, documento, correo y teléfono.
- Ficha de jugador: camiseta, posición y equipo, cuando esos datos estén registrados.
- Ficha de entrenador: equipo o club vinculado.
- Ficha de árbitro: acreditaciones registradas.
- Información del club, si la cuenta tiene ese rol.

Usa **Editar perfil** para actualizar los datos que la cuenta tiene permitido modificar y **Cambiar contraseña** para actualizar la contraseña. Si el perfil aparece incompleto, selecciona **Completar** y llena la información pendiente.

## 5. Clubes y planillas

### Cuenta de club

Las cuentas de club pueden abrir **Planillas** para consultar las planillas asociadas con el club. Si no aparece la información esperada, confirma que estás usando la cuenta vinculada al club y solicita a la liga que revise el vínculo.

### Administración de clubes

Los administradores de liga abren **Clubes** para consultar el catálogo, ver los equipos, jugadores y entrenadores asociados, y crear o editar registros de clubes. Al editar personal, se puede buscar por número de documento; revisa el nombre y el correo mostrados antes de guardar. La pantalla de edición permite desplazarse para que el teclado no cubra los campos.

### Directorio de jugadores

Desde **Perfil**, el administrador de liga puede abrir **Directorio de jugadores**. La lista reúne cuentas, fichas de liga e inscripciones de equipos (incluidas las que aún están pendientes de aprobación), permite buscar por nombre, documento, correo o equipo y abrir el detalle de cada jugador. En la ficha se muestran los datos disponibles y las inscripciones o planillas relacionadas. La información que aparece depende de los registros existentes; los datos no registrados no se pueden completar desde esta consulta.

## 6. Árbitros, calendario y partidos

### Árbitros

Los administradores abren **Árbitros** para consultar y gestionar los perfiles arbitrales. Al crear o actualizar un árbitro, revisa el documento, nombre, correo, teléfono y acreditación antes de guardar. Las acreditaciones y el rol de árbitro deben ser administrados por la liga.

### Calendario

Abre **Calendario** para consultar partidos programados. Puedes filtrar la vista por torneo cuando el filtro esté disponible y abrir el partido para consultar sus detalles.

### Partido en vivo

Los oficiales autorizados para el partido pueden abrir **Partido en vivo** y registrar las acciones disponibles, como goles, períodos, tiempos muertos y resultado. Al terminar, revisa el marcador y confirma la finalización o aprobación de la planilla cuando la aplicación lo solicite. No compartas tu sesión con otra persona para que registre acciones en tu nombre.

La fecha, el lugar y los árbitros de un partido se gestionan desde la edición del partido por los usuarios autorizados; los partidos creados automáticamente también se deben seleccionar desde el torneo correspondiente.

## 7. Vincular una ficha de jugador a una cuenta en Firebase Spark

En la configuración actual del proyecto no se ejecuta la sincronización automática mediante Cloud Functions. Si un jugador creó una cuenta y su ficha ya existe en una planilla, un administrador de liga debe completar la vinculación:

1. El jugador crea e inicia sesión en su cuenta usando su documento real.
2. El administrador abre **Árbitros** y utiliza la herramienta administrativa **Vincular fichas de liga**.
3. Busca el documento y revisa cuidadosamente las cuentas y fichas encontradas.
4. Selecciona como destino la cuenta real del jugador. Marca como fuentes únicamente las cuentas temporales o fichas de planilla que se hayan verificado.
5. Confirma la operación y verifica el perfil del jugador y sus inscripciones.

La coincidencia del documento por sí sola no concede roles. La herramienta conserva los registros fuente y no copia roles ni correos desde otras cuentas. Las cuentas antiguas no se eliminan de Firebase Authentication; las cuentas marcadas como fusionadas quedan bloqueadas para iniciar sesión desde la aplicación. No selecciones una ficha aprobada para otra cuenta. Si el documento corresponde a más de una persona o no puedes confirmar cuál es la cuenta correcta, detén la operación y pide revisión antes de fusionar.

## 8. Imágenes y disponibilidad del servicio

El proyecto utiliza Firebase. Firebase Storage no está disponible en el plan gratuito Spark de este proyecto, por lo que la carga de imágenes que dependa de ese servicio no está habilitada actualmente. No se ha migrado la aplicación a otro proveedor de almacenamiento. No introduzcas documentos de identidad u otra información privada en servicios externos para intentar subir imágenes.

Las funciones que consultan o guardan datos requieren conexión y permisos válidos. Si aparece un error, vuelve a intentarlo más tarde; si persiste, informa a la liga indicando la pantalla y el mensaje de error, sin compartir tu contraseña.

## 9. Buenas prácticas

- Protege tu contraseña y cierra sesión en dispositivos compartidos.
- Verifica documentos, nombres, clubes y datos del partido antes de guardar.
- No crees una segunda cuenta para resolver un problema de acceso sin consultar primero a la liga.
- No pidas ni compartas roles administrativos para realizar una tarea.
- Reporta datos duplicados o vinculaciones incorrectas a un administrador antes de modificar registros.
