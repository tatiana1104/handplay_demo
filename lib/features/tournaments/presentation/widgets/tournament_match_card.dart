import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/route_names.dart';
import '../../../matches/presentation/widgets/match_status_label.dart';
import '../../domain/models/tournament_models.dart';
import '../screens/tournament_match_form_screen.dart';

class TournamentMatchCard extends StatelessWidget {
  const TournamentMatchCard({
    required this.tournament,
    required this.match,
    required this.canManage,
    super.key,
  });

  final Tournament tournament;
  final Map<String, dynamic> match;
  final bool canManage;

  @override
  Widget build(BuildContext context) {
    final homeName = _firstText(match, [
      'homeTeamName',
      'localName',
      'homeTeam',
      'local',
    ], fallback: 'Equipo local');
    final awayName = _firstText(match, [
      'awayTeamName',
      'visitorName',
      'awayTeam',
      'visitante',
    ], fallback: 'Equipo visitante');
    final homeColor = _teamColor(
      match['homeTeamColor'] ?? match['homeColor'],
      Colors.indigo,
    );
    final awayColor = _teamColor(
      match['awayTeamColor'] ?? match['awayColor'],
      Colors.deepOrange,
    );
    final status = match['status']?.toString() ?? 'scheduled';
    final finished = _isCompleted(status);
    final homeScore = _score(match['finalHomeScore'] ?? match['homeScore']);
    final awayScore = _score(match['finalAwayScore'] ?? match['awayScore']);
    final date = _matchDate(match);
    final venue = _firstText(match, [
      'venue',
      'sede',
      'cancha',
    ], fallback: 'Sede por definir');

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 7),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          InkWell(
            onTap: () => context.push(
              RouteNames.liveMatch,
              extra: {
                ...match,
                'id': match['id']?.toString() ?? '',
                'tournamentId': tournament.id,
              },
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 14, 10, 10),
              child: Column(
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: _MatchTeam(
                          name: homeName,
                          logo: _firstText(match, [
                            'homeTeamLogo',
                            'homeLogo',
                            'localLogo',
                          ]),
                          color: homeColor,
                        ),
                      ),
                      const SizedBox(width: 6),
                      SizedBox(
                        width: 116,
                        child: Column(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: matchStatusColor(
                                  context,
                                  status,
                                ).withValues(alpha: .13),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                matchStatusLabel(status).toUpperCase(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: matchStatusColor(context, status),
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: .5,
                                ),
                              ),
                            ),
                            const SizedBox(height: 7),
                            FittedBox(
                              child: Text(
                                finished || homeScore > 0 || awayScore > 0
                                    ? '$homeScore  :  $awayScore'
                                    : 'VS',
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineMedium
                                    ?.copyWith(
                                      fontWeight: FontWeight.w900,
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onSurface,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _MatchTeam(
                          name: awayName,
                          logo: _firstText(match, [
                            'awayTeamLogo',
                            'awayLogo',
                            'visitorLogo',
                          ]),
                          color: awayColor,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      if (date != null)
                        _MatchMeta(
                          icon: Icons.calendar_today_outlined,
                          label: _dateLabel(context, date),
                        )
                      else
                        const _MatchMeta(
                          icon: Icons.event_outlined,
                          label: 'Fecha por definir',
                        ),
                      const Text('·'),
                      _MatchMeta(
                        icon: Icons.location_on_outlined,
                        label: venue,
                      ),
                    ],
                  ),
                  if (match['stage'] != null ||
                      match['group'] != null ||
                      match['leg'] != null) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 6,
                      children: [
                        if (match['stage'] != null)
                          _MatchTag(label: _stageLabel(match['stage'])),
                        if (match['group'] != null)
                          _MatchTag(label: 'Grupo ${match['group']}'),
                        if (match['leg'] != null)
                          _MatchTag(label: match['leg'].toString()),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (canManage) const Divider(height: 1) else const SizedBox.shrink(),
          if (canManage)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => TournamentMatchFormScreen(
                          tournament: tournament,
                          match: match,
                          matchId: match['id']?.toString(),
                        ),
                      ),
                    ),
                    icon: const Icon(Icons.edit_outlined, size: 17),
                    label: const Text('Editar'),
                  ),
                  TextButton.icon(
                    onPressed: () => _confirmDelete(context),
                    icon: const Icon(Icons.delete_outline, size: 17),
                    label: const Text('Eliminar'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Eliminar partido'),
        content: const Text('Esta acción no se puede deshacer.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await FirebaseFirestore.instance
          .collection('tournaments')
          .doc(tournament.id)
          .collection('matches')
          .doc(match['id']?.toString())
          .delete();
    } on FirebaseException catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No se pudo eliminar el partido: ${error.code}'),
        ),
      );
    }
  }
}

class _MatchTeam extends StatelessWidget {
  const _MatchTeam({
    required this.name,
    required this.logo,
    required this.color,
  });

  final String name;
  final String logo;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      _TeamLogo(url: logo, color: color, name: name),
      const SizedBox(height: 7),
      Text(
        name,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: Theme.of(
          context,
        ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
      ),
    ],
  );
}

class _TeamLogo extends StatelessWidget {
  const _TeamLogo({required this.url, required this.color, required this.name});

  final String url;
  final Color color;
  final String name;

  @override
  Widget build(BuildContext context) {
    final image = url.trim();
    if (image.isNotEmpty) {
      return SizedBox(
        width: 48,
        height: 48,
        child: Image.network(
          image,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => _fallback(context),
        ),
      );
    }
    return _fallback(context);
  }

  Widget _fallback(BuildContext context) => CircleAvatar(
    radius: 24,
    backgroundColor: color.withValues(alpha: .15),
    foregroundColor: color,
    child: Text(
      name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase(),
      style: const TextStyle(fontWeight: FontWeight.w800),
    ),
  );
}

class _MatchMeta extends StatelessWidget {
  const _MatchMeta({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(
        icon,
        size: 13,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
      const SizedBox(width: 3),
      Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    ],
  );
}

class _MatchTag extends StatelessWidget {
  const _MatchTag({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Chip(
    label: Text(label),
    visualDensity: VisualDensity.compact,
    padding: EdgeInsets.zero,
    labelStyle: Theme.of(context).textTheme.labelSmall,
  );
}

String _firstText(
  Map<String, dynamic> match,
  List<String> fields, {
  String fallback = '',
}) {
  for (final field in fields) {
    final value = match[field]?.toString().trim() ?? '';
    if (value.isNotEmpty) return value;
  }
  return fallback;
}

DateTime? _matchDate(Map<String, dynamic> match) {
  final value = match['scheduledAt'] ?? match['date'] ?? match['fecha'];
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  if (value is String) return DateTime.tryParse(value);
  return null;
}

String _dateLabel(BuildContext context, DateTime date) {
  final local = date.toLocal();
  final day = MaterialLocalizations.of(context).formatShortDate(local);
  final time = MaterialLocalizations.of(
    context,
  ).formatTimeOfDay(TimeOfDay.fromDateTime(local));
  return '$day · $time';
}

int _score(Object? value) {
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

bool _isCompleted(String status) => const {
  'finished',
  'finished_match',
  'completed',
  'complete',
  'finalizado',
  'finalizada',
}.contains(status.trim().toLowerCase());

String _stageLabel(Object? value) => switch (value?.toString().toLowerCase()) {
  'semifinal' || 'semifinals' => 'Semifinal',
  'third_place' || 'tercer_puesto' => 'Tercer puesto',
  'final' => 'Final',
  _ => value?.toString() ?? '',
};

Color _teamColor(Object? value, Color fallback) {
  if (value is int) return Color(value);
  if (value is String) {
    final normalized = value.replaceFirst('#', '');
    final parsed = int.tryParse(normalized, radix: 16);
    if (parsed != null) {
      return Color(normalized.length <= 6 ? 0xFF000000 | parsed : parsed);
    }
  }
  return fallback;
}
