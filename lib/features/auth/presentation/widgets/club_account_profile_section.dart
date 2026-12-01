import 'package:flutter/material.dart';

import '../../../teams/data/club_repository.dart';
import '../../../teams/domain/models/club_model.dart';
import '../../../../shared/widgets/profile_information_section.dart';

/// ES: Muestra los datos oficiales del club administrados por la liga.
/// EN: Displays official club information managed by the league.
class ClubAccountProfileSection extends StatefulWidget {
  const ClubAccountProfileSection({required this.clubId, super.key});

  final String clubId;

  @override
  State<ClubAccountProfileSection> createState() =>
      _ClubAccountProfileSectionState();
}

class _ClubAccountProfileSectionState extends State<ClubAccountProfileSection> {
  Stream<ClubModel?>? _clubStream;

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

  @override
  Widget build(BuildContext context) {
    final stream = _clubStream;
    if (stream == null) {
      return const Card(
        child: ListTile(
          title: Text('No se encontró el club oficial asociado a la cuenta.'),
        ),
      );
    }

    return StreamBuilder<ClubModel?>(
      stream: stream,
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

        return ProfileInformationSection(
          title: 'Información oficial del club',
          description:
              'El representante y el entrenador son administrados únicamente por la liga.',
          items: [
            ProfileInformationItem(label: 'Club', value: club.name),
            ProfileInformationItem(label: 'Correo del club', value: club.email),
            ProfileInformationItem(
              label: 'Representante',
              value: club.representativeName,
            ),
            ProfileInformationItem(
              label: 'Documento del representante',
              value: club.representativeDocument,
            ),
            ProfileInformationItem(
              label: 'Correo del representante',
              value: club.representativeEmail,
            ),
            ProfileInformationItem(label: 'Entrenador', value: club.coachName),
            ProfileInformationItem(
              label: 'Documento del entrenador',
              value: club.coachDocument,
            ),
            ProfileInformationItem(
              label: 'Correo del entrenador',
              value: club.coachEmail,
            ),
          ],
        );
      },
    );
  }
}
