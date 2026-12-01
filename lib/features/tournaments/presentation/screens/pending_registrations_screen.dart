import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../../shared/widgets/app_bottom_navigation_bar.dart';
import '../../data/public_team_projection.dart';
import '../../domain/models/tournament_models.dart';
import 'team_registration_screen.dart';

/// ES: Permite revisar y decidir sobre las inscripciones de un torneo.
/// EN: Lets administrators review and decide tournament registrations.
class PendingRegistrationsScreen extends StatefulWidget {
  /// ES: Crea la pantalla para las solicitudes del torneo indicado.
  /// EN: Creates the registration review screen for the specified tournament.
  const PendingRegistrationsScreen({
    super.key,
    required this.tournamentId,
    required this.tournamentName,
  });

  final String tournamentId;
  final String tournamentName;

  /// ES: Crea el estado que administra filtro y decisiones de revisión.
  /// EN: Creates the state that manages review filters and decisions.
  @override
  State<PendingRegistrationsScreen> createState() =>
      _PendingRegistrationsScreenState();
}

class _PendingRegistrationsScreenState
    extends State<PendingRegistrationsScreen> {
  String _selectedStatus = 'pending';

  /// ES: Devuelve la subcolección de inscripciones del torneo actual.
  /// EN: Returns the current tournament's registrations subcollection.
  CollectionReference<Map<String, dynamic>> get _registrations =>
      FirebaseFirestore.instance
          .collection('tournaments')
          .doc(widget.tournamentId)
          .collection('registrations');

  /// ES: Aprueba o rechaza una solicitud y sincroniza sus perfiles relacionados.
  /// EN: Approves or rejects a request and syncs its related profiles.
  Future<void> _setStatus(
    BuildContext context,
    String id,
    String status,
  ) async {
    String? rejectionReason;
    final currentSnapshot = await _registrations.doc(id).get();
    final current = currentSnapshot.data() ?? <String, dynamic>{};
    if (status == 'rejected') {
      if (!context.mounted) return;
      final allRegistrations = await _registrations.get();
      final currentCreatedAt = current['createdAt'];
      final currentDate = currentCreatedAt is Timestamp
          ? currentCreatedAt.toDate()
          : DateTime.now();
      final older = allRegistrations.docs
          .where((doc) => doc.id != id && _createdAt(doc).isBefore(currentDate))
          .toList();
      final warnings = _similarityWarnings(current, older);
      final suggestedReason = warnings.isEmpty
          ? 'Revisa los datos de la inscripción antes de volver a enviarla.'
          : 'Advertencia de similitud:\n${warnings.join('\n')}';
      final controller = TextEditingController(text: suggestedReason);
      if (!context.mounted) {
        controller.dispose();
        return;
      }
      rejectionReason = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Datos por corregir'),
          content: TextField(
            controller: controller,
            maxLines: 6,
            decoration: const InputDecoration(
              labelText: 'Información para el entrenador',
              hintText:
                  'Indica qué debe cambiar antes de reenviar la inscripción.',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, controller.text.trim()),
              child: const Text('Rechazar'),
            ),
          ],
        ),
      );
      controller.dispose();
      if (rejectionReason == null || rejectionReason.isEmpty) {
        return;
      }
    }
    if (!context.mounted) return;
    final registrationRef = _registrations.doc(id);
    final batch = FirebaseFirestore.instance.batch();
    batch.update(registrationRef, {
      'status': status,
      'reviewedAt': FieldValue.serverTimestamp(),
      if (status == 'rejected') 'rejectionReason': rejectionReason,
      if (status == 'approved') 'rejectionReason': FieldValue.delete(),
    });
    final teamRef = FirebaseFirestore.instance
        .collection('tournaments')
        .doc(widget.tournamentId)
        .collection('teams')
        .doc(id);
    batch.set(teamRef, {
      'registrationId': id,
      'status': status,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    if (status == 'approved') {
      batch.set(
        FirebaseFirestore.instance
            .collection('tournaments')
            .doc(widget.tournamentId)
            .collection('public_teams')
            .doc(id),
        buildApprovedTeamProjection(
          registrationId: id,
          registration: current,
          updatedAt: FieldValue.serverTimestamp(),
        ),
        SetOptions(merge: true),
      );
    } else {
      batch.delete(
        FirebaseFirestore.instance
            .collection('tournaments')
            .doc(widget.tournamentId)
            .collection('public_teams')
            .doc(id),
      );
    }
    await batch.commit();
    var linkedProfiles = true;
    var linkedAccount = false;
    if (status == 'approved') {
      try {
        linkedAccount = await _syncApprovedRegistrationProfiles(current, id);
      } on FirebaseException catch (_) {
        linkedProfiles = false;
      } on StateError catch (_) {
        linkedProfiles = false;
      }
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            status != 'approved'
                ? 'Solicitud rechazada.'
                : linkedProfiles
                ? linkedAccount
                      ? 'Solicitud aprobada y cuentas vinculadas.'
                      : 'Solicitud aprobada; fichas guardadas para vincular cuando existan las cuentas.'
                : 'Solicitud aprobada, pero no se pudieron vincular todas las fichas. Revisa los documentos duplicados o permisos.',
          ),
        ),
      );
    }
  }

  /// ES: Vincula los datos de una inscripción aprobada con cuentas existentes.
  /// EN: Links approved registration details to existing user accounts.
  Future<bool> _syncApprovedRegistrationProfiles(
    Map<String, dynamic> registration,
    String registrationId,
  ) async {
    final firestore = FirebaseFirestore.instance;
    final users = firestore.collection('users');
    final directory = firestore.collection('profile_directory');
    final userUpdates = <String, Map<String, dynamic>>{};
    final userRefs = <String, DocumentReference<Map<String, dynamic>>>{};
    final directoryUpdates = <String, Map<String, dynamic>>{};
    final directoryRefs = <String, DocumentReference<Map<String, dynamic>>>{};
    var accountMatched = false;

    Map<String, dynamic> asMap(Object? value) =>
        value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

    Set<String> rolesFor(Map<String, dynamic> profile) {
      final roles = (profile['roles'] as List? ?? const [])
          .map((role) => role.toString().trim().toLowerCase())
          .where((role) => role.isNotEmpty)
          .toSet();
      final legacyRole = profile['rol']?.toString().trim().toLowerCase();
      if (legacyRole != null && legacyRole.isNotEmpty) roles.add(legacyRole);
      return roles;
    }

    void queueProfile({
      required DocumentReference<Map<String, dynamic>> ref,
      required Map<String, dynamic> existing,
      required Map<String, Map<String, dynamic>> updates,
      required Map<String, DocumentReference<Map<String, dynamic>>> refs,
      required String role,
      required String document,
      required String registrationsField,
      required Map<String, dynamic> record,
      required Map<String, dynamic> defaults,
      List<Map<String, dynamic>> linkedProfiles = const [],
    }) {
      final update = updates.putIfAbsent(ref.path, () {
        final roles = rolesFor(existing)..add(role);
        for (final linkedProfile in linkedProfiles) {
          roles.addAll(rolesFor(linkedProfile));
        }
        return {
          'roles': roles.toList()..sort(),
          'document': document,
          'documentNumber': document,
        };
      });
      refs[ref.path] = ref;
      final roles = Set<String>.from(update['roles'] as List)..add(role);
      for (final linkedProfile in linkedProfiles) {
        roles.addAll(rolesFor(linkedProfile));
      }
      update['roles'] = roles.toList()..sort();
      const transferableFields = [
        'displayName',
        'phone',
        'accreditation',
        'category',
        'nivel',
        'shirtNumber',
        'position',
        'teamName',
        'clubName',
        'coachName',
        'coachDocument',
        'coachEmail',
      ];
      for (final linkedProfile in linkedProfiles) {
        for (final field in transferableFields) {
          final current = update[field] ?? existing[field];
          final linkedValue = linkedProfile[field];
          if ((current == null || current.toString().trim().isEmpty) &&
              linkedValue != null &&
              linkedValue.toString().trim().isNotEmpty) {
            update[field] = linkedValue;
          }
        }
      }
      final registrations = asMap(
        update[registrationsField] ?? existing[registrationsField],
      );
      registrations[registrationId] = record;
      update[registrationsField] = registrations;
      for (final entry in defaults.entries) {
        final current = update[entry.key] ?? existing[entry.key];
        if (current == null || current.toString().trim().isEmpty) {
          update[entry.key] = entry.value;
        }
      }
    }

    Future<List<DocumentSnapshot<Map<String, dynamic>>>> findUsersByDocument(
      String document,
    ) async {
      final matches = <String, DocumentSnapshot<Map<String, dynamic>>>{};
      for (final field in ['document', 'documentNumber']) {
        final result = await users.where(field, isEqualTo: document).get();
        for (final user in result.docs) {
          matches[user.id] = user;
        }
      }
      return matches.values.toList();
    }

    Future<List<DocumentSnapshot<Map<String, dynamic>>>> findUsersByEmail(
      String email,
      String document,
    ) async {
      final matches = <String, DocumentSnapshot<Map<String, dynamic>>>{};
      for (final field in ['email', 'correo']) {
        final result = await users.where(field, isEqualTo: email).get();
        for (final user in result.docs) {
          final data = user.data();
          final existingDocument =
              (data['document'] ?? data['documentNumber'])?.toString().trim() ??
              '';
          if (existingDocument.isNotEmpty && existingDocument != document) {
            throw StateError(
              'El correo del entrenador ya está asociado a otro documento.',
            );
          }
          matches[user.id] = user;
        }
      }
      if (matches.length > 1) {
        throw StateError(
          'Hay varias cuentas asociadas al correo del entrenador.',
        );
      }
      return matches.values.toList();
    }

    Future<List<DocumentSnapshot<Map<String, dynamic>>>> findDirectory(
      String document,
    ) async {
      final matches = <String, DocumentSnapshot<Map<String, dynamic>>>{};
      for (final field in ['document', 'documentNumber']) {
        final result = await directory.where(field, isEqualTo: document).get();
        for (final profile in result.docs) {
          matches[profile.id] = profile;
        }
      }
      return matches.values.toList();
    }

    Future<void> linkPerson({
      required String role,
      required String document,
      String? email,
      required String registrationsField,
      required Map<String, dynamic> record,
      required Map<String, dynamic> defaults,
    }) async {
      if (document.isEmpty) return;
      final documentMatches = await findUsersByDocument(document);
      final emailMatches = email?.trim().isNotEmpty == true
          ? await findUsersByEmail(email!.trim().toLowerCase(), document)
          : <DocumentSnapshot<Map<String, dynamic>>>[];
      final userMatches = emailMatches.isNotEmpty
          ? emailMatches
          : documentMatches;
      if (emailMatches.isEmpty && documentMatches.length > 1) {
        throw StateError(
          'Hay varias cuentas asociadas al documento $document.',
        );
      }
      accountMatched = accountMatched || userMatches.isNotEmpty;
      var directoryMatches = await findDirectory(document);
      final linkedProfiles = [
        ...documentMatches
            .where(
              (profile) => !userMatches.any((user) => user.id == profile.id),
            )
            .map((profile) => profile.data() ?? <String, dynamic>{}),
        ...directoryMatches.map(
          (profile) => profile.data() ?? <String, dynamic>{},
        ),
      ];
      for (final user in userMatches) {
        queueProfile(
          ref: user.reference,
          existing: user.data() ?? <String, dynamic>{},
          updates: userUpdates,
          refs: userRefs,
          role: role,
          document: document,
          registrationsField: registrationsField,
          record: record,
          defaults: defaults,
          linkedProfiles: linkedProfiles,
        );
      }
      if (directoryMatches.isEmpty) {
        final indexRef = directory.doc(
          'document_${document.replaceAll('/', '_')}',
        );
        final index = await indexRef.get();
        if (index.exists) {
          directoryMatches = [index];
        } else {
          final roles = <String>{role};
          final update = <String, dynamic>{
            'document': document,
            'documentNumber': document,
            'roles': roles.toList(),
            registrationsField: {registrationId: record},
            ...defaults,
            'updatedAt': FieldValue.serverTimestamp(),
          };
          directoryUpdates[indexRef.path] = update;
          directoryRefs[indexRef.path] = indexRef;
          return;
        }
      }
      for (final profile in directoryMatches) {
        queueProfile(
          ref: profile.reference,
          existing: profile.data() ?? <String, dynamic>{},
          updates: directoryUpdates,
          refs: directoryRefs,
          role: role,
          document: document,
          registrationsField: registrationsField,
          record: record,
          defaults: defaults,
        );
      }
    }

    final coachDocument =
        registration['coachDocument']?.toString().trim() ?? '';
    final coachName = registration['coachName']?.toString().trim() ?? '';
    final coachEmail = registration['coachEmail']?.toString().trim() ?? '';
    final coachPhone = registration['coachPhone']?.toString().trim() ?? '';
    final teamName = registration['teamName']?.toString().trim() ?? '';
    final clubName = registration['clubName']?.toString().trim() ?? '';
    final category = registration['category']?.toString().trim() ?? '';
    await linkPerson(
      role: 'entrenador',
      document: coachDocument,
      email: coachEmail,
      registrationsField: 'coachRegistrations',
      record: {
        'registrationId': registrationId,
        'tournamentId': widget.tournamentId,
        'tournamentName': widget.tournamentName,
        'teamName': teamName,
        'clubName': clubName,
        'category': category,
        'coachName': coachName,
        'coachEmail': coachEmail,
        'coachPhone': coachPhone,
      },
      defaults: {
        'coachName': coachName,
        'coachDocument': coachDocument,
        'coachEmail': coachEmail,
        'phone': coachPhone,
        'teamName': teamName,
        'clubName': clubName,
        'category': category,
      },
    );

    final players = (registration['players'] as List? ?? const [])
        .whereType<Map>()
        .map((player) => Map<String, dynamic>.from(player));
    for (final player in players) {
      final document = player['document']?.toString().trim() ?? '';
      final name = player['name']?.toString().trim() ?? '';
      final number = player['number']?.toString().trim() ?? '';
      final position = player['position']?.toString().trim() ?? '';
      final gender = player['gender']?.toString().trim() ?? '';
      final shirtNumber = int.tryParse(number);
      final playerDefaults = <String, dynamic>{
        'leagueName': name,
        'position': position,
        'teamName': teamName,
        'clubName': clubName,
        'category': category,
      };
      if (shirtNumber != null) playerDefaults['shirtNumber'] = shirtNumber;
      await linkPerson(
        role: 'jugador',
        document: document,
        registrationsField: 'playerRegistrations',
        record: {
          'registrationId': registrationId,
          'tournamentId': widget.tournamentId,
          'tournamentName': widget.tournamentName,
          'teamName': teamName,
          'clubName': clubName,
          'category': category,
          'name': name,
          'shirtNumber': number,
          'position': position,
          'gender': gender,
        },
        defaults: playerDefaults,
      );
    }

    final batch = firestore.batch();
    for (final entry in userUpdates.entries) {
      batch.set(
        userRefs[entry.key]!,
        entry.value..['updatedAt'] = FieldValue.serverTimestamp(),
        SetOptions(merge: true),
      );
    }
    for (final entry in directoryUpdates.entries) {
      batch.set(
        directoryRefs[entry.key]!,
        entry.value..['updatedAt'] = FieldValue.serverTimestamp(),
        SetOptions(merge: true),
      );
    }
    await batch.commit();
    return accountMatched;
  }

  /// ES: Permite al administrador autorizar la vinculación de una ficha aprobada.
  /// EN: Lets an administrator authorize linking an approved registration.
  Future<void> _linkApprovedRegistration(
    BuildContext context,
    String registrationId,
    Map<String, dynamic> registration,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Vincular fichas de liga'),
        content: const Text(
          'Confirma que verificaste los documentos de entrenador y jugadores. '
          'Se mostrarán en las cuentas que coincidan exactamente.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Vincular fichas'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      final linkedAccount = await _syncApprovedRegistrationProfiles(
        registration,
        registrationId,
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            linkedAccount
                ? 'Fichas vinculadas correctamente.'
                : 'No se encontró una cuenta; las fichas quedaron preparadas para vincular.',
          ),
        ),
      );
    } on FirebaseException catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No se pudieron vincular las fichas: ${error.code}.'),
        ),
      );
    } on StateError catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  /// ES: Abre la edición administrativa sin cambiar el estado de la inscripción.
  /// EN: Opens administrative editing without changing the registration status.
  Future<void> _editRegistration(
    BuildContext context,
    QueryDocumentSnapshot<Map<String, dynamic>> registration,
  ) async {
    try {
      final tournamentDocument = await FirebaseFirestore.instance
          .collection('tournaments')
          .doc(widget.tournamentId)
          .get();
      if (!context.mounted) return;
      if (!tournamentDocument.exists) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se encontró el torneo asociado.')),
        );
        return;
      }

      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => TeamRegistrationScreen(
            tournament: Tournament.fromDocument(tournamentDocument),
            initialRegistration: registration.data(),
            registrationId: registration.id,
            isAdminEdit: true,
          ),
        ),
      );
    } on FirebaseException catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo abrir la edición (${error.code}).')),
      );
    }
  }

  /// ES: Lee la fecha de creación y usa el inicio de época si falta.
  /// EN: Reads the creation date, defaulting to the Unix epoch when absent.
  DateTime _createdAt(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final value = doc.data()['createdAt'];
    return value is Timestamp
        ? value.toDate()
        : DateTime.fromMillisecondsSinceEpoch(0);
  }

  /// ES: Compara una solicitud con las anteriores y resume posibles similitudes.
  /// EN: Compares a request with earlier ones and reports possible similarities.
  List<String> _similarityWarnings(
    Map<String, dynamic> current,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> olderRegistrations,
  ) {
    final warnings = <String>{};
    final currentName = _normalize(current['teamName']);
    final currentColor = _normalize(current['uniformColor']);
    final currentPlayers = _playerKeys(current['players']);

    for (final older in olderRegistrations) {
      final previous = older.data();
      if (_normalize(previous['category']) != _normalize(current['category'])) {
        continue;
      }
      final previousName = _normalize(previous['teamName']);
      final previousColor = _normalize(previous['uniformColor']);
      final previousPlayers = _playerKeys(previous['players']);
      final label = previous['teamName'] as String? ?? 'otro equipo';
      if (currentName.isNotEmpty && currentName == previousName) {
        warnings.add('Mismo nombre de equipo que "$label".');
      }
      if (currentColor.isNotEmpty && currentColor == previousColor) {
        warnings.add('Mismo color de uniforme que "$label".');
      }
      final repeatedPlayers = currentPlayers.intersection(previousPlayers);
      if (repeatedPlayers.isNotEmpty) {
        final currentPlayerDetails = _playerDetails(current['players']);
        final previousPlayerDetails = _playerDetails(previous['players']);
        final details = repeatedPlayers
            .map((key) {
              final player =
                  currentPlayerDetails[key] ?? previousPlayerDetails[key];
              return player == null
                  ? key
                  : '${player['name']} — documento: ${player['document']}';
            })
            .join('; ');
        warnings.add('Jugadores con similitud en "$label": $details.');
      }
    }
    return warnings.toList();
  }

  /// ES: Normaliza un valor para comparar nombres y documentos.
  /// EN: Normalizes a value for comparing names and identity documents.
  String _normalize(Object? value) =>
      value?.toString().trim().toLowerCase() ?? '';

  /// ES: Obtiene claves estables para identificar los jugadores de una solicitud.
  /// EN: Gets stable keys for identifying a request's players.
  Set<String> _playerKeys(Object? value) => _playerDetails(value).keys.toSet();

  /// ES: Organiza nombres y documentos de jugadores por su clave normalizada.
  /// EN: Indexes player names and documents by their normalized key.
  Map<String, Map<String, String>> _playerDetails(Object? value) {
    final players = value is List ? value : const <dynamic>[];
    final details = <String, Map<String, String>>{};
    for (final player in players) {
      if (player is! Map) continue;
      final document = player['document']?.toString().trim() ?? '';
      final name = player['name']?.toString().trim() ?? '';
      final key = _normalize(document.isNotEmpty ? document : name);
      if (key.isNotEmpty) {
        details[key] = {
          'name': name.isNotEmpty ? name : 'Nombre no registrado',
          'document': document.isNotEmpty
              ? document
              : 'Documento no registrado',
        };
      }
    }
    return details;
  }

  /// ES: Muestra solicitudes en tiempo real y permite filtrarlas por estado.
  /// EN: Displays live registration requests and filters them by status.
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Solicitudes pendientes')),
    bottomNavigationBar: const AppBottomNavigationBar(selectedIndex: null),
    body: SafeArea(
      bottom: true,
      child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _registrations
            .orderBy('createdAt', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Text('No se pudieron cargar las solicitudes.'),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final docs = snapshot.data!.docs;
          final pending = docs
              .where((doc) => doc.data()['status'] == 'pending')
              .toList();
          final approved = docs
              .where((doc) => doc.data()['status'] == 'approved')
              .toList();
          final rejected = docs
              .where((doc) => doc.data()['status'] == 'rejected')
              .toList();
          final visible = _selectedStatus == 'pending'
              ? pending
              : _selectedStatus == 'approved'
              ? approved
              : rejected;
          return ListView(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
            children: [
              Text(
                widget.tournamentName,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              _RegistrationFilterBar(
                selected: _selectedStatus,
                counts: {
                  'pending': pending.length,
                  'approved': approved.length,
                  'rejected': rejected.length,
                },
                onChanged: (status) => setState(() => _selectedStatus = status),
              ),
              const SizedBox(height: 12),
              if (visible.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      _selectedStatus == 'pending'
                          ? 'No hay solicitudes pendientes.'
                          : _selectedStatus == 'approved'
                          ? 'No hay solicitudes aprobadas.'
                          : 'No hay solicitudes rechazadas.',
                    ),
                  ),
                ),
              ...visible.asMap().entries.map((entry) {
                final doc = entry.value;
                final data = doc.data();
                final players =
                    (data['players'] as List<dynamic>? ?? const []).length;
                final warnings = _similarityWarnings(
                  data,
                  docs
                      .where(
                        (other) =>
                            other.id != doc.id &&
                            _createdAt(other).isBefore(_createdAt(doc)),
                      )
                      .toList(),
                );
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                data['teamName'] as String? ??
                                    'Equipo sin nombre',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ),
                            Chip(
                              label: Text(
                                data['status'] == 'approved'
                                    ? 'aprobada'
                                    : data['status'] == 'rejected'
                                    ? 'rechazada'
                                    : 'pendiente',
                              ),
                            ),
                          ],
                        ),
                        Text(
                          '${data['category'] ?? 'Sin categoría'} · ${data['clubName'] ?? 'Club independiente'}',
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Color: ${data['uniformColor'] ?? 'Sin definir'} · Entrenador: ${data['coachName'] ?? 'Sin definir'}',
                        ),
                        Text(
                          '$players jugadores registrados · ${data['clubEmail'] ?? ''}',
                        ),
                        if (warnings.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Theme.of(context)
                                  .colorScheme
                                  .errorContainer
                                  .withValues(alpha: 0.7),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.warning_amber_rounded,
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onErrorContainer,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Advertencia de similitud:\n${warnings.join('\\n')}',
                                    style: TextStyle(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onErrorContainer,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.center,
                          child: Wrap(
                            spacing: 8,
                            children: [
                              TextButton.icon(
                                onPressed: () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => _RegistrationDetailScreen(
                                      tournamentName: widget.tournamentName,
                                      registration: data,
                                    ),
                                  ),
                                ),
                                icon: const Icon(Icons.article_outlined),
                                label: const Text('Ver inscripción completa'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () =>
                                    _editRegistration(context, doc),
                                icon: const Icon(Icons.edit_outlined),
                                label: const Text('Editar equipo'),
                              ),
                            ],
                          ),
                        ),
                        if (_selectedStatus == 'pending')
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: () =>
                                      _setStatus(context, doc.id, 'approved'),
                                  icon: const Icon(Icons.check),
                                  label: const Text('Aprobar'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () =>
                                      _setStatus(context, doc.id, 'rejected'),
                                  icon: const Icon(Icons.close),
                                  label: const Text('Rechazar'),
                                ),
                              ),
                            ],
                          )
                        else if (_selectedStatus == 'approved')
                          OutlinedButton.icon(
                            onPressed: () => _linkApprovedRegistration(
                              context,
                              doc.id,
                              data,
                            ),
                            icon: const Icon(Icons.link),
                            label: const Text('Vincular fichas de liga'),
                          )
                        else
                          Text(
                            _selectedStatus == 'approved'
                                ? 'Solicitud aprobada'
                                : 'Solicitud rechazada',
                            style: Theme.of(context).textTheme.labelLarge,
                          ),
                      ],
                    ),
                  ),
                );
              }),
            ],
          );
        },
      ),
    ),
  );
}

class _RegistrationFilterBar extends StatelessWidget {
  /// ES: Crea la barra de filtros con conteos por estado.
  /// EN: Creates the filter bar with counts for each status.
  const _RegistrationFilterBar({
    required this.selected,
    required this.counts,
    required this.onChanged,
  });

  final String selected;
  final Map<String, int> counts;
  final ValueChanged<String> onChanged;

  /// ES: Construye los filtros horizontales de estado.
  /// EN: Builds the horizontal status filters.
  @override
  Widget build(BuildContext context) {
    const filters = [
      ('pending', 'Pendientes'),
      ('approved', 'Aprobadas'),
      ('rejected', 'Rechazadas'),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          for (final filter in filters) ...[
            _RegistrationFilterChip(
              label: '${filter.$2} (${counts[filter.$1] ?? 0})',
              selected: selected == filter.$1,
              onTap: () => onChanged(filter.$1),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }
}

class _RegistrationFilterChip extends StatelessWidget {
  /// ES: Crea una opción seleccionable de estado.
  /// EN: Creates a selectable registration status option.
  const _RegistrationFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// ES: Dibuja la opción y refleja si está seleccionada.
  /// EN: Renders the option and indicates whether it is selected.
  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: selected
            ? colorScheme.primary.withValues(alpha: .22)
            : colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: selected
              ? colorScheme.primary.withValues(alpha: .45)
              : colorScheme.outlineVariant.withValues(alpha: .5),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
            child: Text(
              label,
              style: TextStyle(
                color: selected
                    ? colorScheme.primary
                    : colorScheme.onSurfaceVariant,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// ES: Presenta todos los datos recibidos en una solicitud de equipo.
/// EN: Displays all details submitted in a team registration.
class _RegistrationDetailScreen extends StatelessWidget {
  /// ES: Crea la ficha completa de una inscripción.
  /// EN: Creates the full registration detail screen.
  const _RegistrationDetailScreen({
    required this.tournamentName,
    required this.registration,
  });

  final String tournamentName;
  final Map<String, dynamic> registration;

  /// ES: Lee un campo de texto y entrega una alternativa cuando está vacío.
  /// EN: Reads a text field and returns a fallback when it is empty.
  String _value(String key, [String fallback = 'No registrado']) {
    final value = registration[key]?.toString().trim();
    return value == null || value.isEmpty ? fallback : value;
  }

  /// ES: Convierte una fecha Firestore en una fecha legible.
  /// EN: Converts a Firestore date into a readable date string.
  String _date(Object? value) {
    final date = value is Timestamp
        ? value.toDate()
        : DateTime.tryParse(value?.toString() ?? '');
    if (date == null) return 'No registrada';
    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  /// ES: Construye la ficha con datos generales, entrenador y plantilla.
  /// EN: Builds the detail view with team, coach, and roster information.
  @override
  Widget build(BuildContext context) {
    final players =
        (registration['players'] as List?)
            ?.whereType<Map>()
            .map((player) => Map<String, dynamic>.from(player))
            .toList() ??
        const <Map<String, dynamic>>[];
    final clubs =
        (registration['clubs'] as List?)
            ?.map((club) => club.toString())
            .where((club) => club.trim().isNotEmpty)
            .toList() ??
        const <String>[];
    final status = _value('status', 'pending');

    return Scaffold(
      appBar: AppBar(title: const Text('Inscripción completa')),
      bottomNavigationBar: const AppBottomNavigationBar(selectedIndex: null),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          Text(tournamentName, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            _value('teamName', 'Equipo sin nombre'),
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 12),
          _detailSection(context, 'Estado y categoría', [
            _detailRow('Estado', status),
            _detailRow('Categoría y rama', _value('category')),
            _detailRow('Color del uniforme', _value('uniformColor')),
            _detailRow('Fecha de solicitud', _date(registration['createdAt'])),
            _detailRow('Fecha de revisión', _date(registration['reviewedAt'])),
            if (_value('rejectionReason', '').isNotEmpty)
              _detailRow('Motivo de rechazo', _value('rejectionReason')),
          ]),
          _detailSection(context, 'Clubes asociados', [
            _detailRow(
              'Clubes',
              clubs.isNotEmpty
                  ? clubs.join(', ')
                  : _value('clubName', 'Club independiente'),
            ),
          ]),
          _detailSection(context, 'Datos del entrenador', [
            _detailRow('Nombre', _value('coachName')),
            _detailRow('Documento', _value('coachDocument')),
            _detailRow('Correo', _value('clubEmail')),
            _detailRow('Teléfono', _value('coachPhone')),
          ]),
          _detailSection(context, 'Plantilla (${players.length})', [
            if (players.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text('La solicitud no contiene jugadores.'),
              )
            else
              for (var index = 0; index < players.length; index++) ...[
                if (index > 0) const Divider(height: 16),
                _playerDetail(context, players[index], index + 1),
              ],
          ]),
          if (_value('verificationMessage', '').isNotEmpty)
            _detailSection(context, 'Observaciones', [
              _detailRow('Mensaje', _value('verificationMessage')),
            ]),
        ],
      ),
    );
  }

  /// ES: Agrupa filas relacionadas dentro de una sección visual.
  /// EN: Groups related detail rows into a visual section.
  Widget _detailSection(
    BuildContext context,
    String title,
    List<Widget> children,
  ) => Card(
    margin: const EdgeInsets.only(top: 10),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    ),
  );

  /// ES: Muestra una propiedad de la inscripción con su valor.
  /// EN: Displays one registration property with its value.
  Widget _detailRow(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 132, child: Text(label)),
        const SizedBox(width: 8),
        Expanded(child: Text(value)),
      ],
    ),
  );

  /// ES: Presenta los datos deportivos y de identidad de un jugador.
  /// EN: Displays a player's sports and identity details.
  Widget _playerDetail(
    BuildContext context,
    Map<String, dynamic> player,
    int number,
  ) {
    final playerName = player['name']?.toString().trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$number. ${playerName?.isNotEmpty == true ? playerName : 'Jugador sin nombre'}',
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        _detailRow(
          'Documento',
          player['document']?.toString() ?? 'No registrado',
        ),
        _detailRow('Dorsal', player['number']?.toString() ?? 'No registrado'),
        _detailRow(
          'Posición',
          player['position']?.toString() ?? 'No registrada',
        ),
        _detailRow('Género', player['gender']?.toString() ?? 'No registrado'),
        _detailRow('Club', player['club']?.toString() ?? 'Sin club'),
      ],
    );
  }
}
