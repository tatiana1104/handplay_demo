import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../auth/presentation/bloc/auth_bloc.dart';
import '../../../auth/presentation/bloc/auth_state.dart';
import '../../../../shared/constants/uniform_colors.dart';
import '../../../teams/data/team_repository.dart';
import '../../../teams/presentation/screens/team_detail_screen.dart';
import '../../domain/models/tournament_models.dart';
import '../../domain/tournament_permissions.dart';

class ApprovedTeamsScreen extends StatelessWidget {
  const ApprovedTeamsScreen({required this.tournament, super.key});

  final Tournament tournament;

  @override
  Widget build(BuildContext context) {
    final stream = TeamRepository().watchTournamentPublicTeams(tournament.id);
    final authState = context.watch<AuthBloc>().state;
    final roles = authState is AuthAuthenticated
        ? authState.user.roles.map((role) => role.trim().toLowerCase()).toSet()
        : const <String>{};
    final canBackfillTeams =
        FirebaseAuth.instance.currentUser?.uid == tournament.adminId ||
        hasTournamentAdminRole(roles: roles);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Equipos inscritos'),
        actions: [
          if (canBackfillTeams)
            IconButton(
              tooltip: 'Sincronizar equipos aprobados',
              onPressed: () => _backfillApprovedTeams(context),
              icon: const Icon(Icons.sync),
            ),
        ],
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: stream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: Text('No se pudieron cargar los equipos.'),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final teams = snapshot.data!.docs;
          if (teams.isEmpty) {
            return const Center(child: Text('Aún no hay equipos aprobados.'));
          }

          return ListView.separated(
            padding: const EdgeInsets.all(12),
            itemCount: teams.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final data = teams[index].data();
              final players = data['players'] as List?;
              final name =
                  data['teamName']?.toString().trim().isNotEmpty == true
                  ? data['teamName'].toString()
                  : 'Equipo sin nombre';
              final teamColor = UniformColors.resolve(
                data['uniformColor'] ??
                    data['jerseyColor'] ??
                    data['kitColor'] ??
                    data['color'],
              );

              return Card(
                margin: EdgeInsets.zero,
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => TeamDetailScreen(
                        tournament: tournament,
                        registrationId: teams[index].id,
                        registration: data,
                        teamColor: teamColor,
                      ),
                    ),
                  ),
                  leading: CircleAvatar(
                    backgroundColor: teamColor,
                    foregroundColor: UniformColors.contrast(teamColor),
                    child: Text(name.substring(0, 1).toUpperCase()),
                  ),
                  title: Text(
                    name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    '${players?.length ?? data['playerCount'] ?? 0} jugadores',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _backfillApprovedTeams(BuildContext context) async {
    try {
      final result = await FirebaseFunctions.instance
          .httpsCallable('backfillApprovedPublicTeams')
          .call<Map<String, dynamic>>({'tournamentId': tournament.id});
      if (!context.mounted) return;
      final count = result.data['syncedCount'] as int? ?? 0;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            count == 0
                ? 'No había equipos aprobados pendientes de sincronización.'
                : 'Se sincronizaron $count equipos aprobados.',
          ),
        ),
      );
    } on FirebaseFunctionsException catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error.code == 'permission-denied'
                ? 'No tienes permiso para sincronizar estos equipos.'
                : 'No se pudieron sincronizar los equipos: ${error.message ?? error.code}',
          ),
        ),
      );
    }
  }
}
