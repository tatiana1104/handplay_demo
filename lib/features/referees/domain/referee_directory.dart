import 'package:cloud_firestore/cloud_firestore.dart';

typedef RefereeDirectoryProfile = ({
  String id,
  Map<String, dynamic> data,
  bool isUserAccount,
});

/// Un árbitro único, aunque exista en varios documentos de `users`
/// (p. ej. la cuenta de login y el registro creado desde el panel de árbitros).
/// EN: One logical referee even when multiple `users` documents describe them.
class RefereeOption {
  final String id;
  final String name;
  final String? email;
  final Set<String> aliasIds;
  final Set<String> accountIds;

  /// ES: Crea una opción de árbitro con sus IDs alias.
  /// EN: Creates a referee option with its alias IDs.
  const RefereeOption({
    required this.id,
    required this.name,
    required this.email,
    required this.aliasIds,
    required this.accountIds,
  });
}

/// ES: Agrupa cuentas y fichas de liga para ofrecer árbitros únicos.
/// EN: Groups accounts and league profiles into unique referee options.
class RefereeDirectory {
  final List<RefereeOption> options;

  RefereeDirectory._(this.options);

  static String normalizeDocument(dynamic value) => (value?.toString() ?? '')
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]'), '');

  static bool isDirectoryProfileId(String id) => id.startsWith('document_');

  static bool matchesDocument(
    Map<String, dynamic> data,
    String normalizedDocument,
  ) {
    final documents = [
      data['document'],
      data['documentNumber'],
      data['numeroDocumento'],
      data['cedula'],
    ].map(normalizeDocument).where((document) => document.isNotEmpty).toSet();
    return documents.isNotEmpty &&
        documents.length == 1 &&
        documents.single == normalizedDocument;
  }

  /// ES: Construye el directorio agrupando documentos que comparten identidad.
  /// EN: Builds the directory by grouping documents that share an identity.
  factory RefereeDirectory.fromDocs(
    Iterable<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) => RefereeDirectory.fromProfiles(
    docs.map(
      (doc) => (
        id: doc.id,
        data: doc.data(),
        isUserAccount: doc.reference.parent.id == 'users',
      ),
    ),
  );

  factory RefereeDirectory.fromProfiles(
    Iterable<RefereeDirectoryProfile> profiles,
  ) {
    final groups = <List<RefereeDirectoryProfile>>[];
    final groupKeys = <Set<String>>[];

    for (final profile in profiles) {
      final keys = _identityKeys(profile);
      final matching = <int>[
        for (var i = 0; i < groupKeys.length; i++)
          if (groupKeys[i].intersection(keys).isNotEmpty) i,
      ];
      if (matching.isEmpty) {
        groups.add([profile]);
        groupKeys.add(keys);
        continue;
      }
      final target = matching.first;
      groups[target].add(profile);
      groupKeys[target].addAll(keys);
      for (final index in matching.skip(1).toList().reversed) {
        groups[target].addAll(groups.removeAt(index));
        groupKeys[target].addAll(groupKeys.removeAt(index));
      }
    }

    final options =
        groups
            .where(
              (group) =>
                  group.any((profile) => _isRefereeProfile(profile.data)),
            )
            .map((group) {
              group.sort(_preferAuthAccount);
              final primary = group.first;
              final data = primary.data;
              final name =
                  _firstNonEmpty(
                    group.map(
                      (profile) =>
                          profile.data['displayName'] ?? profile.data['nombre'],
                    ),
                  ) ??
                  'Árbitro';
              final email = _firstNonEmpty(
                group.map(
                  (profile) => profile.data['email'] ?? profile.data['correo'],
                ),
              )?.toLowerCase();
              return RefereeOption(
                id: primary.id,
                name: name,
                email: email ?? data['email']?.toString(),
                aliasIds: {
                  for (final profile in group) profile.id,
                  for (final profile in group)
                    if ((profile.data['uid'] ?? '').toString().isNotEmpty)
                      profile.data['uid'].toString(),
                },
                accountIds: {
                  for (final profile in group)
                    if (profile.isUserAccount) profile.id,
                  for (final profile in group)
                    if (profile.isUserAccount &&
                        (profile.data['uid'] ?? '').toString().isNotEmpty)
                      profile.data['uid'].toString(),
                },
              );
            })
            .toList()
          ..sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          );

    return RefereeDirectory._(options);
  }

  /// ES: Busca un árbitro por su ID canónico o cualquiera de sus alias.
  /// EN: Finds a referee by canonical ID or any of its aliases.
  RefereeOption? find(String? id) {
    if (id == null || id.isEmpty) return null;
    RefereeOption? match;
    for (final option in options) {
      if (option.id == id || option.aliasIds.contains(id)) {
        if (match != null) return null;
        match = option;
      }
    }
    return match;
  }

  /// Devuelve el id canónico que se muestra en el desplegable.
  /// EN: Returns the canonical ID displayed in the dropdown.
  String? canonicalId(String? id) => find(id)?.id;

  /// ES: Genera claves de identidad para relacionar documentos de usuario.
  /// EN: Builds identity keys for linking user documents.
  static Set<String> _identityKeys(RefereeDirectoryProfile profile) {
    final data = profile.data;
    return {
      for (final field in [
        'document',
        'documentNumber',
        'numeroDocumento',
        'cedula',
      ])
        if (normalizeDocument(data[field]).isNotEmpty)
          'document:${normalizeDocument(data[field])}',
    };
  }

  static bool _isRefereeProfile(Map<String, dynamic> data) {
    if (data['leagueReferee'] == true) return true;
    final roles = <String>{
      if (data['roles'] is List)
        ...(data['roles'] as List).map(
          (role) => role.toString().trim().toLowerCase(),
        ),
      if (data['rol'] != null) data['rol'].toString().trim().toLowerCase(),
    };
    return roles.any(
      (role) => role == 'arbitro' || role == 'árbitro' || role == 'referee',
    );
  }

  /// La cuenta de login la crea el flujo de autenticación con `createdAt`;
  /// el registro manual de árbitros no lo escribe.
  /// EN: Prefers the login account, which has `createdAt`, over manual entries.
  static int _preferAuthAccount(
    RefereeDirectoryProfile a,
    RefereeDirectoryProfile b,
  ) {
    final aAuth = a.data['createdAt'] != null ? 1 : 0;
    final bAuth = b.data['createdAt'] != null ? 1 : 0;
    if (aAuth != bAuth) return bAuth - aAuth;
    final byCompleteness = _completeness(b.data) - _completeness(a.data);
    if (byCompleteness != 0) return byCompleteness;
    return a.id.compareTo(b.id);
  }

  /// ES: Cuenta cuántos campos útiles contiene el perfil.
  /// EN: Counts how many useful fields the profile contains.
  static int _completeness(Map<String, dynamic> data) =>
      [
            data['displayName'],
            data['document'],
            data['documentNumber'],
            data['email'],
            data['phone'],
            data['accreditation'],
            data['category'],
          ]
          .where((value) => value != null && value.toString().trim().isNotEmpty)
          .length;

  /// ES: Devuelve el primer valor de texto que no esté vacío.
  /// EN: Returns the first non-empty text value.
  static String? _firstNonEmpty(Iterable<dynamic> values) {
    for (final value in values) {
      final text = value?.toString().trim() ?? '';
      if (text.isNotEmpty) return text;
    }
    return null;
  }
}
