import 'package:cloud_firestore/cloud_firestore.dart';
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
      final tournamentRef = FirebaseFirestore.instance
          .collection('tournaments')
          .doc(tournament.id);
      final registrations = await tournamentRef
          .collection('registrations')
          .where('status', isEqualTo: 'approved')
          .get();
      var syncedCount = 0;
      for (var start = 0; start < registrations.docs.length; start += 400) {
        final batch = FirebaseFirestore.instance.batch();
        final end = start + 400 < registrations.docs.length
            ? start + 400
            : registrations.docs.length;
        for (final registration in registrations.docs.sublist(start, end)) {
          final data = registration.data();
          final rawPlayers = data['players'];
          final players = rawPlayers is List
              ? rawPlayers.whereType<Map>().map((player) {
                  final playerData = Map<String, dynamic>.from(player);
                  return <String, dynamic>{
                    for (final field in [
                      'name',
                      'number',
                      'position',
                      'gender',
                      'club',
                    ])
                      if (playerData[field] != null) field: playerData[field],
                  };
                }).toList()
              : <Map<String, dynamic>>[];
          batch.set(
            tournamentRef.collection('public_teams').doc(registration.id),
            {
              'registrationId': registration.id,
              'teamName': data['teamName']?.toString() ?? '',
              'clubName': data['clubName']?.toString() ?? '',
              'clubs': data['clubs'] is List ? data['clubs'] : const [],
              'category': data['category'],
              'uniformColor': data['uniformColor'],
              'playerCount': players.length,
              'players': players,
              'status': 'approved',
              'updatedAt': FieldValue.serverTimestamp(),
            },
          );
        }
        await batch.commit();
        syncedCount += end - start;
      }

      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            syncedCount == 0
                ? 'No había equipos aprobados pendientes de sincronización.'
                : 'Se sincronizaron $syncedCount equipos aprobados.',
          ),
        ),
      );
    } on FirebaseException catch (error) {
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
