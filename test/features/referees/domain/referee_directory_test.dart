import 'package:flutter_test/flutter_test.dart';

import 'package:handplay_demo/features/referees/domain/referee_directory.dart';

void main() {
  test('matches identity documents regardless of punctuation or case', () {
    final directory = RefereeDirectory.fromProfiles([
      (id: 'account', isUserAccount: true, data: {'document': '1.234-AB'}),
      (
        id: 'league-profile',
        isUserAccount: false,
        data: {'documentNumber': '1234 ab', 'leagueReferee': true},
      ),
    ]);

    expect(directory.options, hasLength(1));
    expect(directory.options.single.accountIds, contains('account'));
    expect(
      directory.options.single.aliasIds,
      containsAll(['account', 'league-profile']),
    );
  });

  test('does not match an account with contradictory document fields', () {
    expect(
      RefereeDirectory.matchesDocument({
        'document': '12345',
        'documentNumber': '67890',
      }, '12345'),
      isFalse,
    );
    expect(RefereeDirectory.isDirectoryProfileId('document_12345'), isTrue);
    expect(RefereeDirectory.isDirectoryProfileId('auth-user-uid'), isFalse);
  });

  test('keeps roster directory profiles when linking an existing account', () {
    final directory = RefereeDirectory.fromProfiles([
      (
        id: 'auth-user-uid',
        isUserAccount: true,
        data: {'uid': 'auth-user-uid', 'document': '12345'},
      ),
      (
        id: 'document_12345',
        isUserAccount: false,
        data: {
          'document': '12345',
          'roles': ['jugador', 'entrenador', 'arbitro'],
          'playerRegistrations': {
            'tournament-registration': {'shirtNumber': '8'},
          },
        },
      ),
    ]);

    expect(directory.options, hasLength(1));
    expect(directory.options.single.accountIds, contains('auth-user-uid'));
    expect(directory.options.single.aliasIds, contains('document_12345'));
  });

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
