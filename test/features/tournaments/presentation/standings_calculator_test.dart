// ignore_for_file: subtype_of_sealed_class

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handplay_demo/features/tournaments/presentation/utils/standings_calculator.dart';
import 'package:mocktail/mocktail.dart';

class _MockTeamDocument extends Mock
    implements QueryDocumentSnapshot<Map<String, dynamic>> {}

class _MockMatchDocument extends Mock
    implements QueryDocumentSnapshot<Map<String, dynamic>> {}

void main() {
  test('standings count only first-phase matches', () {
    final registrations = [
      _team('team-a', 'Equipo A'),
      _team('team-b', 'Equipo B'),
    ];
    final matches = [
      _match('regular', {
        'phase': 1,
        'status': 'finished',
        'lineupStatus': 'approved',
        'homeTeamId': 'team-a',
        'awayTeamId': 'team-b',
        'finalHomeScore': 20,
        'finalAwayScore': 10,
      }),
      _match('semifinal', {
        'phase': 2,
        'status': 'finished',
        'lineupStatus': 'approved',
        'homeTeamId': 'team-b',
        'awayTeamId': 'team-a',
        'finalHomeScore': 50,
        'finalAwayScore': 1,
      }),
    ];

    final standings = calculateStandings(
      registrations: registrations,
      matches: matches,
    );

    expect(standings.first.teamId, 'team-a');
    expect(standings.first.points, 3);
    expect(standings.first.played, 1);
    expect(standings.last.points, 0);
    expect(standings.last.played, 1);
  });
}

_MockTeamDocument _team(String id, String name) {
  final document = _MockTeamDocument();
  when(() => document.id).thenReturn(id);
  when(
    () => document.data(),
  ).thenReturn({'teamName': name, 'status': 'approved'});
  return document;
}

_MockMatchDocument _match(String id, Map<String, dynamic> data) {
  final document = _MockMatchDocument();
  when(() => document.id).thenReturn(id);
  when(() => document.data()).thenReturn(data);
  return document;
}
