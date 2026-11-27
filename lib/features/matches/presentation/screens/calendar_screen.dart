import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../shared/widgets/app_bottom_navigation_bar.dart';
import '../../../auth/presentation/bloc/auth_bloc.dart';
import '../../../auth/presentation/bloc/auth_state.dart';
import '../../../tournaments/domain/models/tournament_models.dart';
import '../../../tournaments/presentation/widgets/tournament_matchday_view.dart';

/// ES: Calendario global de partidos con la misma vista de jornadas del torneo.
/// EN: Global match calendar using the tournament matchday view.
class CalendarScreen extends StatelessWidget {
  const CalendarScreen({super.key});

  bool _isRealAuthenticated(BuildContext context) {
    final state = context.watch<AuthBloc>().state;
    if (state is! AuthAuthenticated) return false;
    return !state.user.roles.any(
      (role) => role == 'publico' || role == 'public',
    );
  }

  @override
  Widget build(BuildContext context) {
    final firestore = FirebaseFirestore.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('Calendario')),
      bottomNavigationBar: AppBottomNavigationBar(
        selectedIndex: 1,
        isAuthenticated: _isRealAuthenticated(context),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: firestore.collectionGroup('matches').snapshots(),
        builder: (context, matchesSnapshot) {
          if (matchesSnapshot.hasError) {
            return const _CalendarMessage(
              message:
                  'No se pudo cargar el calendario. Verifica tu conexión y los permisos de Firestore.',
              icon: Icons.cloud_off_outlined,
            );
          }
          if (!matchesSnapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final matchesByTournament = <String, List<Map<String, dynamic>>>{};
          for (final document in matchesSnapshot.data!.docs) {
            final tournamentId = document.reference.parent.parent?.id;
            if (tournamentId == null) continue;

            final match = Map<String, dynamic>.from(document.data())
              ..['id'] = document.id
              ..['tournamentId'] = tournamentId;
            matchesByTournament.putIfAbsent(tournamentId, () => []).add(match);
          }

          if (matchesByTournament.isEmpty) {
            return const _CalendarMessage(
              message: 'No hay partidos programados.',
              icon: Icons.event_note_outlined,
            );
          }

          return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: firestore.collection('tournaments').snapshots(),
            builder: (context, tournamentsSnapshot) {
              if (tournamentsSnapshot.hasError) {
                return const _CalendarMessage(
                  message: 'No se pudieron cargar los torneos del calendario.',
                  icon: Icons.cloud_off_outlined,
                );
              }
              if (!tournamentsSnapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              final tournaments = {
                for (final document in tournamentsSnapshot.data!.docs)
                  document.id: Tournament.fromDocument(document),
              };
              final tournamentIds =
                  matchesByTournament.keys
                      .where(tournaments.containsKey)
                      .toList()
                    ..sort(
                      (a, b) =>
                          tournaments[a]!.name.compareTo(tournaments[b]!.name),
                    );

              if (tournamentIds.isEmpty) {
                return const _CalendarMessage(
                  message:
                      'No se encontraron los torneos de los partidos programados.',
                  icon: Icons.event_busy_outlined,
                );
              }

              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      'Todos los partidos programados, agrupados por torneo y fecha.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                  for (final tournamentId in tournamentIds) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 8, bottom: 10),
                      child: Text(
                        '${tournaments[tournamentId]!.name} · '
                        '${matchesByTournament[tournamentId]!.length} partidos',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                    TournamentMatchdayView(
                      key: ValueKey(tournamentId),
                      tournament: tournaments[tournamentId]!,
                      matches: matchesByTournament[tournamentId]!,
                      canManage: false,
                      showAllCalendarMatches: true,
                    ),
                    const SizedBox(height: 20),
                  ],
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _CalendarMessage extends StatelessWidget {
  const _CalendarMessage({required this.message, required this.icon});

  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 36, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center),
        ],
      ),
    ),
  );
}
