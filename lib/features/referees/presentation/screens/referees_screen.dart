import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/route_names.dart';
import '../../../../shared/widgets/info_value_row.dart';
import '../../../../shared/widgets/metric_tile.dart';

import '../../../auth/presentation/bloc/auth_bloc.dart';
import '../../../auth/presentation/bloc/auth_state.dart';
import '../../../auth/presentation/screens/player_roster_link_screen.dart';
import '../../domain/referee_accreditations.dart';
import '../../domain/referee_directory.dart';
import '../../../../shared/widgets/app_bottom_navigation_bar.dart';

/// ES: Lista árbitros únicos y permite filtrar por acreditación.
/// EN: Lists unique referees and filters them by accreditation.
class RefereesScreen extends StatefulWidget {
  /// ES: Crea la pantalla del directorio de árbitros.
  /// EN: Creates the referee directory screen.
  const RefereesScreen({super.key});

  /// ES: Crea el estado que controla el filtro de acreditación.
  /// EN: Creates the state that controls the accreditation filter.
  @override
  State<RefereesScreen> createState() => _RefereesScreenState();
}

class _RefereesScreenState extends State<RefereesScreen> {
  String _selectedAccreditation = 'all';

  /// ES: Carga, deduplica y presenta árbitros con acciones para administradores.
  /// EN: Loads, deduplicates, and displays referees with admin actions.
  @override
  Widget build(BuildContext context) {
    final authState = context.watch<AuthBloc>().state;
    final isAdmin =
        authState is AuthAuthenticated &&
        authState.user.roles.any(
          (role) => role == 'admin' || role == 'admin_liga',
        );
    if (!isAdmin) {
      return Scaffold(
        appBar: AppBar(title: const Text('Listado de árbitros')),
        bottomNavigationBar: AppBottomNavigationBar(
          selectedIndex: 1,
          isAuthenticated: authState is AuthAuthenticated,
        ),
        body: const Center(
          child: Text(
            'El directorio de árbitros está disponible solo para la administración.',
          ),
        ),
      );
    }

    final referees = FirebaseFirestore.instance
        .collection('users')
        .where(
          'roles',
          arrayContainsAny: const ['arbitro', 'árbitro', 'referee'],
        )
        .snapshots();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Listado de árbitros'),
        actions: [
          IconButton(
            tooltip: 'Vincular ficha de jugador',
            onPressed: () => context.push(
              RouteNames.internal,
              extra: const PlayerRosterLinkScreen(),
            ),
            icon: const Icon(Icons.merge_type),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () =>
            context.push(RouteNames.internal, extra: const NewRefereeScreen()),
        icon: const Icon(Icons.add),
        label: const Text('Nuevo árbitro'),
      ),
      bottomNavigationBar: AppBottomNavigationBar(
        selectedIndex: 1,
        isAuthenticated: true,
        isAdmin: isAdmin,
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: referees,
        builder: (context, snapshot) {
          if (snapshot.hasError)
            return const Center(
              child: Text('No se pudieron cargar los árbitros.'),
            );
          if (snapshot.connectionState == ConnectionState.waiting)
            return const Center(child: CircularProgressIndicator());
          final rawDocs = snapshot.data?.docs ?? const [];
          if (rawDocs.isEmpty)
            return const Center(child: Text('No hay árbitros registrados.'));
          final uniqueByIdentity =
              <String, QueryDocumentSnapshot<Map<String, dynamic>>>{};
          for (final doc in rawDocs) {
            final data = doc.data();
            final document = RefereeDirectory.normalizeDocument(
              data['document'] ?? data['documentNumber'],
            );
            final identity = document.isNotEmpty
                ? 'document:$document'
                : 'id:${doc.id}';
            final previous = uniqueByIdentity[identity];
            if (previous == null || _preferAccount(doc, previous)) {
              uniqueByIdentity[identity] = doc;
            }
          }
          final docs = uniqueByIdentity.values.toList();
          final accreditations = <String>{
            for (final doc in docs)
              (doc.data()['accreditation'] ??
                      doc.data()['nivel'] ??
                      'municipal')
                  .toString()
                  .trim()
                  .toLowerCase(),
          }..removeWhere((value) => value.isEmpty);
          final visibleDocs = _selectedAccreditation == 'all'
              ? docs
              : docs
                    .where(
                      (doc) =>
                          (doc.data()['accreditation'] ??
                                  doc.data()['nivel'] ??
                                  'municipal')
                              .toString()
                              .trim()
                              .toLowerCase() ==
                          _selectedAccreditation,
                    )
                    .toList();
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            itemCount: visibleDocs.length + 1,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              if (index == 0) {
                final options = ['all', ...accreditations.toList()..sort()];
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    children: [
                      for (final option in options) ...[
                        _AccreditationFilterChip(
                          label: option == 'all'
                              ? 'Todas'
                              : _accreditationLabel(option),
                          selected: _selectedAccreditation == option,
                          onTap: () =>
                              setState(() => _selectedAccreditation = option),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                );
              }
              final data = visibleDocs[index - 1].data();
              final name =
                  data['displayName']?.toString() ??
                  data['nombre']?.toString() ??
                  'Árbitro sin nombre';
              final accreditation =
                  data['accreditation']?.toString() ??
                  data['nivel']?.toString() ??
                  'municipal';
              return Card(
                child: ListTile(
                  onTap: () => context.push(
                    RouteNames.internal,
                    extra: RefereeDetailScreen(
                      refereeId: visibleDocs[index - 1].id,
                      data: data,
                    ),
                  ),
                  leading: CircleAvatar(
                    child: Text(name.substring(0, 1).toUpperCase()),
                  ),
                  title: Text(name),
                  subtitle: Text(accreditation),
                  trailing: const Icon(Icons.chevron_right),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// ES: Cuenta campos útiles para elegir el perfil duplicado más completo.
/// EN: Counts useful fields to select the most complete duplicate profile.
int _profileCompleteness(Map<String, dynamic> data) => [
  data['displayName'],
  data['document'],
  data['documentNumber'],
  data['email'],
  data['correo'],
  data['phone'],
  data['accreditation'],
  data['category'],
].where((value) => value != null && value.toString().trim().isNotEmpty).length;

bool _preferAccount(
  DocumentSnapshot<Map<String, dynamic>> candidate,
  DocumentSnapshot<Map<String, dynamic>> current,
) {
  final candidateData = candidate.data() ?? const <String, dynamic>{};
  final currentData = current.data() ?? const <String, dynamic>{};
  final candidateHasUid = candidateData['uid'] == candidate.id;
  final currentHasUid = currentData['uid'] == current.id;
  if (candidateHasUid != currentHasUid) return candidateHasUid;
  final candidateHasCreationDate = candidateData['createdAt'] != null;
  final currentHasCreationDate = currentData['createdAt'] != null;
  if (candidateHasCreationDate != currentHasCreationDate) {
    return candidateHasCreationDate;
  }
  final completenessDifference =
      _profileCompleteness(candidateData) - _profileCompleteness(currentData);
  return completenessDifference != 0
      ? completenessDifference > 0
      : candidate.id.compareTo(current.id) < 0;
}

Map<String, dynamic> _mergeRegistrationRecords(
  dynamic directoryValue,
  dynamic accountValue,
) {
  final merged = <String, dynamic>{};
  for (final source in [directoryValue, accountValue]) {
    if (source is! Map) continue;
    for (final entry in source.entries) {
      final key = entry.key.toString();
      final current = merged[key];
      if (current is Map && entry.value is Map) {
        merged[key] = {
          ...Map<String, dynamic>.from(current),
          ...Map<String, dynamic>.from(entry.value as Map),
        };
      } else {
        merged[key] = entry.value;
      }
    }
  }
  return merged;
}

/// ES: Convierte el identificador de acreditación en una etiqueta visible.
/// EN: Converts an accreditation identifier into a display label.
String _accreditationLabel(String value) => switch (value) {
  'municipal' => 'Municipal',
  'departamental' => 'Departamental',
  'nacional' => 'Nacional',
  _ => value[0].toUpperCase() + value.substring(1),
};

/// ES: Opción visual para filtrar el directorio por acreditación.
/// EN: Visual option for filtering the directory by accreditation.
class _AccreditationFilterChip extends StatelessWidget {
  /// ES: Crea una opción de filtro con su acción de selección.
  /// EN: Creates a filter option with its selection callback.
  const _AccreditationFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// ES: Dibuja el filtro e indica si está seleccionado.
  /// EN: Renders the filter and indicates whether it is selected.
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

/// ES: Ficha de contacto y acreditaciones de un árbitro.
/// EN: Contact and accreditation profile for one referee.
class RefereeDetailScreen extends StatefulWidget {
  /// ES: Crea la ficha con el ID y datos actuales del árbitro.
  /// EN: Creates the profile with the referee's ID and current data.
  const RefereeDetailScreen({
    required this.refereeId,
    required this.data,
    super.key,
  });
  final String refereeId;
  final Map<String, dynamic> data;

  /// ES: Crea el estado que permite administrar sus acreditaciones.
  /// EN: Creates the state that manages the referee's accreditations.
  @override
  State<RefereeDetailScreen> createState() => _RefereeDetailScreenState();
}

class _RefereeDetailScreenState extends State<RefereeDetailScreen> {
  late String _level;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _matchesStream;
  bool _saving = false;

  /// ES: Inicializa el nivel desde los datos guardados del árbitro.
  /// EN: Initializes the level from the referee's stored data.
  @override
  void initState() {
    super.initState();
    _level =
        widget.data['accreditation']?.toString() ??
        widget.data['nivel']?.toString() ??
        'municipal';
    _matchesStream = FirebaseFirestore.instance
        .collectionGroup('matches')
        .snapshots();
  }

  /// ES: Traduce el nivel interno a una etiqueta descriptiva.
  /// EN: Converts the internal level into a descriptive label.
  String _label(String value) => RefereeAccreditations.label(value);

  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>>
  _accountsForDocument(String normalizedDocument) async {
    if (normalizedDocument.isEmpty) return [];
    final users = await FirebaseFirestore.instance.collection('users').get();
    final accounts = users.docs
        .where(
          (account) =>
              !RefereeDirectory.isDirectoryProfileId(account.id) &&
              RefereeDirectory.matchesDocument(
                account.data(),
                normalizedDocument,
              ),
        )
        .toList();
    accounts.sort((a, b) => _preferAccount(a, b) ? -1 : 1);
    return accounts;
  }

  Future<List<DocumentReference<Map<String, dynamic>>>>
  _directoryProfilesForDocument(
    String document, {
    bool createLegacyIfMissing = false,
  }) async {
    final normalizedDocument = RefereeDirectory.normalizeDocument(document);
    if (normalizedDocument.isEmpty) return [];
    final directory = FirebaseFirestore.instance.collection(
      'profile_directory',
    );
    final results = await Future.wait([
      directory.where('document', isEqualTo: document).get(),
      directory.where('documentNumber', isEqualTo: document).get(),
      directory.where('numeroDocumento', isEqualTo: document).get(),
      directory.where('cedula', isEqualTo: document).get(),
    ]);
    final profiles = <String, DocumentReference<Map<String, dynamic>>>{};
    for (final result in results) {
      for (final profile in result.docs) {
        if (RefereeDirectory.matchesDocument(
          profile.data(),
          normalizedDocument,
        )) {
          profiles[profile.id] = profile.reference;
        }
      }
    }
    final legacyId = 'document_${document.replaceAll('/', '_')}';
    final legacy = await directory.doc(legacyId).get();
    if (legacy.exists) {
      final legacyData = legacy.data() ?? const <String, dynamic>{};
      final hasDocument = [
        legacyData['document'],
        legacyData['documentNumber'],
        legacyData['numeroDocumento'],
        legacyData['cedula'],
      ].any((value) => RefereeDirectory.normalizeDocument(value).isNotEmpty);
      if (!hasDocument ||
          RefereeDirectory.matchesDocument(legacyData, normalizedDocument)) {
        profiles[legacyId] = legacy.reference;
      }
    } else if (createLegacyIfMissing) {
      profiles[legacyId] = legacy.reference;
    }
    return profiles.values.toList();
  }

  /// ES: Calcula el siguiente nivel de acreditación que puede añadirse.
  /// EN: Determines the next accreditation level that can be added.
  String? get _nextLevel {
    switch (_level) {
      case 'municipal':
        return 'departamental';
      case 'departamental':
        return 'nacional';
      default:
        return null;
    }
  }

  /// ES: Solicita el siguiente nivel y guarda la acreditación seleccionada.
  /// EN: Prompts for the next level and saves the selected accreditation.
  Future<void> _selectNextLevel() async {
    final nextLevel = _nextLevel;
    if (nextLevel == null) return;
    final selectedLevel = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Agregar acreditación'),
        content: DropdownButtonFormField<String>(
          value: nextLevel,
          decoration: const InputDecoration(
            labelText: 'Nivel disponible',
            border: OutlineInputBorder(),
          ),
          items: [
            DropdownMenuItem(value: nextLevel, child: Text(_label(nextLevel))),
          ],
          onChanged: (value) => Navigator.of(dialogContext).pop(value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(nextLevel),
            child: const Text('Continuar'),
          ),
        ],
      ),
    );
    if (selectedLevel == null || !mounted) return;
    setState(() => _level = selectedLevel);
    await _saveLevel();
  }

  /// ES: Elimina solo el rol y los datos de árbitro tras confirmación.
  /// EN: Removes only the referee role and data after confirmation.
  Future<void> _removeRefereeRole() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Eliminar rol de árbitro'),
        content: const Text(
          'Se eliminarán únicamente los datos y el rol de árbitro. Sus roles de jugador o entrenador no se modificarán.',
        ),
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
    if (confirmed != true || !mounted) return;

    try {
      final document =
          [
                widget.data['document'],
                widget.data['documentNumber'],
                widget.data['numeroDocumento'],
                widget.data['cedula'],
              ]
              .map((value) => value?.toString().trim() ?? '')
              .firstWhere((value) => value.isNotEmpty, orElse: () => '');
      final normalizedDocument = RefereeDirectory.normalizeDocument(document);
      final accounts = await _accountsForDocument(normalizedDocument);
      final directoryProfiles = await _directoryProfilesForDocument(document);
      final batch = FirebaseFirestore.instance.batch();
      for (final account in accounts) {
        final data = account.data();
        final roles =
            (data['roles'] as List? ?? const [])
                .map((role) => role.toString().trim().toLowerCase())
                .toSet()
              ..removeAll({'arbitro', 'referee', 'árbitro'});
        final primaryRole = data['rol']?.toString().trim().toLowerCase();
        final nextPrimaryRole =
            primaryRole == 'arbitro' ||
                primaryRole == 'referee' ||
                primaryRole == 'árbitro'
            ? roles.firstOrNull
            : primaryRole;
        batch.set(account.reference, {
          'roles': roles.toList(),
          'rol': nextPrimaryRole ?? FieldValue.delete(),
          'accreditation': FieldValue.delete(),
          'category': FieldValue.delete(),
          'refereeId': FieldValue.delete(),
          'refereeProfile': FieldValue.delete(),
          'nivel': FieldValue.delete(),
        }, SetOptions(merge: true));
      }
      for (final profile in directoryProfiles) {
        final snapshot = await profile.get();
        final data = snapshot.data() ?? const <String, dynamic>{};
        final roles =
            (data['roles'] as List? ?? const [])
                .map((role) => role.toString().trim().toLowerCase())
                .toSet()
              ..removeAll({'arbitro', 'referee', 'árbitro'});
        batch.set(profile, {
          'roles': roles.toList(),
          'leagueReferee': false,
          'accreditation': FieldValue.delete(),
          'category': FieldValue.delete(),
          'nivel': FieldValue.delete(),
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }
      await batch.commit();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Rol de árbitro eliminado sin afectar los demás roles.',
            ),
          ),
        );
        context.pop();
      }
    } on FirebaseException catch (error) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo eliminar: ${error.code}')),
        );
    }
  }

  /// ES: Actualiza en Firestore el nivel de acreditación del árbitro.
  /// EN: Updates the referee's accreditation level in Firestore.
  Future<void> _saveLevel() async {
    setState(() => _saving = true);
    try {
      final firestore = FirebaseFirestore.instance;
      final document =
          [
                widget.data['document'],
                widget.data['documentNumber'],
                widget.data['numeroDocumento'],
                widget.data['cedula'],
              ]
              .map((value) => value?.toString().trim() ?? '')
              .firstWhere((value) => value.isNotEmpty, orElse: () => '');
      final normalizedDocument = RefereeDirectory.normalizeDocument(document);
      final accounts = await _accountsForDocument(normalizedDocument);
      final directoryRefs = await _directoryProfilesForDocument(
        document,
        createLegacyIfMissing: true,
      );
      final primaryAccount = accounts.isEmpty ? null : accounts.first;
      final directorySnapshots = await Future.wait(
        directoryRefs.map((profile) => profile.get()),
      );
      final roles = <String>{'arbitro'};
      for (final account in accounts) {
        final data = account.data();
        roles.addAll(
          (data['roles'] as List? ?? const [])
              .map((role) => role.toString().trim().toLowerCase())
              .where((role) => role.isNotEmpty),
        );
        final primaryRole = data['rol']?.toString().trim().toLowerCase();
        if (primaryRole != null && primaryRole.isNotEmpty) {
          roles.add(primaryRole);
        }
      }
      for (final snapshot in directorySnapshots) {
        final data = snapshot.data() ?? const <String, dynamic>{};
        roles.addAll(
          (data['roles'] as List? ?? const [])
              .map((role) => role.toString().trim().toLowerCase())
              .where((role) => role.isNotEmpty),
        );
        final primaryRole = data['rol']?.toString().trim().toLowerCase();
        if (primaryRole != null && primaryRole.isNotEmpty) {
          roles.add(primaryRole);
        }
      }

      final batch = firestore.batch();
      for (final account in accounts) {
        final accountData = account.data();
        final coachRegistrations = _mergeRegistrationRecords(
          directorySnapshots.fold<Map<String, dynamic>>({}, (
            combined,
            snapshot,
          ) {
            final registrations = snapshot.data()?['coachRegistrations'];
            if (registrations is Map) {
              combined.addAll(Map<String, dynamic>.from(registrations));
            }
            return combined;
          }),
          accountData['coachRegistrations'],
        );
        final playerRegistrations = _mergeRegistrationRecords(
          directorySnapshots.fold<Map<String, dynamic>>({}, (
            combined,
            snapshot,
          ) {
            final registrations = snapshot.data()?['playerRegistrations'];
            if (registrations is Map) {
              combined.addAll(Map<String, dynamic>.from(registrations));
            }
            return combined;
          }),
          accountData['playerRegistrations'],
        );
        batch.set(account.reference, {
          'uid': account.id,
          'roles': roles.toList(),
          'rol': FieldValue.delete(),
          'accreditation': _level,
          'category': _level,
          'certifications': FieldValue.delete(),
          'experience': FieldValue.delete(),
          'specialty': FieldValue.delete(),
          if (coachRegistrations.isNotEmpty)
            'coachRegistrations': coachRegistrations,
          if (playerRegistrations.isNotEmpty)
            'playerRegistrations': playerRegistrations,
        }, SetOptions(merge: true));
      }
      for (final profileRef in directoryRefs) {
        batch.set(profileRef, {
          if (document.isNotEmpty) ...{
            'document': document,
            'documentNumber': document,
            'leagueReferee': true,
          },
          'roles': roles.toList(),
          if (primaryAccount != null) 'approvedUid': primaryAccount.id,
          'accreditation': _level,
          'category': _level,
          'certifications': FieldValue.delete(),
          'experience': FieldValue.delete(),
          'specialty': FieldValue.delete(),
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }
      await batch.commit();
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              accounts.isEmpty
                  ? 'Acreditación actualizada en la ficha de liga.'
                  : 'Acreditación actualizada en ${accounts.length} cuenta(s) existentes.',
            ),
          ),
        );
    } on FirebaseException catch (error) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo actualizar: ${error.code}')),
        );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// ES: Muestra contacto, acreditaciones y acciones administrativas.
  /// EN: Displays contact details, accreditations, and admin actions.
  @override
  Widget build(BuildContext context) {
    final name =
        widget.data['displayName']?.toString() ??
        widget.data['nombre']?.toString() ??
        'Árbitro';
    final roles = [
      ...(widget.data['roles'] is List
          ? List<dynamic>.from(widget.data['roles'])
          : <dynamic>[]),
      if (widget.data['rol'] != null) widget.data['rol'],
    ].map((role) => role.toString().toLowerCase()).toSet();
    final isPlayer = roles.contains('jugador') || roles.contains('player');
    final isCoach = roles.contains('entrenador') || roles.contains('coach');
    final document =
        widget.data['document']?.toString() ??
        widget.data['documentNumber']?.toString() ??
        'No registrado';
    final email =
        widget.data['email']?.toString() ??
        widget.data['correo']?.toString() ??
        'No registrado';
    final phone =
        widget.data['phone']?.toString() ??
        widget.data['telefono']?.toString() ??
        'No registrado';
    final authState = context.watch<AuthBloc>().state;
    final isAdmin =
        authState is AuthAuthenticated &&
        authState.user.roles.any(
          (role) => role == 'admin' || role == 'admin_liga',
        );
    return Scaffold(
      appBar: AppBar(title: const Text('Perfil del árbitro')),
      bottomNavigationBar: AppBottomNavigationBar(
        selectedIndex: 1,
        isAuthenticated: authState is AuthAuthenticated,
        isAdmin: isAdmin,
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _matchesStream,
        builder: (context, snapshot) {
          final refereeIds = {
            widget.refereeId,
            if (widget.data['uid'] != null) widget.data['uid'].toString(),
            if (widget.data['refereeId'] != null)
              widget.data['refereeId'].toString(),
          };
          final matches =
              snapshot.data?.docs
                  .map((doc) => doc.data())
                  .map(
                    (data) =>
                        (data: data, role: _refereeMatchRole(data, refereeIds)),
                  )
                  .where((entry) => entry.role != null)
                  .toList() ??
              const <({Map<String, dynamic> data, String? role})>[];
          final completed = matches
              .where((entry) => _isCompletedMatch(entry.data))
              .toList();
          final upcoming =
              matches.where((entry) => !_isCompletedMatch(entry.data)).toList()
                ..sort((a, b) {
                  final aDate = _matchDate(a.data);
                  final bDate = _matchDate(b.data);
                  if (aDate == null) return 1;
                  if (bDate == null) return -1;
                  return aDate.compareTo(bDate);
                });

          return ListView(
            padding: EdgeInsets.fromLTRB(
              16,
              12,
              16,
              24 + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              ProfileHeader(
                title: name,
                color: Theme.of(context).colorScheme.primary,
                subtitle: 'Árbitro · ${_label(_level)}',
                chips: [
                  if (isPlayer) 'Jugador',
                  if (isCoach) 'Entrenador',
                  'Acreditación ${_label(_level)}',
                ],
              ),
              const SectionHeader('Actividad arbitral'),
              if (snapshot.hasError && !snapshot.hasData)
                Text(
                  'No se pudieron cargar las estadísticas arbitrales.',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                )
              else ...[
                MetricGrid(
                  children: [
                    MetricTile(
                      label: 'Partidos asignados',
                      value: snapshot.hasData ? '${matches.length}' : '…',
                      icon: Icons.sports,
                    ),
                    MetricTile(
                      label: 'Finalizados',
                      value: snapshot.hasData ? '${completed.length}' : '…',
                      icon: Icons.event_available_outlined,
                    ),
                    MetricTile(
                      label: 'Sin finalizar',
                      value: snapshot.hasData ? '${upcoming.length}' : '…',
                      icon: Icons.schedule_outlined,
                    ),
                  ],
                ),
                SectionHeader(
                  'Partidos sin finalizar',
                  trailing: upcoming.isEmpty ? null : '${upcoming.length}',
                ),
                if (!snapshot.hasData && !snapshot.hasError)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: CircularProgressIndicator(),
                    ),
                  )
                else if (snapshot.hasError && snapshot.hasData)
                  Text(
                    'Mostrando datos disponibles; no se pudieron actualizar.',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  )
                else if (upcoming.isEmpty)
                  const EmptySection(
                    icon: Icons.event_busy_outlined,
                    message: 'No tiene partidos sin finalizar asignados.',
                  )
                else
                  for (final entry in upcoming.take(10))
                    _RefereeMatchTile(
                      data: entry.data,
                      role: entry.role ?? 'Oficial',
                    ),
                SectionHeader(
                  'Historial arbitral',
                  trailing: completed.isEmpty ? null : '${completed.length}',
                ),
                if (completed.isEmpty)
                  const EmptySection(
                    icon: Icons.history,
                    message: 'Aún no tiene partidos finalizados registrados.',
                  )
                else
                  for (final entry in completed.take(10))
                    _RefereeMatchTile(
                      data: entry.data,
                      role: entry.role ?? 'Oficial',
                    ),
              ],
              const SectionHeader('Datos personales'),
              Card(
                margin: EdgeInsets.zero,
                child: Column(
                  children: [
                    InfoValueRow(label: 'Documento', value: document),
                    InfoValueRow(label: 'Correo', value: email),
                    InfoValueRow(label: 'Teléfono', value: phone),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const SectionHeader('Acreditaciones'),
              for (final accreditation
                  in RefereeAccreditations.fromHighestLevel(_level).reversed)
                Card(
                  margin: EdgeInsets.zero,
                  child: ListTile(
                    dense: true,
                    title: Text('Acreditación $accreditation'),
                    trailing: Text(
                      'Vigente',
                      style: TextStyle(
                        color: Colors.green.shade400,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              if (isAdmin) ...[
                const SizedBox(height: 24),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (_nextLevel != null)
                      OutlinedButton.icon(
                        onPressed: _saving ? null : _selectNextLevel,
                        icon: const Icon(Icons.add_circle_outline),
                        label: Text('Habilitar ${_label(_nextLevel!)}'),
                      ),
                    if (document != 'No registrado')
                      OutlinedButton.icon(
                        onPressed: _saving
                            ? null
                            : () async {
                                final saved = await context.push<bool>(
                                  RouteNames.internal,
                                  extra: NewRefereeScreen(
                                    initialDocument: document,
                                    initialUserId: widget.refereeId,
                                  ),
                                );
                                if (saved == true && context.mounted) {
                                  context.pop();
                                }
                              },
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('Editar información'),
                      ),
                    OutlinedButton.icon(
                      onPressed: _saving ? null : _removeRefereeRole,
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Eliminar rol'),
                    ),
                  ],
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

String? _refereeMatchRole(Map<String, dynamic> match, Set<String> refereeIds) {
  const assignments = <(String, String)>[
    ('refereeOne', 'Árbitro de campo 1'),
    ('refereeTwo', 'Árbitro de campo 2'),
    ('timekeeper', 'Cronometrista'),
    ('scorer', 'Anotador'),
  ];

  for (final (field, label) in assignments) {
    final assignedIds = <String>{
      if (match[field] != null) match[field].toString(),
      if (match['${field}Ids'] is List)
        ...(match['${field}Ids'] as List).map((id) => id.toString()),
    };
    if (assignedIds.intersection(refereeIds).isNotEmpty) return label;
  }

  final officialIds = match['officialIds'];
  if (officialIds is List &&
      officialIds.map((id) => id.toString()).any(refereeIds.contains)) {
    return 'Oficial del partido';
  }
  return null;
}

bool _isCompletedMatch(Map<String, dynamic> match) {
  final status = (match['status'] ?? '').toString().trim().toLowerCase();
  return {'finished', 'finalizado', 'finalizada', 'completed'}.contains(status);
}

DateTime? _matchDate(Map<String, dynamic> match) {
  final value = match['scheduledAt'] ?? match['date'] ?? match['fecha'];
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  if (value is String) return DateTime.tryParse(value);
  return null;
}

class _RefereeMatchTile extends StatelessWidget {
  const _RefereeMatchTile({required this.data, required this.role});

  final Map<String, dynamic> data;
  final String role;

  @override
  Widget build(BuildContext context) {
    final home = _matchText(data, [
      'homeTeamName',
      'localName',
      'homeTeam',
      'local',
    ]);
    final away = _matchText(data, [
      'awayTeamName',
      'visitorName',
      'awayTeam',
      'visitante',
    ]);
    final date = _matchDate(data);
    final dateLabel = date == null
        ? 'Fecha por definir'
        : '${date.toLocal()}'.substring(0, 16);
    final venue = _matchText(data, ['venue', 'sede', 'cancha']);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.sports_handball)),
        title: Text(
          '$home vs $away',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          [role, dateLabel, if (venue.isNotEmpty) venue].join(' · '),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}

String _matchText(Map<String, dynamic> data, List<String> fields) {
  for (final field in fields) {
    final value = data[field]?.toString().trim() ?? '';
    if (value.isNotEmpty) return value;
  }
  return 'Por definir';
}

/// ES: Vista de datos básicos de un perfil asociado a un rol.
/// EN: Basic profile view for an account associated with a role.
class RoleProfileScreen extends StatelessWidget {
  /// ES: Crea la ficha con título y datos de perfil.
  /// EN: Creates the profile view with a title and profile data.
  const RoleProfileScreen({required this.title, required this.data, super.key});
  final String title;
  final Map<String, dynamic> data;

  /// ES: Construye la ficha con nombre y datos de contacto.
  /// EN: Builds the profile with name and contact details.
  @override
  Widget build(BuildContext context) {
    final name =
        data['displayName']?.toString() ??
        data['nombre']?.toString() ??
        'Usuario';
    final email =
        data['email']?.toString() ??
        data['correo']?.toString() ??
        'No registrado';
    final phone =
        data['phone']?.toString() ??
        data['telefono']?.toString() ??
        'No registrado';
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      bottomNavigationBar: const AppBottomNavigationBar(selectedIndex: null),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          CircleAvatar(
            radius: 34,
            child: Text(name.substring(0, 1).toUpperCase()),
          ),
          const SizedBox(height: 12),
          Center(
            child: Text(
              name,
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 20),
          Card(
            child: ListTile(title: const Text('Correo'), subtitle: Text(email)),
          ),
          Card(
            child: ListTile(
              title: const Text('Teléfono'),
              subtitle: Text(phone),
            ),
          ),
        ],
      ),
    );
  }
}

/// ES: Formulario administrativo para buscar o registrar un árbitro.
/// EN: Admin form for finding or registering a referee.
class NewRefereeScreen extends StatefulWidget {
  /// ES: Crea el formulario de alta de árbitro.
  /// EN: Creates the referee registration form.
  const NewRefereeScreen({this.initialDocument, this.initialUserId, super.key});

  final String? initialDocument;
  final String? initialUserId;

  /// ES: Crea el estado que administra la búsqueda y el formulario.
  /// EN: Creates the state that manages search and form data.
  @override
  State<NewRefereeScreen> createState() => _NewRefereeScreenState();
}

class _NewRefereeScreenState extends State<NewRefereeScreen> {
  final _formKey = GlobalKey<FormState>();
  final _document = TextEditingController();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  bool _loading = false;
  bool _searched = false;
  String _accreditation = 'municipal';
  String _existingAccreditation = 'municipal';
  DocumentReference<Map<String, dynamic>>? _userRef;

  @override
  void initState() {
    super.initState();
    final document = widget.initialDocument;
    if (document != null && document.isNotEmpty) {
      _document.text = document;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _findByDocument();
      });
    }
  }

  /// ES: Limita los niveles disponibles según el historial de acreditación.
  /// EN: Limits available levels based on existing accreditation.
  List<String> get _availableAccreditations {
    final levels = <String>['municipal'];
    if (_userRef != null ||
        _existingAccreditation == 'departamental' ||
        _existingAccreditation == 'nacional') {
      levels.add('departamental');
    }
    if (_existingAccreditation == 'nacional') levels.add('nacional');
    return levels;
  }

  /// ES: Libera los controladores de texto del formulario.
  /// EN: Releases the form's text controllers.
  @override
  void dispose() {
    _document.dispose();
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    super.dispose();
  }

  String _registrationValue(dynamic registrations, String field) {
    if (registrations is! Map) return '';
    for (final record in registrations.values) {
      if (record is! Map) continue;
      final value = record[field]?.toString().trim() ?? '';
      if (value.isNotEmpty) return value;
    }
    return '';
  }

  String _firstNonEmpty(Iterable<dynamic> values) {
    for (final value in values) {
      final text = value?.toString().trim() ?? '';
      if (text.isNotEmpty) return text;
    }
    return '';
  }

  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>>
  _findAccountsWithNormalizedDocument(
    CollectionReference<Map<String, dynamic>> users,
    String normalizedDocument,
  ) async {
    if (normalizedDocument.isEmpty) return [];
    final accounts = await users.get();
    return accounts.docs
        .where(
          (account) =>
              !RefereeDirectory.isDirectoryProfileId(account.id) &&
              RefereeDirectory.matchesDocument(
                account.data(),
                normalizedDocument,
              ),
        )
        .toList();
  }

  DocumentSnapshot<Map<String, dynamic>>? _preferredAccount(
    Iterable<DocumentSnapshot<Map<String, dynamic>>> accounts,
  ) {
    final candidates =
        accounts
            .where(
              (account) => !RefereeDirectory.isDirectoryProfileId(account.id),
            )
            .toList()
          ..sort((a, b) {
            if (_preferAccount(a, b)) return -1;
            if (_preferAccount(b, a)) return 1;
            return 0;
          });
    final preferredUserId = widget.initialUserId;
    if (preferredUserId != null) {
      for (final account in candidates) {
        if (account.id == preferredUserId) return account;
      }
    }
    return candidates.firstOrNull;
  }

  /// ES: Busca perfiles por documento y precarga sus datos si existen.
  /// EN: Searches profiles by identity document and loads any matching data.
  Future<void> _findByDocument() async {
    final document = _document.text.trim();
    if (document.isEmpty) return;
    setState(() => _loading = true);
    try {
      final firestore = FirebaseFirestore.instance;
      final preferredUserId = widget.initialUserId;
      if (preferredUserId != null &&
          preferredUserId.isNotEmpty &&
          !RefereeDirectory.isDirectoryProfileId(preferredUserId)) {
        final preferred = await firestore
            .collection('users')
            .doc(preferredUserId)
            .get();
        final preferredDocument =
            (preferred.data()?['document'] ??
                    preferred.data()?['documentNumber'])
                ?.toString()
                .trim();
        if (preferred.exists &&
            RefereeDirectory.normalizeDocument(preferredDocument) ==
                RefereeDirectory.normalizeDocument(document)) {
          setState(() {
            _searched = true;
            _userRef = preferred.reference;
            _name.text =
                preferred.data()?['displayName']?.toString() ??
                preferred.data()?['nombre']?.toString() ??
                '';
            _email.text =
                preferred.data()?['email']?.toString() ??
                preferred.data()?['correo']?.toString() ??
                '';
            _phone.text =
                preferred.data()?['phone']?.toString() ??
                preferred.data()?['telefono']?.toString() ??
                '';
            final savedLevel =
                preferred.data()?['accreditation']?.toString() ??
                preferred.data()?['nivel']?.toString() ??
                'municipal';
            _existingAccreditation =
                ['municipal', 'departamental', 'nacional'].contains(savedLevel)
                ? savedLevel
                : 'municipal';
            _accreditation = _existingAccreditation;
          });
          return;
        }
      }
      final users = firestore.collection('users');
      final userResults = await Future.wait([
        users.where('document', isEqualTo: document).get(),
        users.where('documentNumber', isEqualTo: document).get(),
        users.where('numeroDocumento', isEqualTo: document).get(),
        users.where('cedula', isEqualTo: document).get(),
      ]);
      final accountMatches =
          <String, QueryDocumentSnapshot<Map<String, dynamic>>>{
            for (final result in userResults)
              for (final account in result.docs)
                if (!RefereeDirectory.isDirectoryProfileId(account.id) &&
                    RefereeDirectory.matchesDocument(
                      account.data(),
                      RefereeDirectory.normalizeDocument(document),
                    ))
                  account.id: account,
          };
      if (!mounted) return;

      DocumentSnapshot<Map<String, dynamic>>? match;
      if (accountMatches.length == 1) {
        match = accountMatches.values.single;
      } else if (accountMatches.length > 1) {
        match = _preferredAccount(accountMatches.values);
      } else {
        final directory = firestore.collection('profile_directory');
        final directoryResults = await Future.wait([
          directory.where('document', isEqualTo: document).get(),
          directory.where('documentNumber', isEqualTo: document).get(),
          directory.where('numeroDocumento', isEqualTo: document).get(),
          directory.where('cedula', isEqualTo: document).get(),
        ]);
        final directoryMatches =
            <String, DocumentSnapshot<Map<String, dynamic>>>{};
        for (final result in directoryResults) {
          for (final profile in result.docs) {
            directoryMatches[profile.id] = profile;
          }
        }
        final legacy = await directory
            .doc('document_${document.replaceAll('/', '_')}')
            .get();
        if (legacy.exists) directoryMatches[legacy.id] = legacy;
        if (directoryMatches.isNotEmpty) {
          final normalizedMatches = await _findAccountsWithNormalizedDocument(
            users,
            RefereeDirectory.normalizeDocument(document),
          );
          for (final account in normalizedMatches) {
            accountMatches[account.id] = account;
          }
          if (!mounted) return;
          if (accountMatches.length > 1) {
            match = _preferredAccount(accountMatches.values);
          } else if (accountMatches.length == 1) {
            match = accountMatches.values.single;
          }
        }
        match ??= directoryMatches['document_${document.replaceAll('/', '_')}'];
        if (match == null && directoryMatches.isNotEmpty) {
          match = directoryMatches.values.first;
        }
      }
      if (match == null) {
        setState(() {
          _searched = true;
          _userRef = null;
          _name.clear();
          _email.clear();
          _phone.clear();
          _accreditation = 'municipal';
          _existingAccreditation = 'municipal';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No existe un usuario. Puedes completar el formulario para registrarlo.',
            ),
          ),
        );
        return;
      }
      final data = match.data() ?? const <String, dynamic>{};
      setState(() {
        _searched = true;
        _userRef = match!.reference;
        _name.text =
            data['displayName']?.toString() ?? data['nombre']?.toString() ?? '';
        _email.text =
            data['email']?.toString() ?? data['correo']?.toString() ?? '';
        _phone.text =
            data['phone']?.toString() ?? data['telefono']?.toString() ?? '';
        final savedLevel =
            data['accreditation']?.toString() ??
            data['nivel']?.toString() ??
            'municipal';
        _existingAccreditation =
            ['municipal', 'departamental', 'nacional'].contains(savedLevel)
            ? savedLevel
            : 'municipal';
        _accreditation = _existingAccreditation;
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// ES: Valida y guarda el perfil del árbitro y su nivel.
  /// EN: Validates and saves the referee profile and accreditation level.
  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || !_searched) return;
    setState(() => _loading = true);
    try {
      final users = FirebaseFirestore.instance.collection('users');
      final directory = FirebaseFirestore.instance.collection(
        'profile_directory',
      );
      final documentNumber = _document.text.trim();
      final normalizedDocument = RefereeDirectory.normalizeDocument(
        documentNumber,
      );
      final email = _email.text.trim().toLowerCase();
      final userMatches = await Future.wait([
        users.where('document', isEqualTo: documentNumber).get(),
        users.where('documentNumber', isEqualTo: documentNumber).get(),
      ]);
      final matchedDocs = <String, DocumentSnapshot<Map<String, dynamic>>>{
        for (final result in userMatches)
          for (final doc in result.docs)
            if (!RefereeDirectory.isDirectoryProfileId(doc.id) &&
                RefereeDirectory.matchesDocument(
                  doc.data(),
                  normalizedDocument,
                ))
              doc.id: doc,
      };
      if (_userRef != null &&
          _userRef!.parent.id == 'users' &&
          !RefereeDirectory.isDirectoryProfileId(_userRef!.id)) {
        final current = await _userRef!.get();
        if (current.exists) {
          matchedDocs[current.id] = current;
        }
      }

      final directoryQueries = await Future.wait([
        directory.where('document', isEqualTo: documentNumber).get(),
        directory.where('documentNumber', isEqualTo: documentNumber).get(),
        directory.where('numeroDocumento', isEqualTo: documentNumber).get(),
        directory.where('cedula', isEqualTo: documentNumber).get(),
      ]);
      final matchedProfiles = <String, DocumentSnapshot<Map<String, dynamic>>>{
        for (final result in directoryQueries)
          for (final profile in result.docs) profile.id: profile,
      };
      final legacyProfile = await directory
          .doc('document_${documentNumber.replaceAll('/', '_')}')
          .get();
      if (legacyProfile.exists) {
        final legacyData = legacyProfile.data() ?? const <String, dynamic>{};
        final hasDocumentFields = [
          legacyData['document'],
          legacyData['documentNumber'],
          legacyData['numeroDocumento'],
          legacyData['cedula'],
        ].any((value) => RefereeDirectory.normalizeDocument(value).isNotEmpty);
        if (hasDocumentFields &&
            !RefereeDirectory.matchesDocument(legacyData, normalizedDocument)) {
          throw StateError(
            'El índice de esta ficha ya pertenece a otro documento. No se modificó ningún perfil.',
          );
        }
      }
      if (legacyProfile.exists) {
        matchedProfiles[legacyProfile.id] = legacyProfile;
      }
      if (matchedProfiles.isNotEmpty) {
        for (final account in await _findAccountsWithNormalizedDocument(
          users,
          normalizedDocument,
        )) {
          matchedDocs[account.id] = account;
        }
      }
      final existingDirectory = <String, dynamic>{};
      final existingProfileRoles = <String>{};
      final linkedUserIds = <String>{};
      final approvedUserIds = <String>{};
      for (final profile in matchedProfiles.values) {
        final data = profile.data() ?? <String, dynamic>{};
        final hasDocumentFields = [
          data['document'],
          data['documentNumber'],
          data['numeroDocumento'],
          data['cedula'],
        ].any((value) => RefereeDirectory.normalizeDocument(value).isNotEmpty);
        if (hasDocumentFields &&
            !RefereeDirectory.matchesDocument(data, normalizedDocument)) {
          continue;
        }
        if (!hasDocumentFields &&
            (!profile.id.startsWith('document_') ||
                RefereeDirectory.normalizeDocument(
                      profile.id.substring('document_'.length),
                    ) !=
                    normalizedDocument)) {
          continue;
        }
        existingDirectory.addAll(data);
        existingProfileRoles.addAll(
          (data['roles'] as List? ?? const [])
              .map((role) => role.toString().trim().toLowerCase())
              .where((role) => role.isNotEmpty),
        );
        final legacyProfileRole = data['rol']?.toString().trim().toLowerCase();
        if (legacyProfileRole != null && legacyProfileRole.isNotEmpty) {
          existingProfileRoles.add(legacyProfileRole);
        }

        final approvedUid = data['approvedUid']?.toString().trim() ?? '';
        if (approvedUid.isNotEmpty) {
          linkedUserIds.add(approvedUid);
          approvedUserIds.add(approvedUid);
        }
        for (final field in ['uid', 'userId']) {
          final uid = data[field]?.toString().trim() ?? '';
          if (uid.isNotEmpty) linkedUserIds.add(uid);
        }
        if (!profile.id.startsWith('document_')) {
          linkedUserIds.add(profile.id);
        }
      }

      for (final uid in linkedUserIds) {
        if (RefereeDirectory.isDirectoryProfileId(uid)) continue;
        if (matchedDocs.containsKey(uid)) continue;
        final linkedAccount = await users.doc(uid).get();
        if (linkedAccount.exists &&
            (RefereeDirectory.matchesDocument(
                  linkedAccount.data() ?? const {},
                  normalizedDocument,
                ) ||
                (approvedUserIds.contains(uid) &&
                    RefereeDirectory.normalizeDocument(
                      linkedAccount.data()?['document'] ??
                          linkedAccount.data()?['documentNumber'] ??
                          linkedAccount.data()?['numeroDocumento'] ??
                          linkedAccount.data()?['cedula'],
                    ).isEmpty))) {
          matchedDocs[uid] = linkedAccount;
        }
      }

      final accountCandidates = matchedDocs.values.where((account) {
        if (RefereeDirectory.isDirectoryProfileId(account.id)) return false;
        final data = account.data() ?? const <String, dynamic>{};
        return RefereeDirectory.matchesDocument(data, normalizedDocument) ||
            (approvedUserIds.contains(account.id) &&
                RefereeDirectory.normalizeDocument(
                  data['document'] ??
                      data['documentNumber'] ??
                      data['numeroDocumento'] ??
                      data['cedula'],
                ).isEmpty);
      }).toList();
      DocumentSnapshot<Map<String, dynamic>>? accountToUpdate;
      if (_userRef != null && _userRef!.parent.id == 'users') {
        accountToUpdate = accountCandidates
            .where((account) => account.id == _userRef!.id)
            .firstOrNull;
      }
      accountToUpdate ??= _preferredAccount(accountCandidates);
      if (accountToUpdate != null) {
        final existingData = accountToUpdate.data() ?? <String, dynamic>{};
        final existingDocument = RefereeDirectory.normalizeDocument(
          existingData['document'] ??
              existingData['documentNumber'] ??
              existingData['numeroDocumento'] ??
              existingData['cedula'],
        );
        if (existingDocument.isNotEmpty &&
            existingDocument != normalizedDocument) {
          throw StateError(
            'La cuenta seleccionada tiene registrado otro documento.',
          );
        }
        if (existingDocument.isEmpty &&
            !approvedUserIds.contains(accountToUpdate.id)) {
          throw StateError(
            'No se pudo confirmar el documento de la cuenta vinculada.',
          );
        }
      }
      existingProfileRoles.add('arbitro');

      final batch = FirebaseFirestore.instance.batch();
      if (accountToUpdate != null) {
        final roles = <String>{};
        for (final account in accountCandidates) {
          final data = account.data() ?? const <String, dynamic>{};
          roles.addAll(
            (data['roles'] as List? ?? const [])
                .map((role) => role.toString().trim().toLowerCase())
                .where((role) => role.isNotEmpty),
          );
          final primaryRole = data['rol']?.toString().trim().toLowerCase();
          if (primaryRole != null && primaryRole.isNotEmpty) {
            roles.add(primaryRole);
          }
        }
        roles.addAll(existingProfileRoles);
        roles.add('arbitro');
        existingProfileRoles.addAll(roles);
        final directoryTeamName =
            existingDirectory['teamName']?.toString().trim().isNotEmpty == true
            ? existingDirectory['teamName'].toString().trim()
            : _registrationValue(
                existingDirectory['coachRegistrations'],
                'teamName',
              );
        final directoryClubName =
            existingDirectory['clubName']?.toString().trim().isNotEmpty == true
            ? existingDirectory['clubName'].toString().trim()
            : _registrationValue(
                existingDirectory['coachRegistrations'],
                'clubName',
              );
        for (final account in accountCandidates) {
          final existingData = account.data() ?? const <String, dynamic>{};
          final coachRegistrations = _mergeRegistrationRecords(
            existingDirectory['coachRegistrations'],
            existingData['coachRegistrations'],
          );
          final playerRegistrations = _mergeRegistrationRecords(
            existingDirectory['playerRegistrations'],
            existingData['playerRegistrations'],
          );
          final directoryShirtNumber = _firstNonEmpty([
            existingDirectory['shirtNumber'],
            _registrationValue(
              existingDirectory['playerRegistrations'],
              'shirtNumber',
            ),
          ]);
          final directoryPosition = _firstNonEmpty([
            existingDirectory['position'],
            _registrationValue(
              existingDirectory['playerRegistrations'],
              'position',
            ),
          ]);
          batch.set(account.reference, {
            'uid': account.id,
            'rol': FieldValue.delete(),
            'displayName': _name.text.trim().isNotEmpty
                ? _name.text.trim()
                : (existingData['displayName'] ?? ''),
            'email': email.isNotEmpty ? email : existingData['email'] ?? '',
            'phone': _phone.text.trim().isNotEmpty
                ? _phone.text.trim()
                : existingData['phone'] ?? '',
            'document': documentNumber,
            'documentNumber': documentNumber,
            'category': _accreditation,
            'accreditation': _accreditation,
            'certifications': FieldValue.delete(),
            'experience': FieldValue.delete(),
            'specialty': FieldValue.delete(),
            'roles': roles.toList(),
            if (coachRegistrations.isNotEmpty)
              'coachRegistrations': coachRegistrations,
            if (playerRegistrations.isNotEmpty)
              'playerRegistrations': playerRegistrations,
            if (existingData['shirtNumber'] == null &&
                directoryShirtNumber.isNotEmpty)
              'shirtNumber':
                  int.tryParse(directoryShirtNumber) ?? directoryShirtNumber,
            if ((existingData['position']?.toString().trim().isEmpty ?? true) &&
                directoryPosition.isNotEmpty)
              'position': directoryPosition,
            if ((existingData['teamName']?.toString().trim().isEmpty ?? true) &&
                directoryTeamName.isNotEmpty)
              'teamName': directoryTeamName,
            if ((existingData['clubName']?.toString().trim().isEmpty ?? true) &&
                directoryClubName.isNotEmpty)
              'clubName': directoryClubName,
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        }
      }
      final directoryRef = directory.doc(
        'document_${documentNumber.replaceAll('/', '_')}',
      );
      batch.set(directoryRef, {
        'document': documentNumber,
        'documentNumber': documentNumber,
        'displayName': _name.text.trim().isNotEmpty
            ? _name.text.trim()
            : existingDirectory['displayName'] ?? '',
        if (email.isNotEmpty || existingDirectory['email'] != null)
          'email': email.isNotEmpty ? email : existingDirectory['email'],
        if (_phone.text.trim().isNotEmpty || existingDirectory['phone'] != null)
          'phone': _phone.text.trim().isNotEmpty
              ? _phone.text.trim()
              : existingDirectory['phone'],
        'category': _accreditation,
        'accreditation': _accreditation,
        'certifications': FieldValue.delete(),
        'experience': FieldValue.delete(),
        'specialty': FieldValue.delete(),
        'roles': existingProfileRoles.toList(),
        'leagueReferee': true,
        if (accountToUpdate != null)
          'approvedUid': accountToUpdate.id
        else
          'approvedUid': FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      await batch.commit();
      if (accountToUpdate != null) {
        final verifiedAccount = await users
            .doc(accountToUpdate.id)
            .get(const GetOptions(source: Source.server));
        final verifiedData = verifiedAccount.data() ?? <String, dynamic>{};
        final verifiedRoles = (verifiedData['roles'] as List? ?? const [])
            .map((role) => role.toString().trim().toLowerCase())
            .toSet();
        final savedAccreditation =
            verifiedData['accreditation']?.toString().trim() ?? '';
        final verifiedAccreditation = savedAccreditation.isNotEmpty
            ? savedAccreditation
            : verifiedData['category']?.toString().trim() ?? '';
        if (!verifiedRoles.contains('arbitro') ||
            verifiedAccreditation != _accreditation) {
          throw StateError(
            'Firestore no confirmó la actualización de la ficha en la cuenta vinculada.',
          );
        }
      }
      if (mounted) Navigator.pop(context, true);
    } on FirebaseException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('No se pudo guardar el árbitro: ${error.code}'),
          ),
        );
      }
    } on StateError catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// ES: Convierte el nivel de acreditación en su etiqueta legible.
  /// EN: Converts an accreditation level into its readable label.
  String _levelLabel(String level) => RefereeAccreditations.label(level);

  /// ES: Construye los campos de búsqueda, perfil y acreditación.
  /// EN: Builds the search, profile, and accreditation form fields.
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.initialDocument == null ? 'Nuevo árbitro' : 'Editar árbitro',
      ),
    ),
    bottomNavigationBar: const AppBottomNavigationBar(selectedIndex: null),
    body: Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextFormField(
            controller: _document,
            decoration: InputDecoration(
              labelText: 'Número de documento',
              suffixIcon: IconButton(
                onPressed: _loading ? null : _findByDocument,
                tooltip: 'Buscar usuario',
                icon: _loading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.search),
              ),
              border: OutlineInputBorder(),
            ),
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onFieldSubmitted: (_) => _findByDocument(),
            validator: (value) => value == null || value.trim().isEmpty
                ? 'Ingresa el documento'
                : null,
          ),
          const SizedBox(height: 20),
          TextFormField(
            controller: _name,
            enabled: _searched,
            decoration: const InputDecoration(
              labelText: 'Nombre',
              border: OutlineInputBorder(),
            ),
            validator: (value) => value == null || value.trim().isEmpty
                ? 'Campo requerido'
                : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _email,
            enabled: _searched,
            decoration: const InputDecoration(
              labelText: 'Correo',
              border: OutlineInputBorder(),
            ),
            keyboardType: TextInputType.emailAddress,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _phone,
            enabled: _searched,
            decoration: const InputDecoration(
              labelText: 'Número de teléfono',
              border: OutlineInputBorder(),
            ),
            keyboardType: TextInputType.phone,
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: _availableAccreditations.contains(_accreditation)
                ? _accreditation
                : _availableAccreditations.first,
            decoration: const InputDecoration(
              labelText: 'Acreditación o nivel',
              hintText: 'Selecciona el nivel del árbitro',
              prefixIcon: Icon(Icons.workspace_premium_outlined),
              border: OutlineInputBorder(),
            ),
            isExpanded: true,
            icon: const Icon(Icons.keyboard_arrow_down_rounded),
            items: _availableAccreditations
                .map(
                  (level) => DropdownMenuItem(
                    value: level,
                    child: Text(_levelLabel(level)),
                  ),
                )
                .toList(),
            onChanged: _searched
                ? (value) =>
                      setState(() => _accreditation = value ?? 'municipal')
                : null,
          ),
          const SizedBox(height: 8),
          Text(
            'Municipal: básico. Departamental: requiere municipal. Nacional: requiere departamental.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 20),
          if (!_searched)
            const Text(
              'Busca por documento para cargar los datos existentes o registrar un árbitro nuevo.',
            ),
          if (_searched && _userRef == null)
            const Text(
              'No se encontró una cuenta. Completa los datos para crear la ficha; la cuenta deberá ser revisada por un administrador para vincularse.',
            ),
          if (_searched && _userRef?.parent.id == 'users')
            const Card(
              child: ListTile(
                leading: Icon(Icons.verified_user_outlined),
                title: Text('Aprobación de vinculación'),
                subtitle: Text(
                  'Al guardar este perfil como administrador de liga, se autorizará la vinculación de esta cuenta por su número de documento.',
                ),
              ),
            ),
          if (_searched && _userRef?.parent.id == 'profile_directory')
            const Card(
              child: ListTile(
                leading: Icon(Icons.info_outline),
                title: Text('Ficha sin cuenta vinculada'),
                subtitle: Text(
                  'Este guardado actualizará la ficha de liga. Para aprobar una vinculación, debe existir una cuenta con el mismo documento.',
                ),
              ),
            ),
          FilledButton.icon(
            onPressed: _loading || !_searched ? null : _save,
            icon: const Icon(Icons.save_outlined),
            label: Text(
              _loading
                  ? 'Guardando...'
                  : widget.initialDocument == null
                  ? 'Guardar árbitro'
                  : 'Actualizar información',
            ),
          ),
        ],
      ),
    ),
  );
}
