import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../teams/data/club_repository.dart';
import '../../../teams/domain/models/club_model.dart';
import '../../../tournaments/data/club_team_registration_repository.dart';
import '../../../tournaments/domain/models/tournament_models.dart';
import '../../../tournaments/presentation/screens/club_team_registrations_screen.dart';

/// ES: Muestra datos oficiales del club y abre sus inscripciones privadas.
/// EN: Displays official club details and opens its private registrations.
class ClubAccountProfileSection extends StatefulWidget {
  /// ES: Enlaza la ficha con el catálogo administrado por la liga.
  /// EN: Connects the profile section to the league-managed club catalogue.
  const ClubAccountProfileSection({
    required this.clubId,
    required this.clubEmail,
    super.key,
  });

  final String clubId;
  final String clubEmail;

  @override
  State<ClubAccountProfileSection> createState() =>
      _ClubAccountProfileSectionState();
}

class _ClubAccountProfileSectionState extends State<ClubAccountProfileSection> {
  late Stream<ClubModel?>? _clubStream;

  @override
  void initState() {
    super.initState();
    _watchOfficialClub();
  }

  @override
  void didUpdateWidget(covariant ClubAccountProfileSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.clubId != widget.clubId) _watchOfficialClub();
  }

  void _watchOfficialClub() {
    _clubStream = widget.clubId.trim().isEmpty
        ? null
        : ClubRepository().watchClub(widget.clubId);
  }

  void _openRegistrations(String email) {
    if (email.trim().isEmpty) return;
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ClubTeamRegistrationsScreen(clubEmail: email),
      ),
    );
  }

  /// ES: Presenta representante y entrenador desde el registro oficial en vivo.
  /// EN: Shows the representative and coach from the live official record.
  @override
  Widget build(BuildContext context) {
    final stream = _clubStream;
    if (stream == null) return _buildSection(context, null);
    return StreamBuilder<ClubModel?>(
      stream: stream,
      builder: (context, snapshot) => _buildSection(
        context,
        snapshot.data,
        officialClubError: snapshot.hasError,
        loadingOfficialClub: !snapshot.hasData && !snapshot.hasError,
      ),
    );
  }

  Widget _buildSection(
    BuildContext context,
    ClubModel? club, {
    bool officialClubError = false,
    bool loadingOfficialClub = false,
  }) {
    final registrationEmail = club?.email.trim().isNotEmpty == true
        ? club!.email.trim()
        : widget.clubEmail.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        Text(
          'Información oficial del club',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        if (officialClubError)
          const Card(
            child: ListTile(
              title: Text('No se pudo cargar la información del club.'),
            ),
          )
        else if (loadingOfficialClub)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Center(child: CircularProgressIndicator()),
            ),
          )
        else if (widget.clubId.trim().isEmpty)
          const Card(
            child: ListTile(
              title: Text(
                'No se encontró el club oficial asociado a la cuenta.',
              ),
            ),
          )
        else if (club == null)
          const Card(
            child: ListTile(
              title: Text('El club asociado ya no existe en el catálogo.'),
            ),
          )
        else
          Card(
            margin: EdgeInsets.zero,
            child: Column(
              children: [
                _ClubInfoRow(label: 'Club', value: club.name),
                _ClubInfoRow(label: 'Correo del club', value: club.email),
                const Divider(height: 1),
                _ClubInfoRow(
                  label: 'Representante',
                  value: club.representativeName,
                ),
                _ClubInfoRow(
                  label: 'Documento del representante',
                  value: club.representativeDocument,
                ),
                _ClubInfoRow(
                  label: 'Correo del representante',
                  value: club.representativeEmail,
                ),
                const Divider(height: 1),
                _ClubInfoRow(label: 'Entrenador', value: club.coachName),
                _ClubInfoRow(
                  label: 'Documento del entrenador',
                  value: club.coachDocument,
                ),
                _ClubInfoRow(
                  label: 'Correo del entrenador',
                  value: club.coachEmail,
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        Text(
          'El representante y el entrenador son administrados únicamente por la liga.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        Text(
          'Planillas de torneos',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        _ClubRegistrationPreview(
          clubEmail: registrationEmail,
          onOpenAll: () => _openRegistrations(registrationEmail),
        ),
      ],
    );
  }
}

/// ES: Muestra las planillas del club y abre la pantalla para corregirlas.
/// EN: Previews club registrations and opens the screen to update them.
class _ClubRegistrationPreview extends StatefulWidget {
  const _ClubRegistrationPreview({
    required this.clubEmail,
    required this.onOpenAll,
  });

  final String clubEmail;
  final VoidCallback onOpenAll;

  @override
  State<_ClubRegistrationPreview> createState() =>
      _ClubRegistrationPreviewState();
}

class _ClubRegistrationPreviewState extends State<_ClubRegistrationPreview> {
  final _repository = ClubTeamRegistrationRepository();
  final Map<String, Future<Tournament?>> _tournaments = {};
  late Stream<QuerySnapshot<Map<String, dynamic>>> _registrationsStream;

  @override
  void initState() {
    super.initState();
    _watchRegistrations();
  }

  @override
  void didUpdateWidget(covariant _ClubRegistrationPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.clubEmail != widget.clubEmail) _watchRegistrations();
  }

  void _watchRegistrations() {
    _registrationsStream = _repository.watchByClubEmail(widget.clubEmail);
  }

  Future<Tournament?> _tournament(String tournamentId) => _tournaments
      .putIfAbsent(tournamentId, () => _repository.getTournament(tournamentId));

  @override
  Widget build(BuildContext context) {
    if (widget.clubEmail.isEmpty) {
      return const Card(
        child: ListTile(
          title: Text('No se encontró el correo oficial del club.'),
        ),
      );
    }

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _registrationsStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          final error = snapshot.error;
          final detail = error is FirebaseException
              ? ' (${error.code}) ${error.message ?? ''}'
              : ' ($error)';
          return Card(
            child: ListTile(
              title: Text('No se pudieron cargar las planillas$detail.'),
              subtitle: const Text(
                'Verifica que las reglas y los índices de Firestore estén publicados.',
              ),
              trailing: IconButton(
                onPressed: widget.onOpenAll,
                tooltip: 'Abrir mis planillas',
                icon: const Icon(Icons.open_in_new),
              ),
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }

        final registrations = snapshot.data!.docs;
        if (registrations.isEmpty) {
          return Card(
            child: ListTile(
              title: const Text('No hay planillas inscritas en torneos.'),
              trailing: IconButton(
                onPressed: widget.onOpenAll,
                tooltip: 'Abrir mis planillas',
                icon: const Icon(Icons.open_in_new),
              ),
            ),
          );
        }

        return Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              for (final registration in registrations)
                Builder(
                  builder: (context) {
                    final data = registration.data();
                    final tournamentId =
                        data['tournamentId']?.toString() ??
                        registration.reference.parent.parent?.id ??
                        '';
                    return ListTile(
                      leading: const Icon(Icons.groups_outlined),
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
                          '${tournamentSnapshot.data?.name ?? 'Torneo'} · '
                          '${_registrationStatus(data['status']?.toString() ?? '')}',
                        ),
                      ),
                      onTap: widget.onOpenAll,
                    );
                  },
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: widget.onOpenAll,
                    icon: const Icon(Icons.edit_note_outlined),
                    label: const Text(
                      'Ver planillas y corregir las rechazadas',
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  String _registrationStatus(String status) => switch (status.toLowerCase()) {
    'approved' => 'Aprobada',
    'rejected' => 'Rechazada · puedes corregir y reenviar',
    'pending' => 'Pendiente de revisión',
    _ => 'Estado no disponible',
  };
}

/// ES: Mantiene uniforme la presentación de un dato oficial del club.
/// EN: Keeps the presentation of each official club field consistent.
class _ClubInfoRow extends StatelessWidget {
  const _ClubInfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => ListTile(
    dense: true,
    title: Text(label),
    subtitle: Text(value.trim().isEmpty ? 'No registrado' : value),
  );
}
