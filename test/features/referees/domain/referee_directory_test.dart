import 'package:flutter_test/flutter_test.dart';

import 'package:handplay_demo/features/referees/domain/referee_directory.dart';

void main() {
  test('links a referee directory profile to a coach login account', () {
    final directory = RefereeDirectory.fromProfiles([
      (
        id: 'julieth-uid',
        isUserAccount: true,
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
        isUserAccount: false,
        data: {
          'document': '12345',
          'displayName': 'Julieth Cano',
          'leagueReferee': true,
          'roles': ['arbitro'],
        },
      ),
      (
        id: 'player-uid',
        isUserAccount: true,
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
    expect(directory.options.single.accountIds, contains('julieth-uid'));
    expect(directory.canonicalId('league-referee-profile'), 'julieth-uid');
  });

  test('does not link referee profiles by email alone', () {
    final directory = RefereeDirectory.fromProfiles([
      (
        id: 'account-one',
        isUserAccount: true,
        data: {
          'document': '111',
          'email': 'shared@example.com',
          'roles': ['arbitro'],
        },
      ),
      (
        id: 'league-profile-two',
        isUserAccount: false,
        data: {
          'document': '222',
          'email': 'shared@example.com',
          'leagueReferee': true,
        },
      ),
    ]);

    expect(directory.options, hasLength(2));
    expect(
      directory.find('account-one')?.aliasIds,
      isNot(contains('league-profile-two')),
    );
  });

  test('does not link referee profiles by UID when documents differ', () {
    final directory = RefereeDirectory.fromProfiles([
      (
        id: 'account-one',
        isUserAccount: true,
        data: {
          'uid': 'shared-uid',
          'document': '111',
          'roles': ['arbitro'],
        },
      ),
      (
        id: 'league-profile-two',
        isUserAccount: false,
        data: {'uid': 'shared-uid', 'document': '222', 'leagueReferee': true},
      ),
    ]);

    expect(directory.options, hasLength(2));
    expect(directory.find('shared-uid'), isNull);
  });
}
