class PlayerProfileMerger {
  const PlayerProfileMerger._();

  static const _accountFields = [
    'document',
    'documentNumber',
    'displayName',
    'phone',
    'accreditation',
    'category',
    'nivel',
    'shirtNumber',
    'position',
    'leagueName',
    'teamName',
    'clubName',
    'coachName',
    'coachDocument',
    'coachEmail',
    'assistantName',
    'assistantDocument',
    'assistantEmail',
    'representativeName',
    'representativeDocument',
    'representativeEmail',
  ];

  static const _profileFields = [
    'document',
    'documentNumber',
    'email',
    'displayName',
    'phone',
    'accreditation',
    'category',
    'nivel',
    'shirtNumber',
    'position',
    'leagueName',
    'teamName',
    'clubName',
    'coachName',
    'coachDocument',
    'coachEmail',
    'assistantName',
    'assistantDocument',
    'assistantEmail',
    'representativeName',
    'representativeDocument',
    'representativeEmail',
  ];

  static const _registrationFields = [
    'coachRegistrations',
    'playerRegistrations',
  ];

  static Map<String, dynamic> merge({
    required Map<String, dynamic> target,
    required List<Map<String, dynamic>> sourceAccounts,
    required List<Map<String, dynamic>> rosterProfiles,
    required String normalizedDocument,
  }) {
    final merged = Map<String, dynamic>.from(target);

    for (final source in sourceAccounts) {
      for (final field in _accountFields) {
        final value = source[field];
        if (_isEmpty(value) || !_isEmpty(merged[field])) continue;
        merged[field] = value;
      }
      _mergeRegistrations(merged, source, sourceWins: false);
    }

    for (final profile in rosterProfiles) {
      final registrations = _asMap(profile['playerRegistrations']);
      if (registrations.isNotEmpty) {
        final rosterName = _firstNonEmpty([
          profile['leagueName'],
          ...registrations.values.map(
            (registration) => registration is Map ? registration['name'] : null,
          ),
        ]);
        if (rosterName.isNotEmpty) merged['displayName'] = rosterName;
      }

      for (final field in _profileFields) {
        final value = _profileFieldValue(profile, field);
        if (_isEmpty(value)) continue;
        if (field == 'accreditation' ||
            field == 'nivel' ||
            _isEmpty(merged[field])) {
          merged[field] = value;
        }
      }
      _mergeRegistrations(merged, profile, sourceWins: true);
    }

    merged['normalizedDocument'] = normalizedDocument;
    return merged;
  }

  static void _mergeRegistrations(
    Map<String, dynamic> target,
    Map<String, dynamic> source, {
    required bool sourceWins,
  }) {
    for (final field in _registrationFields) {
      final sourceMap = _asMap(source[field]);
      if (sourceMap.isEmpty) continue;
      final targetMap = _asMap(target[field]);
      target[field] = sourceWins
          ? {...targetMap, ...sourceMap}
          : {...sourceMap, ...targetMap};
    }
  }

  static dynamic _profileFieldValue(
    Map<String, dynamic> profile,
    String field,
  ) {
    return switch (field) {
      'displayName' => _firstNonEmpty([
        profile['displayName'],
        profile['name'],
        profile['nombre'],
      ]),
      'phone' => _firstNonEmpty([profile['phone'], profile['telefono']]),
      'email' => _firstNonEmpty([profile['email'], profile['correo']]),
      'document' => _firstNonEmpty([
        profile['document'],
        profile['documentNumber'],
      ]),
      'documentNumber' => _firstNonEmpty([
        profile['documentNumber'],
        profile['document'],
      ]),
      _ => profile[field],
    };
  }

  static String _firstNonEmpty(Iterable<dynamic> values) {
    for (final value in values) {
      final text = value?.toString().trim() ?? '';
      if (text.isNotEmpty) return text;
    }
    return '';
  }

  static bool _isEmpty(dynamic value) =>
      value == null || (value is String && value.trim().isEmpty);

  static Map<String, dynamic> _asMap(dynamic value) {
    if (value is! Map) return <String, dynamic>{};
    return value.map((key, item) => MapEntry(key.toString(), item));
  }
}
