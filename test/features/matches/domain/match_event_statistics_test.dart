import 'package:flutter_test/flutter_test.dart';
import 'package:handplay_demo/features/matches/domain/match_event_statistics.dart';

void main() {
  group('MatchEventStatistics', () {
    const playerKey = '#7-Ana';
    final events = [
      {'type': 'goal', 'player': playerKey, 'team': 'home'},
      {'type': 'goal', 'player': playerKey, 'team': 'home'},
      {'type': 'goal', 'player': playerKey, 'team': 'away'},
      {'type': 'yellowCard', 'player': playerKey, 'team': 'home'},
    ];

    test('counts persisted goals for the matching player and team', () {
      expect(
        MatchEventStatistics.countPlayerEvents(
          events: events,
          playerKey: playerKey,
          type: 'goal',
          isHome: true,
        ),
        2,
      );
    });

    test('finds the latest matching goal to undo', () {
      expect(
        MatchEventStatistics.lastPlayerEventIndex(
          events: events,
          playerKey: playerKey,
          type: 'goal',
          isHome: true,
        ),
        1,
      );
    });

    test('supports events saved before team was included', () {
      expect(
        MatchEventStatistics.countPlayerEvents(
          events: [
            {'type': 'goal', 'player': playerKey},
          ],
          playerKey: playerKey,
          type: 'goal',
          isHome: false,
        ),
        1,
      );
    });
  });
}
