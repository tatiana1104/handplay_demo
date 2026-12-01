import 'package:flutter_test/flutter_test.dart';

import 'package:handplay_demo/features/referees/domain/referee_directory.dart';

void main() {
  test('links a referee directory profile to a coach login account', () {
    final directory = RefereeDirectory.fromProfiles([
      (
        id: 'julieth-uid',
        data: {
          'uid': 'julieth-uid',
          'document': '',
          'documentNumber': '12345',
          'displayName': 'Julieth Cano',
          'roles': ['entrenador'],
          'createdAt': DateTime.now(),
        },
      ),
      (
        id: 'league-referee-profile',
        data: {
          'document': '12345',
          'displayName': 'Julieth Cano',
          'leagueReferee': true,
          'roles': ['arbitro'],
        },
      ),
      (
        id: 'player-uid',
        data: {
          'document': '67890',
          'roles': ['jugador'],
        },
      ),
    ]);

    expect(directory.options, hasLength(1));
    expect(directory.options.single.id, 'julieth-uid');
    expect(
      directory.options.single.aliasIds,
      containsAll(['julieth-uid', 'league-referee-profile']),
    );
    expect(directory.canonicalId('league-referee-profile'), 'julieth-uid');
  });
}
