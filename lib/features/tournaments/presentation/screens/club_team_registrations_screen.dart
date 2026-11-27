import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../shared/widgets/app_bottom_navigation_bar.dart';
import '../../../auth/presentation/bloc/auth_bloc.dart';
import '../../../auth/presentation/bloc/auth_state.dart';
import '../../data/club_team_registration_repository.dart';
import '../../domain/models/tournament_models.dart';
import 'team_registration_screen.dart';

/// ES: Muestra al club sus equipos inscritos y el estado de cada planilla.
/// EN: Shows a club its registered teams and each form's review status.
class ClubTeamRegistrationsScreen extends StatefulWidget {
  /// ES: Abre la lista privada asociada al correo oficial del club.
  /// EN: Opens the private registrations list for the club's official email.
  const ClubTeamRegistrationsScreen({required this.clubEmail, super.key});

  final String clubEmail;

  @override
  State<ClubTeamRegistrationsScreen> createState() =>
      _ClubTeamRegistrationsScreenState();
}

class _ClubTeamRegistrationsScreenState
    extends State<ClubTeamRegistrationsScreen> {
  final _repository = ClubTeamRegistrationRepository();
  final Map<String, Future<Tournament?>> _tournaments = {};

  /// ES: Cachea torneos para evitar repetir lecturas al reconstruir tarjetas.
  /// EN: Caches tournaments to avoid repeated reads when cards rebuild.
  Future<Tournament?> _tournament(String tournamentId) => _tournaments
      .putIfAbsent(tournamentId, () => _repository.getTournament(tournamentId));

  /// ES: Abre la edición solo para estados que admiten corregir la planilla.
  /// EN: Opens editing only for statuses that allow registration corrections.
  Future<void> _editRegistration(
    QueryDocumentSnapshot<Map<String, dynamic>> registration,
  ) async {
    final data = registration.data();
    final tournamentId =
        data['tournamentId']?.toString() ??
        registration.reference.parent.parent?.id ??
        '';
    if (tournamentId.isEmpty) {
      _showMessage('No se encontró el torneo asociado a esta planilla.');
      return;
    }

    try {
      final tournament = await _repository.getTournament(tournamentId);
      if (!mounted) return;
      if (tournament == null) {
        _showMessage('El torneo asociado ya no está disponible.');
        return;
      }

      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => TeamRegistrationScreen(
            tournament: tournament,
            initialRegistration: data,
            registrationId: registration.id,
            rejectionReason: data['rejectionReason']?.toString(),
          ),
        ),
      );
    } on FirebaseException catch (error) {
      if (mounted) {
        _showMessage('No se pudo abrir la planilla (${error.code}).');
      }
    }
  }

  /// ES: Muestra errores de consulta sin ocultar fallos de permisos.
  /// EN: Reports query failures without masking permission errors.
  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final authState = context.watch<AuthBloc>().state;
    final roles = authState is AuthAuthenticated
        ? authState.user.roles.map((role) => role.trim().toLowerCase()).toSet()
        : const <String>{};
    final isAdmin = roles.contains('admin') || roles.contains('admin_liga');
    return Scaffold(
      appBar: AppBar(title: const Text('Mis equipos inscritos')),
      bottomNavigationBar: AppBottomNavigationBar(
        selectedIndex: isAdmin ? 4 : 2,
        isAdmin: isAdmin,
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _repository.watchByClubEmail(widget.clubEmail),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            final error = snapshot.error;
            final detail = error is FirebaseException
                ? ' (${error.code}) ${error.message ?? ''}'
                : '$error';
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'No se pudieron cargar las planillas del club$detail. '
                  'Verifica que las reglas y los índices de Firestore estén publicados.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          final documents = snapshot.data?.docs;
          if (documents == null) {
            return const Center(child: CircularProgressIndicator());
          }

          final registrations = documents.toList()
            ..sort((first, second) {
              final firstDate = first.data()['updatedAt'];
              final secondDate = second.data()['updatedAt'];
              final firstMillis = firstDate is Timestamp
                  ? firstDate.millisecondsSinceEpoch
                  : 0;
              final secondMillis = secondDate is Timestamp
                  ? secondDate.millisecondsSinceEpoch
                  : 0;
              return secondMillis.compareTo(firstMillis);
            });
          if (registrations.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Este club todavía no tiene equipos inscritos en torneos.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: registrations.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final registration = registrations[index];
              final data = registration.data();
              final status = data['status']?.toString().toLowerCase() ?? '';
              final canEdit = status == 'pending' || status == 'rejected';
              final tournamentId =
                  data['tournamentId']?.toString() ??
                  registration.reference.parent.parent?.id ??
                  '';
              final players = data['players'] is List
                  ? (data['players'] as List).length
                  : (data['playerCount'] as num?)?.toInt() ?? 0;
              final playerList = data['players'] is List
                  ? (data['players'] as List).whereType<Map>().toList()
                  : const <Map>[];
              final clubs = data['clubs'] is List
                  ? (data['clubs'] as List)
                        .map((club) => club.toString())
                        .where((club) => club.trim().isNotEmpty)
                        .toList()
                  : <String>[];
              final coachDetails = [
                data['coachName']?.toString() ?? '',
                data['coachEmail']?.toString() ?? '',
                data['coachPhone']?.toString() ?? '',
              ].where((value) => value.trim().isNotEmpty).join(' · ');

              return Card(
                margin: EdgeInsets.zero,
                child: ExpansionTile(
                  title: Text(
                    data['teamName']?.toString().trim().isNotEmpty == true
                        ? data['teamName'].toString()
                        : 'Equipo sin nombre',
                  ),
                  subtitle: FutureBuilder<Tournament?>(
                    future: tournamentId.isEmpty
                        ? Future<Tournament?>.value(null)
                        : _tournament(tournamentId),
                    builder: (context, tournamentSnapshot) => Text(
                      '${tournamentSnapshot.data?.name ?? 'Torneo'} · $players jugadores',
                    ),
                  ),
                  leading: const CircleAvatar(
                    child: Icon(Icons.groups_outlined),
                  ),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _StatusChip(status: status),
                          if (data['category']?.toString().isNotEmpty == true)
                            Chip(
                              label: Text(
                                data['category'].toString().replaceAll(
                                  '|',
                                  ' · ',
                                ),
                              ),
                            ),
                          if (data['uniformColor']?.toString().isNotEmpty ==
                              true)
                            Chip(
                              label: Text('Uniforme: ${data['uniformColor']}'),
                            ),
                        ],
                      ),
                    ),
                    if (clubs.isNotEmpty)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Clubes asociados'),
                        subtitle: Text(clubs.join(', ')),
                      ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Entrenador'),
                      subtitle: Text(
                        coachDetails.isEmpty ? 'No registrado' : coachDetails,
                      ),
                    ),
                    if (playerList.isNotEmpty) ...[
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Plantilla',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                      for (final player in playerList)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Text(player['number']?.toString() ?? '--'),
                          title: Text(
                            player['name']?.toString() ?? 'Jugador sin nombre',
                          ),
                          subtitle: Text(
                            player['position']?.toString() ?? 'Sin posición',
                          ),
                        ),
                    ],
                    if (status == 'rejected' &&
                        data['rejectionReason']?.toString().trim().isNotEmpty ==
                            true)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Correcciones solicitadas'),
                        subtitle: Text(
                          data['rejectionReason'].toString(),
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    if (canEdit)
                      Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton.icon(
                          onPressed: () => _editRegistration(registration),
                          icon: const Icon(Icons.edit_outlined),
                          label: Text(
                            status == 'rejected'
                                ? 'Corregir y reenviar'
                                : 'Editar planilla',
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// ES: Traduce el estado de revisión a una etiqueta visual simple.
/// EN: Converts a review status into a concise user-facing label.
class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (status) {
      'approved' => ('Aprobada', Colors.green),
      'rejected' => ('Rechazada', Theme.of(context).colorScheme.error),
      'pending' => ('Pendiente de revisión', Colors.orange),
      _ => ('Estado no disponible', Theme.of(context).colorScheme.outline),
    };
    return Chip(
      avatar: const Icon(Icons.fact_check_outlined, size: 18),
      label: Text(label),
      side: BorderSide(color: color),
    );
  }
}
