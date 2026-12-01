/// ES: Calcula estadísticas individuales a partir de eventos persistidos.
/// EN: Calculates individual statistics from persisted match events.
class MatchEventStatistics {
  const MatchEventStatistics._();

  static int countPlayerEvents({
    required Iterable<dynamic> events,
    required String playerKey,
    required String type,
    required bool isHome,
  }) {
    final team = isHome ? 'home' : 'away';
    return events.where((event) {
      if (event is! Map ||
          event['player']?.toString() != playerKey ||
          event['type']?.toString() != type) {
        return false;
      }
      final eventTeam = event['team']?.toString();
      return eventTeam == null || eventTeam.isEmpty || eventTeam == team;
    }).length;
  }

  static int lastPlayerEventIndex({
    required List<dynamic> events,
    required String playerKey,
    required String type,
    required bool isHome,
  }) {
    final team = isHome ? 'home' : 'away';
    for (var index = events.length - 1; index >= 0; index--) {
      final event = events[index];
      if (event is! Map ||
          event['player']?.toString() != playerKey ||
          event['type']?.toString() != type) {
        continue;
      }
      final eventTeam = event['team']?.toString();
      if (eventTeam == null || eventTeam.isEmpty || eventTeam == team) {
        return index;
      }
    }
    return -1;
  }
}
