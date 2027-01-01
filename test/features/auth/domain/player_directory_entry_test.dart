import 'package:flutter_test/flutter_test.dart';
import 'package:handplay_demo/features/auth/domain/player_directory_entry.dart';

void main() {
  group('PlayerDirectoryEntry', () {
    test('converts every team roster player into a directory record', () {
      final records = PlayerDirectoryRecord.fromTeamRegistration(
        tournamentId: 'tournament-1',
        registrationId: 'team-1',
        registration: {
          'teamName': 'Handball Club',
          'clubName': 'Club del Norte',
          'category': 'Juvenil',
          'status': 'pending',
          'players': [
            {
              'name': 'Ana Pérez',
              'document': '12345',
              'number': '7',
              'position': 'Extremo',
            },
            {'name': 'Luis Díaz', 'document': '98765', 'number': '9'},
          ],
        },
      );

      expect(records, hasLength(2));
      expect(records.first.data['displayName'], 'Ana Pérez');
      expect(records.first.data['document'], '12345');
      expect(records.first.data['teamName'], 'Handball Club');
      expect(records.first.data['registrationStatus'], 'pending');
      expect(
        PlayerDirectoryEntry.group(records).map((player) => player.name),
        containsAll(['Ana Pérez', 'Luis Díaz']),
      );
    });

    test('groups account and roster records by document and linked uid', () {
      final entries = PlayerDirectoryEntry.group([
        PlayerDirectoryRecord(
          collection: 'users',
          id: 'real-account',
          data: {
            'displayName': 'Ana Pérez',
            'document': '123-45',
            'email': 'ana@example.com',
            'roles': ['jugador'],
          },
        ),
        PlayerDirectoryRecord(
          collection: 'users',
          id: 'temporary-account',
          data: {
            'displayName': 'Ana roster name',
            'document': '12345',
            'mergedIntoUid': 'real-account',
            'roles': ['jugador'],
          },
        ),
        PlayerDirectoryRecord(
          collection: 'profile_directory',
          id: 'document_12345',
          data: {
            'leagueName': 'Ana roster name',
            'playerRegistrations': {
              'league-season': {'teamName': 'Handball Club'},
            },
          },
        ),
      ]);

      expect(entries, hasLength(1));
      expect(entries.single.name, 'Ana Pérez');
      expect(entries.single.document, '123-45');
      expect(entries.single.email, 'ana@example.com');
      expect(entries.single.team, 'Handball Club');
      expect(entries.single.records, hasLength(3));
    });

    test('includes roster-only profiles and excludes non-player profiles', () {
      final entries = PlayerDirectoryEntry.group([
        PlayerDirectoryRecord(
          collection: 'profile_directory',
          id: 'document_98765',
          data: {
            'leagueName': 'Jugador sin cuenta',
            'playerRegistrations': {
              'tournament-1': {'position': 'Extremo'},
            },
          },
        ),
        PlayerDirectoryRecord(
          collection: 'users',
          id: 'coach-account',
          data: {
            'displayName': 'Entrenador',
            'roles': ['entrenador'],
          },
        ),
      ]);

      expect(entries, hasLength(1));
      expect(entries.single.name, 'Jugador sin cuenta');
      expect(entries.single.document, '98765');
    });
  });
}
