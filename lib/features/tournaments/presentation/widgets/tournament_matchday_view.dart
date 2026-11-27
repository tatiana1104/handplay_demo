import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../domain/models/tournament_models.dart';
import 'tournament_match_card.dart';

class TournamentMatchdayView extends StatefulWidget {
  const TournamentMatchdayView({
    required this.tournament,
    required this.matches,
    required this.canManage,
    this.groupByCalendarDay = false,
    this.showAllCalendarMatches = false,
    super.key,
  });

  final Tournament tournament;
  final List<Map<String, dynamic>> matches;
  final bool canManage;
  final bool groupByCalendarDay;
  final bool showAllCalendarMatches;

  @override
  State<TournamentMatchdayView> createState() => _TournamentMatchdayViewState();
}

class _TournamentMatchdayViewState extends State<TournamentMatchdayView> {
  int? _selectedPhase;
  int? _selectedRound;

  List<int> get _phases =>
      widget.matches.map(_phaseNumber).toSet().toList()..sort();

  List<Map<String, dynamic>> get _phaseMatches => widget.matches
      .where((match) => _phaseNumber(match) == _selectedPhase)
      .toList();

  List<int> get _rounds =>
      _phaseMatches.map(_roundNumber).whereType<int>().toSet().toList()..sort();

  List<String> get _calendarDays =>
      _phaseMatches.map(_calendarDayKey).toSet().toList()..sort((a, b) {
        if (a == 'unscheduled') return 1;
        if (b == 'unscheduled') return -1;
        return a.compareTo(b);
      });

  List<Map<String, dynamic>> get _visibleMatches {
    final matches = _phaseMatches.where((match) {
      if (widget.groupByCalendarDay) {
        return _calendarDayKey(match) == _selectedCalendarDay;
      }
      final round = _roundNumber(match);
      return _selectedRound == null || round == _selectedRound;
    }).toList();
    matches.sort(_compareMatches);
    return matches;
  }

  @override
  void didUpdateWidget(covariant TournamentMatchdayView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_phases.contains(_selectedPhase)) {
      _selectedPhase = _phases.isEmpty ? null : _phases.first;
      _selectedRound = null;
      _selectedCalendarDay = null;
    } else if (_selectedRound != null && !_rounds.contains(_selectedRound)) {
      _selectedRound = null;
    }
    if (!_calendarDays.contains(_selectedCalendarDay)) {
      _selectedCalendarDay = null;
    }
  }

  String? _selectedCalendarDay;

  @override
  Widget build(BuildContext context) {
    final phases = _phases;
    if (phases.isEmpty) return const SizedBox.shrink();
    _selectedPhase ??= phases.first;
    final rounds = _rounds;
    final calendarDays = _calendarDays;
    if (widget.groupByCalendarDay) {
      _selectedCalendarDay ??= calendarDays.isEmpty ? null : calendarDays.first;
    } else {
      _selectedRound ??= rounds.isEmpty ? null : rounds.first;
    }
    final selectedMatches = widget.showAllCalendarMatches
        ? (List<Map<String, dynamic>>.of(widget.matches)..sort(_compareMatches))
        : _visibleMatches;
    final summary = widget.showAllCalendarMatches
        ? null
        : _RoundSummary.fromMatches(selectedMatches);
    final colors = Theme.of(context).colorScheme;
    final matchesByDay = <String, List<Map<String, dynamic>>>{};
    if (widget.showAllCalendarMatches) {
      for (final match in selectedMatches) {
        matchesByDay.putIfAbsent(_calendarDayKey(match), () => []).add(match);
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'PARTIDOS',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: colors.primary,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.1,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        if (!widget.showAllCalendarMatches)
          DropdownButtonFormField<int>(
            initialValue: _selectedPhase,
            decoration: const InputDecoration(
              labelText: 'Fase',
              prefixIcon: Icon(Icons.emoji_events_outlined),
              border: OutlineInputBorder(),
              contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            ),
            items: [
              for (final phase in phases)
                DropdownMenuItem(
                  value: phase,
                  child: Text(_phaseLabel(phase, _phaseMatchesFor(phase))),
                ),
            ],
            onChanged: (phase) {
              if (phase == null) return;
              setState(() {
                _selectedPhase = phase;
                _selectedRound = null;
                _selectedCalendarDay = null;
              });
            },
          ),
        if (!widget.showAllCalendarMatches &&
            widget.groupByCalendarDay &&
            calendarDays.isNotEmpty) ...[
          const SizedBox(height: 12),
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: calendarDays.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final day = calendarDays[index];
                final selected = _selectedCalendarDay == day;
                final games = _phaseMatches
                    .where((match) => _calendarDayKey(match) == day)
                    .length;
                return ChoiceChip(
                  label: Text('${_calendarDayLabel(context, day)} · $games'),
                  selected: selected,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _selectedCalendarDay = day),
                  labelStyle: TextStyle(
                    color: selected ? colors.onPrimary : colors.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                  selectedColor: colors.primary,
                  side: BorderSide(
                    color: selected ? colors.primary : colors.outlineVariant,
                  ),
                  shape: const StadiumBorder(),
                );
              },
            ),
          ),
        ] else if (!widget.showAllCalendarMatches && rounds.isNotEmpty) ...[
          const SizedBox(height: 12),
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: rounds.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final round = rounds[index];
                final selected = _selectedRound == round;
                return ChoiceChip(
                  label: Text('$round.ª Jornada'),
                  selected: selected,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _selectedRound = round),
                  labelStyle: TextStyle(
                    color: selected ? colors.onPrimary : colors.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                  selectedColor: colors.primary,
                  side: BorderSide(
                    color: selected ? colors.primary : colors.outlineVariant,
                  ),
                  shape: const StadiumBorder(),
                );
              },
            ),
          ),
        ],
        const SizedBox(height: 14),
        if (summary case final roundSummary?) ...[
          _RoundStats(summary: roundSummary),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(bottom: 8),
            leading: Icon(Icons.emoji_events_outlined, color: colors.primary),
            title: const Text(
              'Estadísticas de la fecha',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            children: [_RoundStatsDetails(summary: roundSummary)],
          ),
        ],
        const Divider(height: 1),
        if (selectedMatches.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 30),
            child: Text(
              'No hay partidos en esta fecha.',
              textAlign: TextAlign.center,
            ),
          )
        else if (widget.showAllCalendarMatches)
          for (final entry in matchesByDay.entries) ...[
            Padding(
              padding: const EdgeInsets.only(top: 14, bottom: 4),
              child: Text(
                _calendarDayLabel(context, entry.key),
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: colors.primary,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            for (final match in entry.value)
              TournamentMatchCard(
                tournament: widget.tournament,
                match: match,
                canManage: widget.canManage,
              ),
          ]
        else
          for (final match in selectedMatches)
            TournamentMatchCard(
              tournament: widget.tournament,
              match: match,
              canManage: widget.canManage,
            ),
      ],
    );
  }

  List<Map<String, dynamic>> _phaseMatchesFor(int phase) =>
      widget.matches.where((match) => _phaseNumber(match) == phase).toList();

  int _compareMatches(Map<String, dynamic> a, Map<String, dynamic> b) {
    final byDate = (_matchDate(a) ?? DateTime(9999)).compareTo(
      _matchDate(b) ?? DateTime(9999),
    );
    if (byDate != 0) return byDate;
    return (_roundNumber(a) ?? 0).compareTo(_roundNumber(b) ?? 0);
  }
}

class _RoundSummary {
  const _RoundSummary({
    required this.games,
    required this.draws,
    required this.goals,
    required this.averageGoals,
    required this.completed,
  });

  final int games;
  final int draws;
  final int goals;
  final double averageGoals;
  final int completed;

  factory _RoundSummary.fromMatches(List<Map<String, dynamic>> matches) {
    var goals = 0;
    var draws = 0;
    var completed = 0;
    for (final match in matches) {
      final home = _score(match['finalHomeScore'] ?? match['homeScore']);
      final away = _score(match['finalAwayScore'] ?? match['awayScore']);
      goals += home + away;
      if (_isCompleted(match)) {
        completed++;
        if (home == away) draws++;
      }
    }
    return _RoundSummary(
      games: matches.length,
      draws: draws,
      goals: goals,
      averageGoals: matches.isEmpty ? 0 : goals / matches.length,
      completed: completed,
    );
  }
}

class _RoundStats extends StatelessWidget {
  const _RoundStats({required this.summary});

  final _RoundSummary summary;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Row(
      children: [
        _StatValue(value: '${summary.games}', label: 'JUEGOS'),
        _StatValue(value: '${summary.draws}', label: 'EMPATES'),
        _StatValue(value: '${summary.goals}', label: 'GOLES'),
        _StatValue(
          value: summary.averageGoals.toStringAsFixed(1),
          label: 'PROMEDIO DE GOLES',
          last: true,
        ),
      ],
    ),
  );
}

class _StatValue extends StatelessWidget {
  const _StatValue({
    required this.value,
    required this.label,
    this.last = false,
  });

  final String value;
  final String label;
  final bool last;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Container(
      decoration: BoxDecoration(
        border: last
            ? null
            : Border(
                right: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: Column(
        children: [
          FittedBox(
            child: Text(
              value,
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
              letterSpacing: .5,
            ),
          ),
        ],
      ),
    ),
  );
}

class _RoundStatsDetails extends StatelessWidget {
  const _RoundStatsDetails({required this.summary});

  final _RoundSummary summary;

  @override
  Widget build(BuildContext context) {
    final pending = summary.games - summary.completed;
    return Card(
      margin: EdgeInsets.zero,
      child: Column(
        children: [
          _StatDetailRow(
            label: 'Partidos finalizados',
            value: '${summary.completed}',
          ),
          const Divider(height: 1),
          _StatDetailRow(label: 'Partidos pendientes', value: '$pending'),
          const Divider(height: 1),
          _StatDetailRow(label: 'Goles registrados', value: '${summary.goals}'),
          const Divider(height: 1),
          _StatDetailRow(label: 'Empates', value: '${summary.draws}'),
        ],
      ),
    );
  }
}

class _StatDetailRow extends StatelessWidget {
  const _StatDetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => ListTile(
    dense: true,
    title: Text(label),
    trailing: Text(value, style: const TextStyle(fontWeight: FontWeight.w800)),
  );
}

int _phaseNumber(Map<String, dynamic> match) {
  final value = match['phase'] ?? match['phaseNumber'];
  if (value is num) return value.toInt();
  final parsed = int.tryParse(value?.toString() ?? '');
  if (parsed != null) return parsed;
  final stage = (match['stage'] ?? match['phaseName'] ?? value)
      ?.toString()
      .toLowerCase();
  if (stage?.contains('semi') == true) return 2;
  if (stage?.contains('final') == true || stage?.contains('tercer') == true) {
    return 3;
  }
  return 1;
}

int? _roundNumber(Map<String, dynamic> match) {
  final value = match['jornada'] ?? match['round'];
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '');
}

String _phaseLabel(int phase, List<Map<String, dynamic>> matches) {
  final stage = matches
      .map((match) => (match['stage'] ?? match['phaseName'])?.toString())
      .whereType<String>()
      .firstWhere((value) => value.trim().isNotEmpty, orElse: () => '');
  if (phase == 1) return '1.ª Fase';
  if (phase == 2) return 'Semifinales';
  final normalizedStage = stage.toLowerCase();
  if (normalizedStage.contains('tercer') || normalizedStage.contains('third')) {
    return 'Final y tercer puesto';
  }
  return 'Final';
}

String _calendarDayKey(Map<String, dynamic> match) {
  final date = _matchDate(match)?.toLocal();
  if (date == null) return 'unscheduled';
  return '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
}

String _calendarDayLabel(BuildContext context, String key) {
  if (key == 'unscheduled') return 'Sin fecha';
  final date = DateTime.tryParse(key);
  if (date == null) return key;
  return MaterialLocalizations.of(context).formatMediumDate(date);
}

DateTime? _matchDate(Map<String, dynamic> match) {
  final value = match['scheduledAt'] ?? match['date'] ?? match['fecha'];
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  if (value is String) return DateTime.tryParse(value);
  return null;
}

int _score(Object? value) {
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

bool _isCompleted(Map<String, dynamic> match) => const {
  'finished',
  'finished_match',
  'completed',
  'complete',
  'finalizado',
  'finalizada',
}.contains(match['status']?.toString().trim().toLowerCase());
