import 'package:flutter_test/flutter_test.dart';
import 'package:handplay_demo/features/tournaments/data/public_team_projection.dart';

void main() {
  group('buildApprovedTeamProjection', () {
    test('includes coach name and keeps private coach details out', () {
      final projection = buildApprovedTeamProjection(
        registrationId: 'registration-1',
        registration: {
          'teamName': 'Leones',
          'coachName': '  Ana Entrenadora ',
          'coachDocument': '123456',
          'coachEmail': 'ana@example.com',
          'coachPhone': '555123',
          'assistantName': 'Carlos Asistente',
          'players': [
            {
              'name': 'Jugador',
              'number': '7',
              'document': '987654',
              'email': 'player@example.com',
            },
          ],
        },
        updatedAt: 'timestamp',
      );

      expect(projection['coachName'], 'Ana Entrenadora');
      expect(projection['assistantName'], 'Carlos Asistente');
      expect(projection, isNot(contains('coachDocument')));
      expect(projection, isNot(contains('coachEmail')));
      expect(projection, isNot(contains('coachPhone')));
      expect(projection['players'], [
        {'name': 'Jugador', 'number': '7'},
      ]);
      expect(projection['status'], 'approved');
    });

    test('uses the director técnico alias when coachName is absent', () {
      final projection = buildApprovedTeamProjection(
        registrationId: 'registration-2',
        registration: {'directorTecnico': 'Luis DT'},
        updatedAt: 'timestamp',
      );

      expect(projection['coachName'], 'Luis DT');
    });
  });
}
