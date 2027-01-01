import 'package:flutter_test/flutter_test.dart';
import 'package:handplay_demo/features/auth/domain/player_profile_merger.dart';

void main() {
  group('PlayerProfileMerger', () {
    test('preserves target identity and roles while merging registrations', () {
      final merged = PlayerProfileMerger.merge(
        target: {
          'uid': 'new-account',
          'email': 'new@example.com',
          'roles': ['jugador'],
          'phone': '3001112233',
          'playerRegistrations': {
            'tournament-new': {'name': 'Target roster name'},
          },
        },
        sourceAccounts: [
          {
            'uid': 'temporary-account',
            'email': 'old@example.com',
            'roles': ['entrenador', 'admin'],
            'phone': '3009998877',
            'position': 'Extremo',
            'playerRegistrations': {
              'tournament-old': {'name': 'Old roster name'},
            },
          },
        ],
        rosterProfiles: [
          {
            'name': 'Planilla Name',
            'document': '123-45',
            'playerRegistrations': {
              'tournament-planilla': {'name': 'Planilla Name'},
            },
          },
        ],
        normalizedDocument: '12345',
      );

      expect(merged['uid'], 'new-account');
      expect(merged['email'], 'new@example.com');
      expect(merged['roles'], ['jugador']);
      expect(merged['phone'], '3001112233');
      expect(merged['position'], 'Extremo');
      expect(merged['displayName'], 'Planilla Name');
      expect(merged['normalizedDocument'], '12345');
      expect(
        (merged['playerRegistrations'] as Map).keys,
        containsAll([
          'tournament-new',
          'tournament-old',
          'tournament-planilla',
        ]),
      );
    });

    test('fills empty target fields from a source account', () {
      final merged = PlayerProfileMerger.merge(
        target: {
          'displayName': '',
          'roles': ['jugador'],
        },
        sourceAccounts: [
          {'displayName': 'Existing Name', 'shirtNumber': 14},
        ],
        rosterProfiles: const [],
        normalizedDocument: '98765',
      );

      expect(merged['displayName'], 'Existing Name');
      expect(merged['shirtNumber'], 14);
      expect(merged['roles'], ['jugador']);
    });
  });
}
