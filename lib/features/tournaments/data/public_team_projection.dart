Map<String, dynamic> buildApprovedTeamProjection({
  required String registrationId,
  required Map<String, dynamic> registration,
  required Object updatedAt,
}) {
  final rawPlayers = registration['players'];
  final players = rawPlayers is List
      ? rawPlayers.whereType<Map>().map((player) {
          final playerData = Map<String, dynamic>.from(player);
          return <String, dynamic>{
            for (final field in [
              'name',
              'number',
              'position',
              'gender',
              'club',
            ])
              if (playerData[field] != null) field: playerData[field],
          };
        }).toList()
      : <Map<String, dynamic>>[];

  return {
    'registrationId': registrationId,
    'teamName': registration['teamName']?.toString() ?? '',
    'clubName': registration['clubName']?.toString() ?? '',
    'clubs': registration['clubs'] is List
        ? registration['clubs']
        : const <String>[],
    'category': registration['category'],
    'uniformColor': registration['uniformColor'],
    'coachName': _coachName(registration),
    'assistantName': registration['assistantName']?.toString() ?? '',
    'playerCount': players.length,
    'players': players,
    'status': 'approved',
    'updatedAt': updatedAt,
  };
}

String _coachName(Map<String, dynamic> registration) {
  for (final field in ['coachName', 'directorTecnico', 'technicalDirector']) {
    final name = registration[field]?.toString().trim() ?? '';
    if (name.isNotEmpty) return name;
  }
  return '';
}
