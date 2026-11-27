import 'package:flutter/material.dart';

import '../../../teams/data/club_repository.dart';
import '../../../teams/domain/models/club_model.dart';
import '../../../tournaments/presentation/screens/club_team_registrations_screen.dart';

/// ES: Muestra datos oficiales del club y abre sus inscripciones privadas.
/// EN: Displays official club details and opens its private registrations.
class ClubAccountProfileSection extends StatelessWidget {
  /// ES: Enlaza la ficha con el catálogo administrado por la liga.
  /// EN: Connects the profile section to the league-managed club catalogue.
  const ClubAccountProfileSection({
    required this.clubId,
    required this.clubEmail,
    super.key,
  });

  final String clubId;
  final String clubEmail;

  /// ES: Presenta representante y entrenador desde el registro oficial en vivo.
  /// EN: Shows the representative and coach from the live official record.
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 16),
      Text(
        'Información oficial del club',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      const SizedBox(height: 8),
      if (clubId.isEmpty)
        const Card(
          child: ListTile(
            title: Text('No se encontró el club oficial asociado a la cuenta.'),
          ),
        )
      else
        StreamBuilder<ClubModel?>(
          stream: ClubRepository().watchClub(clubId),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Card(
                child: ListTile(
                  title: Text('No se pudo cargar la información del club.'),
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

            final club = snapshot.data;
            if (club == null) {
              return const Card(
                child: ListTile(
                  title: Text('El club asociado ya no existe en el catálogo.'),
                ),
              );
            }
            return Card(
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
            );
          },
        ),
      const SizedBox(height: 12),
      Text(
        'El representante y el entrenador son administrados únicamente por la liga.',
        style: Theme.of(context).textTheme.bodySmall,
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: clubEmail.trim().isEmpty
            ? null
            : () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => ClubTeamRegistrationsScreen(
                    clubEmail: clubEmail,
                  ),
                ),
              ),
        icon: const Icon(Icons.groups_outlined),
        label: const Text('Mis equipos inscritos'),
      ),
    ],
  );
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
