import 'package:flutter_test/flutter_test.dart';
import 'package:handplay_demo/features/tournaments/domain/match_leg_rules.dart';

void main() {
  test('requires a return leg for the same pair in a later matchday', () {
    final matches = [
      {
        'id': 'matchday-1',
        'homeTeamId': 'leopardos',
        'awayTeamId': 'barrios-unidos',
        'jornada': 1,
        'leg': 'ida',
        'status': 'scheduled',
      },
    ];

    expect(
      hasEarlierFirstLeg(
        matches: matches,
        homeTeamKeys: {'leopardos'},
        awayTeamKeys: {'barrios-unidos'},
        currentRound: 6,
      ),
      isTrue,
    );
  });

  test('does not require a return leg for the first scheduled fixture', () {
    final matches = [
      {
        'id': 'matchday-6',
        'homeTeamId': 'leopardos',
        'awayTeamId': 'barrios-unidos',
        'jornada': 6,
        'leg': 'vuelta',
        'status': 'scheduled',
      },
    ];

    expect(
      hasEarlierFirstLeg(
        matches: matches,
        homeTeamKeys: {'leopardos'},
        awayTeamKeys: {'barrios-unidos'},
        currentRound: 1,
      ),
      isFalse,
    );
  });

  test('excludes the match being edited when checking earlier fixtures', () {
    final matches = [
      {
        'id': 'matchday-1',
        'homeTeamId': 'leopardos',
        'awayTeamId': 'barrios-unidos',
        'jornada': 1,
        'leg': 'ida',
        'status': 'scheduled',
      },
    ];

    expect(
      hasEarlierFirstLeg(
        matches: matches,
        homeTeamKeys: {'leopardos'},
        awayTeamKeys: {'barrios-unidos'},
        currentRound: 6,
        excludedMatchId: 'matchday-1',
      ),
      isFalse,
    );
  });
}
