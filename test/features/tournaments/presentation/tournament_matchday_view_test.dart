import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handplay_demo/features/tournaments/domain/models/tournament_models.dart';
import 'package:handplay_demo/features/tournaments/presentation/widgets/tournament_matchday_view.dart';

void main() {
  testWidgets('calendar groups matches from different rounds by day', (
    tester,
  ) async {
    final tournament = Tournament(
      id: 'tournament-1',
      adminId: 'admin-1',
      name: 'Liga',
      status: 'active',
      startDate: null,
      endDate: null,
      format: 'todos_contra_todos',
      categories: const [],
      teamLimit: 4,
      minPlayersPerTeam: 1,
      maxPlayersPerTeam: 20,
      publicRegistration: false,
      registrationDeadline: null,
      phaseDurations: const {},
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TournamentMatchdayView(
              tournament: tournament,
              canManage: false,
              groupByCalendarDay: true,
              matches: [
                _match(
                  round: 1,
                  date: DateTime(2026, 3, 14, 9),
                  home: 'Local primera ronda',
                ),
                _match(
                  round: 2,
                  date: DateTime(2026, 3, 14, 15),
                  home: 'Local segunda ronda',
                ),
                _match(
                  round: 3,
                  date: DateTime(2026, 3, 15, 9),
                  home: 'Local día siguiente',
                ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.text('Local primera ronda'), findsOneWidget);
    expect(find.text('Local segunda ronda'), findsOneWidget);
    expect(find.text('Local día siguiente'), findsNothing);

    final chip = tester.widget<ChoiceChip>(find.byType(ChoiceChip).first);
    expect((chip.label as Text).data, endsWith('· 2'));
  });

  testWidgets('global calendar shows every date and tournament phase', (
    tester,
  ) async {
    final tournament = Tournament(
      id: 'tournament-1',
      adminId: 'admin-1',
      name: 'Liga',
      status: 'active',
      startDate: null,
      endDate: null,
      format: 'todos_contra_todos',
      categories: const [],
      teamLimit: 4,
      minPlayersPerTeam: 1,
      maxPlayersPerTeam: 20,
      publicRegistration: false,
      registrationDeadline: null,
      phaseDurations: const {},
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TournamentMatchdayView(
              tournament: tournament,
              canManage: false,
              showAllCalendarMatches: true,
              matches: [
                _match(
                  round: 1,
                  date: DateTime(2026, 3, 14, 9),
                  home: 'Partido de primera fase',
                ),
                {
                  ..._match(
                    round: 2,
                    date: DateTime(2026, 3, 15, 9),
                    home: 'Partido de segunda fase',
                  ),
                  'phase': 2,
                },
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.text('Partido de primera fase'), findsOneWidget);
    expect(find.text('Partido de segunda fase'), findsOneWidget);
    expect(find.byType(DropdownButtonFormField<int>), findsNothing);
    expect(find.byType(ChoiceChip), findsNothing);
  });
}

Map<String, dynamic> _match({
  required int round,
  required DateTime date,
  required String home,
}) => {
  'id': 'match-$round',
  'phase': 1,
  'round': round,
  'scheduledAt': date,
  'status': 'scheduled',
  'homeTeamName': home,
  'awayTeamName': 'Visitante $round',
  'homeScore': 0,
  'awayScore': 0,
};
