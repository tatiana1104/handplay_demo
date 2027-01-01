import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'core/constants/app_constants.dart';
import 'core/di/injection_container.dart';
import 'core/routing/go_router_refresh_stream.dart';
import 'core/routing/route_names.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/presentation/bloc/auth_bloc.dart';
import 'features/auth/presentation/bloc/auth_state.dart';
import 'features/auth/presentation/screens/login_screen.dart';
import 'features/auth/presentation/screens/profile_screen.dart';
import 'features/auth/presentation/screens/admin_player_directory_screen.dart';
import 'features/auth/presentation/screens/recover_password_screen.dart';
import 'features/auth/presentation/screens/profile_edit_screen.dart';
import 'features/auth/presentation/screens/register_screen.dart';
import 'features/auth/presentation/screens/splash_screen.dart';
import 'features/notifications/data/notification_service.dart';
import 'features/matches/presentation/screens/calendar_screen.dart';
import 'features/matches/presentation/screens/live_match_screen.dart';
import 'features/referees/presentation/screens/referees_screen.dart';
import 'features/teams/presentation/screens/clubs_screen.dart';
import 'features/tournaments/presentation/screens/create_tournament_screen.dart';
import 'features/tournaments/presentation/screens/club_team_registrations_screen.dart';
import 'features/tournaments/presentation/screens/torneos_screen.dart';
import 'features/tournaments/presentation/screens/tournament_detail_screen.dart';
import 'features/tournaments/domain/models/tournament_models.dart';
import 'features/tournaments/domain/tournament_permissions.dart';
import 'firebase_options.dart';

/// ES: Inicializa Firebase y los servicios compartidos antes de abrir la app.
/// EN: Initializes Firebase and shared services before launching the app.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    ).timeout(const Duration(seconds: 8));
  } catch (error) {
    // La vista pública no debe quedar bloqueada por Firebase o notificaciones.
    debugPrint(
      '[v0] Firebase no estuvo disponible durante el arranque: $error',
    );
  }
  await initDependencies();
  runApp(const HandPlayApp());
  // Las notificaciones no deben retrasar ni bloquear el primer frame.
  unawaited(NotificationService.instance.initialize());
}

/// ES: Widget raíz que administra el BLoC de autenticación y las rutas.
/// EN: Root widget that owns the app-wide authentication BLoC and router.
class HandPlayApp extends StatefulWidget {
  /// ES: Crea el widget raíz de HandPlay.
  /// EN: Creates the HandPlay root widget.
  const HandPlayApp({super.key});

  /// ES: Crea el estado que configura la navegación de la app.
  /// EN: Creates the state that configures routing for the running app.
  @override
  State<HandPlayApp> createState() => _HandPlayAppState();
}

class _HandPlayAppState extends State<HandPlayApp> {
  late final AuthBloc _authBloc;
  late final GoRouter _router;

  /// ES: Configura rutas y redirecciones según la sesión y el rol.
  /// EN: Creates routes and redirects according to authentication and role.
  @override
  void initState() {
    super.initState();
    _authBloc = sl<AuthBloc>();
    final splashVisibleUntil = DateTime.now().add(const Duration(seconds: 2));
    _router = GoRouter(
      // El splash es la entrada; el redirect abre Home o Perfil al resolver auth.
      initialLocation: RouteNames.splash,
      refreshListenable: GoRouterRefreshStream(_authBloc.stream),
      // ES: Mantiene públicas las rutas informativas y protege las privadas.
      // EN: Keeps informational routes public while protecting private ones.
      redirect: (context, state) async {
        final authState = _authBloc.state;
        final isAuthenticated = authState is AuthAuthenticated;
        final normalizedRoles = authState is AuthAuthenticated
            ? authState.user.roles
                  .map((role) => role.trim().toLowerCase())
                  .toSet()
            : const <String>{};
        final isPublicRole =
            normalizedRoles.contains('publico') ||
            normalizedRoles.contains('public') ||
            normalizedRoles.contains('público');
        final isInitial = authState is AuthInitial || authState is AuthLoading;
        // Home es una vista pública: permite conocer la app sin iniciar sesión.
        final isPublicRoute = <String>{
          RouteNames.splash,
          RouteNames.home,
          RouteNames.tournamentDetail,
          RouteNames.calendar,
          RouteNames.liveMatch,
          RouteNames.login,
          RouteNames.register,
          RouteNames.recoverPassword,
        }.contains(state.matchedLocation);

        if (isInitial) {
          // No bloquear la vista pública esperando la respuesta de Firebase.
          return isPublicRoute ? null : RouteNames.home;
        }

        if (state.matchedLocation == RouteNames.createTournament) {
          final user = FirebaseAuth.instance.currentUser;
          if (!isAuthenticated || user == null) return RouteNames.home;
          try {
            final claims = (await user.getIdTokenResult()).claims;
            if (!hasTournamentAdminRole(claims: claims)) {
              return RouteNames.home;
            }
          } on FirebaseAuthException catch (error) {
            debugPrint(
              '[auth] No se pudieron validar permisos de torneo: ${error.code}',
            );
            return RouteNames.home;
          } catch (error) {
            debugPrint(
              '[auth] No se pudieron validar permisos de torneo: $error',
            );
            return RouteNames.home;
          }
        }

        final canManageClubs =
            normalizedRoles.contains('admin') ||
            normalizedRoles.contains('admin_liga');
        if (state.matchedLocation == RouteNames.clubRegistrations &&
            (!isAuthenticated ||
                isPublicRole ||
                !normalizedRoles.contains('club'))) {
          return RouteNames.home;
        }
        if (state.matchedLocation == RouteNames.clubs &&
            (!isAuthenticated || isPublicRole || !canManageClubs)) {
          return RouteNames.home;
        }

        // Visitantes y cuentas con rol público solo pueden navegar por las
        // pantallas informativas; nunca deben ser enviados a Perfil o Login.
        if ((!isAuthenticated || isPublicRole) && !isPublicRoute) {
          return RouteNames.home;
        }

        if (isAuthenticated &&
            !isPublicRole &&
            (state.matchedLocation == RouteNames.login ||
                state.matchedLocation == RouteNames.register ||
                state.matchedLocation == RouteNames.recoverPassword)) {
          return RouteNames.profile;
        }

        if (state.matchedLocation == RouteNames.splash) {
          final remaining = splashVisibleUntil.difference(DateTime.now());
          if (remaining > Duration.zero) {
            await Future<void>.delayed(remaining);
          }
          final resolvedAuthState = _authBloc.state;
          final resolvedRoles = resolvedAuthState is AuthAuthenticated
              ? resolvedAuthState.user.roles
                    .map((role) => role.trim().toLowerCase())
                    .toSet()
              : const <String>{};
          final resolvedPublicRole =
              resolvedRoles.contains('publico') ||
              resolvedRoles.contains('public') ||
              resolvedRoles.contains('público');
          return resolvedAuthState is AuthAuthenticated && !resolvedPublicRole
              ? RouteNames.profile
              : RouteNames.home;
        }

        // El detalle del torneo es de solo lectura y puede ser consultado por
        // visitantes, cuentas públicas, administradores y usuarios autenticados.
        if (isPublicRoute) {
          return null;
        }

        return null;
      },
      routes: [
        // ES: Asocia cada ruta con su pantalla y los datos recibidos.
        // EN: Maps each route to its screen and the data it receives.
        GoRoute(
          path: RouteNames.splash,
          builder: (context, state) => const SplashScreen(),
        ),
        GoRoute(
          path: RouteNames.home,
          builder: (context, state) => const TorneosScreen(),
        ),
        GoRoute(
          path: RouteNames.tournamentDetail,
          builder: (context, state) {
            final tournament = state.extra;
            return tournament is Tournament
                ? TournamentDetailScreen(tournament: tournament)
                : const TorneosScreen();
          },
        ),
        GoRoute(
          path: RouteNames.profile,
          builder: (context, state) => const ProfileScreen(),
        ),
        GoRoute(
          path: RouteNames.adminPlayers,
          builder: (context, state) => const AdminPlayerDirectoryScreen(),
        ),
        GoRoute(
          path: RouteNames.clubRegistrations,
          builder: (context, state) => const ClubTeamRegistrationsScreen(),
        ),
        GoRoute(
          path: RouteNames.calendar,
          builder: (context, state) => const CalendarScreen(),
        ),
        GoRoute(
          path: RouteNames.referees,
          builder: (context, state) => const RefereesScreen(),
        ),
        GoRoute(
          path: RouteNames.internal,
          builder: (context, state) => state.extra is Widget
              ? state.extra as Widget
              : const TorneosScreen(),
        ),
        GoRoute(
          path: RouteNames.liveMatch,
          builder: (context, state) {
            final data = state.extra is Map
                ? Map<String, dynamic>.from(state.extra as Map)
                : <String, dynamic>{};
            return LiveMatchScreen(
              matchId: data['id']?.toString() ?? '',
              match: data,
            );
          },
        ),
        GoRoute(
          path: RouteNames.createTournament,
          builder: (context, state) {
            final extraAdminId = state.extra;
            final adminId = extraAdminId is String && extraAdminId.isNotEmpty
                ? extraAdminId
                : FirebaseAuth.instance.currentUser?.uid;

            if (adminId == null || adminId.isEmpty) {
              return const TorneosScreen();
            }

            return CreateTournamentScreen(adminId: adminId);
          },
        ),
        GoRoute(
          path: RouteNames.clubs,
          builder: (context, state) => const ClubsScreen(),
        ),
        GoRoute(
          path: RouteNames.login,
          builder: (context, state) => const LoginScreen(),
        ),
        GoRoute(
          path: RouteNames.register,
          builder: (context, state) => const RegisterScreen(),
        ),
        GoRoute(
          path: RouteNames.recoverPassword,
          builder: (context, state) => const RecoverPasswordScreen(),
        ),
        GoRoute(
          path: RouteNames.editProfile,
          builder: (context, state) => ProfileEditScreen(
            userId: FirebaseAuth.instance.currentUser!.uid,
            initialData: (state.extra as Map<String, dynamic>?) ?? const {},
          ),
        ),
        GoRoute(
          path: RouteNames.changePassword,
          builder: (context, state) => const ChangePasswordScreen(),
        ),
      ],
    );
  }

  /// ES: Libera el router y la suscripción a cambios de autenticación.
  /// EN: Disposes the router and its authentication-state subscription.
  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  /// ES: Provee el BLoC y el tema Material al árbol de rutas.
  /// EN: Provides the authentication BLoC and Material theme to routed screens.
  @override
  Widget build(BuildContext context) {
    return BlocProvider.value(
      value: _authBloc,
      child: MaterialApp.router(
        title: AppConstants.appName,
        scaffoldMessengerKey: NotificationService.scaffoldMessengerKey,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: ThemeMode.system,
        routerConfig: _router,
        debugShowCheckedModeBanner: false,
      ),
    );
  }
}
