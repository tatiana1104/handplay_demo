import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../shared/widgets/app_bottom_navigation_bar.dart';
import '../../../auth/presentation/bloc/auth_bloc.dart';
import '../../../auth/presentation/bloc/auth_state.dart';
import '../../data/club_team_registration_repository.dart';
import '../../domain/models/tournament_models.dart';
import 'team_registration_screen.dart';

/// ES: Presenta una planilla completa en una pantalla independiente.
/// EN: Displays a complete registration on its own screen.
class ClubTeamRegistrationDetailScreen extends StatefulWidget {
  const ClubTeamRegistrationDetailScreen({
    required this.registration,
    super.key,
  });

  final QueryDocumentSnapshot<Map<String, dynamic>> registration;

  @override
  State<ClubTeamRegistrationDetailScreen> createState() =>
      _ClubTeamRegistrationDetailScreenState();
}

class _ClubTeamRegistrationDetailScreenState
    extends State<ClubTeamRegistrationDetailScreen> {
  final _repository = ClubTeamRegistrationRepository();
  late Map<String, dynamic> _data;
  late final String _tournamentId;
  late final Future<Tournament?> _tournament;
  bool _openingEditor = false;

  @override
  void initState() {
    super.initState();
    _data = widget.registration.data();
    _tournamentId =
        _data['tournamentId']?.toString() ??
        widget.registration.reference.parent.parent?.id ??
        '';
    _tournament = _tournamentId.isEmpty
        ? Future<Tournament?>.value(null)
        : _repository.getTournament(_tournamentId);
  }

  /// ES: Reabre solo las planillas pendientes o rechazadas.
  /// EN: Opens editing only for pending or rejected registration forms.
  Future<void> _editRegistration() async {
    final status = _data['status']?.toString().toLowerCase() ?? '';
    if (status != 'pending' && status != 'rejected') return;
    if (_tournamentId.isEmpty) {
      _showMessage('No se encontró el torneo asociado a esta planilla.');
      return;
    }

    setState(() => _openingEditor = true);
    try {
      final tournament = await _tournament;
      if (!mounted) return;
      if (tournament == null) {
        _showMessage('El torneo asociado ya no está disponible.');
        return;
      }

      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => TeamRegistrationScreen(
            tournament: tournament,
            initialRegistration: _data,
            registrationId: widget.registration.id,
            rejectionReason: _data['rejectionReason']?.toString(),
          ),
        ),
      );
      if (!mounted) return;
      final refreshed = await widget.registration.reference.get();
      if (refreshed.exists && mounted) {
        setState(() => _data = refreshed.data() ?? _data);
      }
    } on FirebaseException catch (error) {
      if (mounted) {
        _showMessage('No se pudo abrir la planilla (${error.code}).');
      }
    } finally {
      if (mounted) setState(() => _openingEditor = false);
    }
  }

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
    final status = _data['status']?.toString().toLowerCase() ?? '';
    final canEdit = status == 'pending' || status == 'rejected';

    return Scaffold(
      appBar: AppBar(title: const Text('Información de la planilla')),
      bottomNavigationBar: AppBottomNavigationBar(
        selectedIndex: isAdmin ? 4 : 2,
        isAdmin: isAdmin,
      ),
      body: FutureBuilder<Tournament?>(
        future: _tournament,
        builder: (context, tournamentSnapshot) {
          final players = _data['players'] is List
              ? (_data['players'] as List).whereType<Map>().toList()
              : const <Map>[];
          final clubs = _listOfStrings(_data['clubs']);
          final category = _data['category']?.toString() ?? '';
          final teamName = _value(_data['teamName']);
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        teamName.isEmpty ? 'Equipo sin nombre' : teamName,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        tournamentSnapshot.hasError
                            ? 'No se pudo cargar el nombre del torneo.'
                            : tournamentSnapshot.data?.name ?? 'Torneo',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 12),
                      _RegistrationStatus(status: status),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _DetailSection(
                title: 'Datos del equipo',
                icon: Icons.groups_outlined,
                children: [
                  _DetailRow(label: 'Nombre del equipo', value: teamName),
                  _DetailRow(
                    label: 'Clubes asociados',
                    value: clubs.join(', '),
                  ),
                  _DetailRow(
                    label: 'Correo del club',
                    value: _value(_data['clubEmail']),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _DetailSection(
                title: 'Entrenador',
                icon: Icons.sports_outlined,
                children: [
                  _DetailRow(
                    label: 'Nombre',
                    value: _value(_data['coachName']),
                  ),
                  _DetailRow(
                    label: 'Documento',
                    value: _value(_data['coachDocument']),
                  ),
                  _DetailRow(
                    label: 'Correo',
                    value: _value(_data['coachEmail']),
                  ),
                  _DetailRow(
                    label: 'Teléfono',
                    value: _value(_data['coachPhone']),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _DetailSection(
                title: 'Torneo y uniforme',
                icon: Icons.emoji_events_outlined,
                children: [
                  _DetailRow(
                    label: 'Categoría',
                    value: category.replaceAll('|', ' · '),
                  ),
                  _DetailRow(
                    label: 'Color del uniforme',
                    value: _value(_data['uniformColor']),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _DetailSection(
                title: 'Plantilla · ${players.length} jugadores',
                icon: Icons.people_outline,
                children: players.isEmpty
                    ? const [Text('No hay jugadores registrados.')]
                    : [
                        for (final player in players)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: CircleAvatar(
                              child: Text(
                                _value(player['number']).isEmpty
                                    ? '--'
                                    : _value(player['number']),
                              ),
                            ),
                            title: Text(
                              _value(player['name']).isEmpty
                                  ? 'Jugador sin nombre'
                                  : _value(player['name']),
                            ),
                            subtitle: Text(
                              [
                                _value(player['position']),
                                _value(player['document']),
                              ].where((value) => value.isNotEmpty).join(' · '),
                            ),
                          ),
                      ],
              ),
              if (status == 'rejected' &&
                  _value(_data['rejectionReason']).isNotEmpty) ...[
                const SizedBox(height: 12),
                Card(
                  color: Theme.of(context).colorScheme.errorContainer,
                  child: ListTile(
                    leading: Icon(
                      Icons.edit_note,
                      color: Theme.of(context).colorScheme.onErrorContainer,
                    ),
                    title: const Text('Correcciones solicitadas'),
                    subtitle: Text(_value(_data['rejectionReason'])),
                  ),
                ),
              ],
              if (canEdit) ...[
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _openingEditor ? null : _editRegistration,
                  icon: _openingEditor
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.edit_outlined),
                  label: Text(
                    status == 'rejected'
                        ? 'Corregir y reenviar'
                        : 'Editar planilla',
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _DetailSection extends StatelessWidget {
  const _DetailSection({
    required this.title,
    required this.icon,
    required this.children,
  });

  final String title;
  final IconData icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 8),
              Text(title, style: Theme.of(context).textTheme.titleMedium),
            ],
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    ),
  );
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 150,
          child: Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
        Expanded(child: Text(value.isEmpty ? 'No registrado' : value)),
      ],
    ),
  );
}

class _RegistrationStatus extends StatelessWidget {
  const _RegistrationStatus({required this.status});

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

String _value(Object? value) => value?.toString().trim() ?? '';

List<String> _listOfStrings(Object? value) => value is List
    ? value
          .map((item) => item.toString().trim())
          .where((item) => item.isNotEmpty)
          .toList()
    : const [];
