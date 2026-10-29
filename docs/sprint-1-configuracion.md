# Sprint 1 — Configuración paso a paso

## Actividades realizadas

- Se definió la estructura **Clean Architecture + Feature-First** con `core`, `features` y `shared`.
- Se configuraron Flutter, Firebase, FlutterFire, Firestore y las plataformas Android, iOS y Web.
- Se implementó autenticación con Firebase Auth, `AuthBloc`, login, registro, recuperación de contraseña y Google Sign-In.
- Se configuraron `go_router`, `get_it`, tema visual, rutas públicas y rutas protegidas por sesión y roles.
- Se agregaron reglas iniciales de Firestore y perfiles multirol en `users/{uid}`.
- Se creó el flujo de splash, home público, perfil y navegación inferior.

## Alcance del sprint

Este sprint estableció la base técnica y de seguridad sobre la que se construyeron las funcionalidades deportivas. Se priorizó que la aplicación pudiera iniciar, identificar al usuario, resolver su rol y dirigirlo a una ruta pública o protegida.

## Actividades realizadas

- Se definió la estructura **Clean Architecture + Feature-First** con `core`, `features` y `shared`.
- Se configuraron Flutter, Firebase, FlutterFire, Firestore y las plataformas Android, iOS y Web.
- Se implementó autenticación con Firebase Auth, `AuthBloc`, login, registro, recuperación de contraseña y Google Sign-In.
- Se configuraron `go_router`, `get_it`, tema visual, rutas públicas y rutas protegidas por sesión y roles.
- Se agregaron reglas iniciales de Firestore y perfiles multirol en `users/{uid}`.
- Se creó el flujo de splash, home público, perfil y navegación inferior.

## Decisiones técnicas

- `AuthBloc` es la fuente de verdad de la sesión; la navegación no depende de temporizadores.
- Firebase se inicializa antes de `runApp` usando `DefaultFirebaseOptions.currentPlatform`.
- Las dependencias se registran en `lib/core/di/injection_container.dart`.
- Las reglas sensibles se validan en Firestore y no únicamente en la interfaz.

## Resultado y validación

La base del proyecto quedó preparada para incorporar las features de torneos, equipos, calendario y partidos. La validación se realizó con `flutter pub get`, configuración de FlutterFire, despliegue de reglas y pruebas del flujo de arranque, autenticación, cierre de sesión y redirección por rol.

## Evidencia y pendientes

- Evidencia: `lib/main.dart`, `lib/core/`, `lib/features/auth/`, `firebase.json` y `firestore.rules`.
- Pendientes trasladados al siguiente sprint: gestión de torneos, clubes, equipos e inscripciones.

## Detalle funcional implementado

- Splash → Home público sin exigir autenticación.
- Login, registro, recuperación de contraseña y acceso con Google.
- Creación o actualización automática de `users/{uid}` después del registro o login, conservando roles existentes.
- Navegación protegida por sesión y custom claims mediante `AuthBloc` y `go_router`.
- Roles soportados: `admin_liga`, `jugador`, `entrenador` y `arbitro`; se mantiene `rol` por compatibilidad.
- Banner inferior persistente para perfiles autenticados y navegación pública para visitantes.
- Formulario de completitud de perfil con documento, posición y dorsal para jugadores.
- Script `scripts/create-test-users.cjs` para cuentas de prueba multirol, usando `firebase-admin` y sin subir credenciales.
- Despliegue de `firestore.rules` con Firebase CLI y configuración del proyecto `handplaydemo`.

## Incidencias y soluciones

- Se evitó bloquear el splash mientras se completa o recupera el perfil en Firestore.
- Se conservaron roles al completar perfil para no provocar rechazos de reglas.
- Se renovó el token antes de comprobar permisos administrativos.
- Se validaron fechas para que inicio, fin y límite de inscripción no queden antes del día actual.


## 1. Requisitos

Instala y verifica:

- Flutter y Dart compatibles con el proyecto.
- Node.js y npm.
- Firebase CLI.
- FlutterFire CLI.
- Una cuenta con acceso al proyecto Firebase `handplaydemo`.

Comandos de verificación:

```powershell
flutter --version
dart --version
node --version
npm --version
firebase --version
flutterfire --version
```

## 2. Obtener el proyecto

```powershell
git clone https://github.com/tatiana1104/handplay_demo.git
cd handplay_demo
flutter pub get
```

## 3. Vincular Flutter con Firebase

Inicia sesión en Firebase CLI:

```powershell
firebase login
```

Configura FlutterFire usando el proyecto correcto y las plataformas requeridas:

```powershell
flutterfire configure --project=handplaydemo --platforms=android,ios,web
```

Esta operación genera o actualiza:

- `lib/firebase_options.dart`
- `android/app/google-services.json`
- La configuración de Firebase para Android, iOS y Web.

El archivo `firebase.json` debe apuntar a las reglas de Firestore:

```json
{
  "firestore": {
    "rules": "firestore.rules"
  }
}
```

## 4. Inicializar Firebase en Flutter

En `lib/main.dart` se inicializa Firebase antes de ejecutar la aplicación:

```dart
WidgetsFlutterBinding.ensureInitialized();
await Firebase.initializeApp(
  options: DefaultFirebaseOptions.currentPlatform,
);
```

La aplicación usa `firebase_options.dart` para elegir automáticamente la configuración de Android, iOS o Web.

## 5. Configurar huellas Android

Google Sign-In en Android necesita las huellas del certificado.

Desde la raíz del proyecto:

```powershell
cd android
.\\gradlew signingReport
```

Registra en Firebase Console, dentro de la aplicación Android:

- SHA-1 de `debug` para desarrollo.
- SHA-256 de `debug` para servicios que la requieran.
- SHA-1 y SHA-256 de `release` para producción.
- La huella de Play App Signing si la aplicación se publica en Google Play.

Después de agregar las huellas, descarga nuevamente `google-services.json` y reemplázalo en:

```text
android/app/google-services.json
```

## 6. Autenticación

En Firebase Console habilita en **Authentication → Sign-in method**:

- Email/Password.
- Google.

La aplicación implementa autenticación con una arquitectura por capas:

```text
lib/features/auth/
├── data/
│   ├── datasources/
│   ├── models/
│   └── repositories/
├── domain/
│   ├── entities/
│   ├── repositories/
│   └── usecases/
└── presentation/
    ├── bloc/
    └── screens/
```

`AuthBloc` escucha los cambios de Firebase Auth y expone estados para:

- Estado inicial/cargando.
- Usuario autenticado.
- Usuario no autenticado.
- Error de autenticación.

## 7. Inyección de dependencias

La aplicación registra el datasource, repositorio, casos de uso y `AuthBloc` mediante `get_it` en:

```text
lib/core/di/injection_container.dart
```

La inicialización se ejecuta antes de `runApp`:

```dart
await initDependencies();
```

## 8. Navegación y acceso público

El flujo inicial es:

```text
splash → home
```

El home es público y permite consultar la información general sin iniciar sesión.

Las rutas privadas, como el perfil, requieren una sesión válida. `go_router` se actualiza cuando cambia `AuthBloc` mediante `GoRouterRefreshStream`.

El perfil muestra para cualquier cuenta autenticada:

- Nombre.
- Correo.
- Avatar con inicial.
- Rol cuando esté disponible.
- Cierre de sesión.
- Barra de navegación inferior persistente.

## 9. Crear Firestore

En Firebase Console:

1. Abre **Build → Firestore Database**.
2. Pulsa **Create database**.
3. Selecciona **Production mode**.
4. Elige la región adecuada.
5. Confirma la creación.

Las colecciones base usadas por el proyecto son:

```text
users
teams
 tournaments
matches
```

El espacio delante de `tournaments` es solo visual; el nombre real debe ser `tournaments`.

## 10. Modelo base de datos

### `users/{uid}`

```text
uid: string
nombre: string
correo: string
rol: string
estado: string
```

Los roles actuales son `admin_liga`, `jugador`, `entrenador` y `arbitro`.

### `tournaments/{tournamentId}`

```text
ownerId: string
nombre: string
status: string
participantIds: array
currentRound: number
totalRounds: number
nextMatch: string
updatedAt: timestamp
```

### `teams/{teamId}`

```text
nombre: string
clubId: string
estado: string
```

### `matches/{matchId}`

```text
tournamentId: string
teamAId: string
teamBId: string
participantIds: array
refereeId: string
scheduledAt: timestamp
status: string
score: map
```

Firebase Authentication gestiona las contraseñas. Nunca se debe crear ni guardar `password_hash` en Firestore.

## 11. Reglas de seguridad

Las reglas viven en:

```text
firestore.rules
```

Las reglas de Firestore reconocen custom claims individuales o roles múltiples:

```text
rol: admin
rol: admin_liga
roles: [admin_liga, arbitro]
```

Las reglas protegen:

- Perfiles en `users` y `profile_directory`: propietario o administración.
- Inscripciones: administración del torneo o entrenador vinculado.
- Resúmenes deportivos aprobados en `public_teams`, separados de los datos privados.
- Partidos: lectura según administración, participación u oficial asignado; creación y eliminación por administración.
- Actualizaciones de partido por oficiales asignados limitadas a campos operativos permitidos.

Valida primero la sintaxis localmente con el emulador desde la raíz del proyecto:

```powershell
firebase emulators:exec --only firestore --project demo-handplay "echo Firestore rules loaded"
```

Cuando la validación sea correcta, despliega las reglas al proyecto configurado:

```powershell
firebase deploy --only firestore:rules --project handplaydemo
```

En Firestore Rules, evita usar palabras reservadas del lenguaje (por ejemplo, `match`) como nombres de parámetros de funciones; el emulador detecta errores de compilación antes del despliegue.

## 12. Usuario administrador

Crear el documento en `users` con `rol: admin` no es suficiente para conceder permisos. También hay que asignar el custom claim mediante Firebase Admin SDK.

La cuenta se crea en **Authentication → Users → Add user**. Después se consulta su UID y se asigna el claim desde un script local.

Ejemplo conceptual:

```js
const { initializeApp, cert } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');

initializeApp({
  credential: cert(require('./serviceAccountKey.json')),
});

getAuth().setCustomUserClaims(USER_UID, { rol: 'admin_liga' });
```

Verificación:

```js
const user = await getAuth().getUser(USER_UID);
console.log(user.customClaims);
```

Resultado esperado:

```text
{ rol: 'admin_liga' }
```

El usuario debe cerrar sesión y volver a iniciar sesión para recibir el token actualizado. Desde Flutter se puede comprobar así:

```dart
final user = FirebaseAuth.instance.currentUser;
final token = await user?.getIdTokenResult(true);
debugPrint('Rol actual: ${token?.claims?['rol']}');
```

## 13. Usuarios de prueba

El proyecto incluye:

```text
scripts/create-test-users.cjs
```

Crea o actualiza estas cuentas:

```text
admin.liga.test@handplaydemo.test → admin_liga
jugador.test@handplaydemo.test → jugador
entrenador.test@handplaydemo.test → entrenador
arbitro.test@handplaydemo.test → arbitro
```

Requisitos:

1. Descarga una clave privada desde Firebase Console → Project settings → Service accounts.
2. Guárdala localmente como `serviceAccountKey.json`.
3. No la subas al repositorio.
4. Ejecuta:

```powershell
npm install firebase-admin
node scripts/create-test-users.cjs
```

El script muestra las contraseñas temporales una sola vez. Deben guardarse de forma segura y cambiarse posteriormente.

## 14. App Check

Si aparecen mensajes como:

```text
No AppCheckProvider installed
```

significa que App Check aún no está configurado. En desarrollo Firebase usa un token provisional. No impide el inicio de sesión ni la lectura de custom claims.

App Check debe configurarse antes de producción desde Firebase Console → App Check, registrando las aplicaciones Android, iOS y Web.

## 15. Verificación final del Sprint 1

Ejecuta:

```powershell
flutter clean
flutter pub get
flutter run
```

Verifica en un dispositivo:

1. Splash.
2. Home público sin iniciar sesión.
3. Registro por correo.
4. Inicio de sesión por correo.
5. Google Sign-In.
6. Recuperación de contraseña.
7. Acceso al perfil.
8. Nombre y correo de la cuenta.
9. Rol mediante custom claim.
10. Cierre de sesión.
11. Redirección de rutas privadas.
12. Barra inferior visible en el perfil.
13. Lectura/escritura protegida por reglas Firestore.

## 16. Seguridad y limpieza

Nunca subir al repositorio:

```text
serviceAccountKey.json
.env
claves privadas
contraseñas temporales
```

Después de usar una clave administrativa local, elimínala o revócala desde Firebase Console. Si una clave privada se expone, revócala inmediatamente y genera otra.

## 17. Historial de cambios principales

Los cambios principales de Sprint 1 quedaron registrados en la rama `v0/firebase-initialization`, incluyendo:

- Configuración FlutterFire.
- Inicialización Firebase.
- Arquitectura AuthBloc por capas.
- Navegación protegida.
- Home público.
- Perfil autenticado.
- Custom claims y usuarios de prueba.
- Reglas Firestore.

Para continuar el desarrollo, crea una rama con la convención del proyecto:

```powershell
git checkout -b feature/RF-XX-descripcion
```

## 18. Nota sobre favoritos

La funcionalidad de favoritos fue eliminada del alcance actual. No se deben crear campos, reglas, pantallas ni subcolecciones relacionadas con favoritos.
