/// ES: Determina si existe una ida anterior para los equipos seleccionados.
/// EN: Determines whether an earlier first leg exists for the selected teams.
bool hasEarlierFirstLeg({
  required Iterable<Map<String, dynamic>> matches,
  required Set<String> homeTeamKeys,
  required Set<String> awayTeamKeys,
  required int? currentRound,
  String? excludedMatchId,
}) {
  const completedStatuses = {
    'finished',
    'finished_match',
    'completed',
    'complete',
    'finalized',
    'finalizado',
    'finalizada',
  };

  for (final match in matches) {
    if (excludedMatchId != null && match['id']?.toString() == excludedMatchId) {
      continue;
    }

    final status = match['status']?.toString().trim().toLowerCase();
    final isCompleted = completedStatuses.contains(status);
    final leg = match['leg']?.toString().trim().toLowerCase();
    if (leg != null && leg.isNotEmpty && leg != 'ida') continue;
    if (leg != 'ida' && !isCompleted) continue;

    final existingHome = _teamKeys(match, 'home');
    final existingAway = _teamKeys(match, 'away');
    final samePair =
        (homeTeamKeys.intersection(existingHome).isNotEmpty &&
            awayTeamKeys.intersection(existingAway).isNotEmpty) ||
        (homeTeamKeys.intersection(existingAway).isNotEmpty &&
            awayTeamKeys.intersection(existingHome).isNotEmpty);
    if (!samePair) continue;

    final existingRound = int.tryParse(
      (match['jornada'] ?? match['round'])?.toString() ?? '',
    );
    if (currentRound == null || existingRound == null) {
      if (isCompleted) return true;
      continue;
    }
    if (existingRound < currentRound) return true;
  }
  return false;
}

Set<String> _teamKeys(Map<String, dynamic> match, String side) {
  final isHome = side == 'home';
  return {
    for (final key in [
      match[isHome ? 'homeTeamId' : 'awayTeamId'],
      match[isHome ? 'homeTeam' : 'awayTeam'],
      match[isHome ? 'local' : 'visitante'],
      match[isHome ? 'homeTeamName' : 'awayTeamName'],
      match[isHome ? 'localName' : 'visitorName'],
    ])
      if (key != null && key.toString().isNotEmpty) key.toString(),
  };
}
