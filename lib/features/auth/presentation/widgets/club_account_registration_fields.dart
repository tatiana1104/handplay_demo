import 'package:flutter/material.dart';

import '../../../teams/domain/models/club_model.dart';

class ClubAccountRegistrationFields extends StatelessWidget {
  const ClubAccountRegistrationFields({
    required this.lookupInProgress,
    required this.onSearch,
    this.existingClub,
    this.lookupError,
    super.key,
  });

  final bool lookupInProgress;
  final VoidCallback onSearch;
  final ClubModel? existingClub;
  final String? lookupError;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Usa el correo oficial registrado por el administrador de liga. '
          'El nombre del club y los datos del representante los gestiona la liga. '
          'Solo se pueden crear cuentas para clubes que ya estén en el catálogo.',
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: lookupInProgress ? null : onSearch,
          icon: lookupInProgress
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.search),
          label: Text(
            existingClub == null
                ? 'Buscar club registrado por correo'
                : 'Club registrado encontrado',
          ),
        ),
        if (lookupError != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(lookupError!, style: TextStyle(color: colors.error)),
          ),
        if (existingClub != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Datos existentes del club',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(existingClub!.name),
                  if (existingClub!.email.isNotEmpty)
                    Text('Correo del club: ${existingClub!.email}'),
                  if (existingClub!.coachName.isNotEmpty)
                    Text('Entrenador: ${existingClub!.coachName}'),
                  if (existingClub!.coachDocument.isNotEmpty)
                    Text('Documento: ${existingClub!.coachDocument}'),
                  if (existingClub!.coachEmail.isNotEmpty)
                    Text('Correo del entrenador: ${existingClub!.coachEmail}'),
                  if (existingClub!.assistantName.isNotEmpty)
                    Text('Asistente: ${existingClub!.assistantName}'),
                  if (existingClub!.assistantDocument.isNotEmpty)
                    Text(
                      'Documento del asistente: ${existingClub!.assistantDocument}',
                    ),
                  if (existingClub!.assistantEmail.isNotEmpty)
                    Text(
                      'Correo del asistente: ${existingClub!.assistantEmail}',
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
