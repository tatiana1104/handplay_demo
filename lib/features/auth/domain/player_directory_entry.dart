class PlayerDirectoryRecord {
  const PlayerDirectoryRecord({
    required this.collection,
    required this.id,
    required this.data,
  });

  final String collection;
  final String id;
  final Map<String, dynamic> data;

  static List<PlayerDirectoryRecord> fromTeamRegistration({
    required String tournamentId,
    required String registrationId,
    required Map<String, dynamic> registration,
  }) {
    final players = registration['players'];
    if (players is! Iterable) return const [];

    final records = <PlayerDirectoryRecord>[];
    var playerIndex = 0;
    for (final rawPlayer in players) {
      final player = _asMap(rawPlayer);
      final name = _firstNonEmpty([
        player['name'],
        player['displayName'],
        player['nombre'],
      ]);
      final registrationKey = '${tournamentId}_$registrationId';
      records.add(
        PlayerDirectoryRecord(
          collection: 'registrations',
          id: '$tournamentId:$registrationId:$playerIndex',
          data: {
            ...player,
            'roles': const ['jugador'],
            'document': _firstNonEmpty([
              player['document'],
              player['documentNumber'],
              player['numeroDocumento'],
            ]),
            'displayName': name,
            'shirtNumber': _firstNonEmpty([
              player['shirtNumber'],
              player['number'],
            ]),
            'teamName': registration['teamName'],
            'clubName': registration['clubName'],
            'category': registration['category'],
            'registrationStatus': registration['status'],
            'tournamentId': tournamentId,
            'tournamentName': registration['tournamentName'],
            'registrationId': registrationId,
            'playerRegistrations': {
              registrationKey: {
                ...player,
                'teamName': registration['teamName'],
                'clubName': registration['clubName'],
                'category': registration['category'],
                'registrationStatus': registration['status'],
                'tournamentId': tournamentId,
                'tournamentName': registration['tournamentName'],
                'registrationId': registrationId,
              },
            },
          },
        ),
      );
      playerIndex++;
    }
    return records;
  }

  static Map<String, dynamic> _asMap(dynamic value) {
    if (value is! Map) return const {};
    return value.map((key, item) => MapEntry(key.toString(), item));
  }

  static String _firstNonEmpty(Iterable<dynamic> values) {
    for (final value in values) {
      final text = value?.toString().trim() ?? '';
      if (text.isNotEmpty) return text;
    }
    return '';
  }
}

class PlayerDirectoryEntry {
  PlayerDirectoryEntry._();

  final List<PlayerDirectoryRecord> records = [];

  String get name {
    for (final record in records) {
      final name = _firstNonEmpty([
        record.data['displayName'],
        record.data['leagueName'],
        record.data['name'],
        record.data['nombre'],
      ]);
      if (name.isNotEmpty) return name;
      final registrations = _asMap(record.data['playerRegistrations']);
      for (final value in registrations.values) {
        if (value is! Map) continue;
        final registrationName = _firstNonEmpty([
          value['name'],
          value['displayName'],
          value['nombre'],
        ]);
        if (registrationName.isNotEmpty) return registrationName;
      }
    }
    return 'Jugador sin nombre';
  }

  String get document {
    for (final record in records) {
      final document = _firstNonEmpty([
        record.data['document'],
        record.data['documentNumber'],
        record.data['numeroDocumento'],
        record.data['cedula'],
      ]);
      if (document.isNotEmpty) return document;
      if (record.collection == 'profile_directory' &&
          record.id.startsWith('document_')) {
        return record.id.substring('document_'.length);
      }
    }
    return '';
  }

  String get email => _firstAcross(const ['email', 'correo']);

  String get team => _firstAcross(const ['teamName', 'clubName', 'club']);

  String _firstAcross(List<String> fields) {
    for (final record in records) {
      final value = _firstNonEmpty(fields.map((field) => record.data[field]));
      if (value.isNotEmpty) return value;
      final registrations = _asMap(record.data['playerRegistrations']);
      for (final registration in registrations.values) {
        if (registration is! Map) continue;
        final registrationValue = _firstNonEmpty(
          fields.map((field) => registration[field]),
        );
        if (registrationValue.isNotEmpty) return registrationValue;
      }
    }
    return '';
  }

  static List<PlayerDirectoryEntry> group(
    Iterable<PlayerDirectoryRecord> sourceRecords,
  ) {
    final sortedRecords = sourceRecords.toList()
      ..sort((left, right) {
        final collectionOrder = _collectionOrder(
          left.collection,
        ).compareTo(_collectionOrder(right.collection));
        return collectionOrder != 0
            ? collectionOrder
            : left.id.compareTo(right.id);
      });
    final entries = <PlayerDirectoryEntry>[];
    final index = <String, PlayerDirectoryEntry>{};

    for (final record in sortedRecords) {
      if (!_isPlayer(record.data)) continue;
      final identityKeys = _identityKeys(record);
      final matches = <PlayerDirectoryEntry>{
        for (final key in identityKeys) ?index[key],
      };

      final entry = matches.isEmpty ? PlayerDirectoryEntry._() : matches.first;
      for (final duplicate in matches.skip(1)) {
        entry.records.addAll(duplicate.records);
        entries.remove(duplicate);
        for (final indexedKey
            in index.entries
                .where((item) => item.value == duplicate)
                .map((item) => item.key)
                .toList()) {
          index[indexedKey] = entry;
        }
      }
      entry.records.add(record);
      if (matches.isEmpty) entries.add(entry);
      for (final key in identityKeys) {
        index[key] = entry;
      }
    }

    entries.sort((left, right) {
      final byName = left.name.toLowerCase().compareTo(
        right.name.toLowerCase(),
      );
      return byName != 0 ? byName : left.document.compareTo(right.document);
    });
    return entries;
  }

  static bool _isPlayer(Map<String, dynamic> data) {
    final roleValues = <dynamic>[
      if (data['roles'] is Iterable) ...data['roles'] as Iterable,
      data['role'],
      data['rol'],
    ];
    final roles = roleValues.whereType<String>().map(
      (role) => role.trim().toLowerCase(),
    );
    final registrations = data['playerRegistrations'];
    return roles.any(const {'jugador', 'player'}.contains) ||
        (registrations is Map && registrations.isNotEmpty) ||
        (registrations is Iterable && registrations.isNotEmpty);
  }

  static Set<String> _identityKeys(PlayerDirectoryRecord record) {
    final data = record.data;
    final keys = <String>{};
    final document = _normalizeDocument(
      _firstNonEmpty([
        data['document'],
        data['documentNumber'],
        data['numeroDocumento'],
        data['cedula'],
      ]),
    );
    if (document.isNotEmpty) keys.add('document:$document');
    if (record.collection == 'profile_directory' &&
        record.id.startsWith('document_')) {
      final idDocument = _normalizeDocument(
        record.id.substring('document_'.length),
      );
      if (idDocument.isNotEmpty) keys.add('document:$idDocument');
    }

    final accountIds = [
      data['uid'],
      data['linkedUid'],
      data['approvedUid'],
      data['mergedIntoUid'],
      if (record.collection == 'users') record.id,
    ];
    for (final accountId in accountIds) {
      final normalizedId = accountId?.toString().trim() ?? '';
      if (normalizedId.isNotEmpty) keys.add('uid:$normalizedId');
    }
    if (keys.isEmpty) keys.add('${record.collection}:${record.id}');
    return keys;
  }

  static int _collectionOrder(String collection) =>
      collection == 'users' ? 0 : 1;

  static String _normalizeDocument(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  static String _firstNonEmpty(Iterable<dynamic> values) {
    for (final value in values) {
      final text = value?.toString().trim() ?? '';
      if (text.isNotEmpty) return text;
    }
    return '';
  }

  static Map<String, dynamic> _asMap(dynamic value) {
    if (value is! Map) return const {};
    return value.map((key, item) => MapEntry(key.toString(), item));
  }
}
