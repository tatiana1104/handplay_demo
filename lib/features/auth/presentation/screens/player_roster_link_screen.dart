import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../shared/widgets/app_bottom_navigation_bar.dart';
import '../../../tournaments/domain/tournament_permissions.dart';
import '../bloc/auth_bloc.dart';
import '../bloc/auth_state.dart';
import '../../domain/player_profile_merger.dart';

class PlayerRosterLinkScreen extends StatefulWidget {
  const PlayerRosterLinkScreen({super.key});

  @override
  State<PlayerRosterLinkScreen> createState() => _PlayerRosterLinkScreenState();
}

class _PlayerRosterLinkScreenState extends State<PlayerRosterLinkScreen> {
  final _document = TextEditingController();
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _accounts = [];
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _rosterProfiles = [];
  final _sourceAccountIds = <String>{};
  final _rosterProfileIds = <String>{};
  String? _targetUid;
  String? _errorMessage;
  bool _searching = false;
  bool _saving = false;

  @override
  void dispose() {
    _document.dispose();
    super.dispose();
  }

  String _normalizeDocument(dynamic value) => (value?.toString() ?? '')
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]'), '');

  String _firstNonEmpty(Iterable<dynamic> values) {
    for (final value in values) {
      final text = value?.toString().trim() ?? '';
      if (text.isNotEmpty) return text;
    }
    return '';
  }

  bool _matchesDocument(
    Map<String, dynamic> data,
    String document, {
    String? profileId,
  }) {
    final values = [
      data['document'],
      data['documentNumber'],
      data['numeroDocumento'],
      data['cedula'],
    ].map(_normalizeDocument).where((value) => value.isNotEmpty).toList();
    if (values.isNotEmpty) {
      return values.toSet().length == 1 && values.first == document;
    }
    return profileId != null &&
        profileId.startsWith('document_') &&
        _normalizeDocument(profileId.substring('document_'.length)) == document;
  }

  bool _isPlayerProfile(Map<String, dynamic> data) {
    final roles = [
      if (data['roles'] is List) ...data['roles'] as List,
      data['role'],
      data['rol'],
    ].whereType<String>().map((role) => role.trim().toLowerCase());
    final registrations = data['playerRegistrations'];
    return (registrations is Map && registrations.isNotEmpty) ||
        roles.any(const {'jugador', 'player'}.contains);
  }

  Future<void> _search() async {
    final normalizedDocument = _normalizeDocument(_document.text);
    if (normalizedDocument.isEmpty) {
      setState(() {
        _errorMessage = 'Ingresa un documento válido para buscar.';
        _accounts = [];
        _rosterProfiles = [];
      });
      return;
    }

    setState(() {
      _searching = true;
      _errorMessage = null;
      _accounts = [];
      _rosterProfiles = [];
      _sourceAccountIds.clear();
      _rosterProfileIds.clear();
      _targetUid = null;
    });

    try {
      final firestore = FirebaseFirestore.instance;
      final results = await Future.wait([
        firestore.collection('users').get(),
        firestore.collection('profile_directory').get(),
      ]);
      final accounts =
          results[0].docs
              .where(
                (account) =>
                    !account.id.startsWith('document_') &&
                    _matchesDocument(account.data(), normalizedDocument),
              )
              .toList()
            ..sort(
              (left, right) => _accountLabel(
                left.data(),
              ).compareTo(_accountLabel(right.data())),
            );
      final profiles =
          results[1].docs
              .where(
                (profile) =>
                    _isPlayerProfile(profile.data()) &&
                    _matchesDocument(
                      profile.data(),
                      normalizedDocument,
                      profileId: profile.id,
                    ),
              )
              .toList()
            ..sort(
              (left, right) => _profileLabel(
                left.data(),
              ).compareTo(_profileLabel(right.data())),
            );

      if (!mounted) return;
      setState(() {
        _accounts = accounts;
        _rosterProfiles = profiles;
        if (accounts.length == 1) _targetUid = accounts.single.id;
        if (profiles.length == 1) {
          _rosterProfileIds.add(profiles.single.id);
        }
        if (accounts.isEmpty) {
          _errorMessage =
              'No se encontró una cuenta con ese documento. La persona debe crear su cuenta primero.';
        } else if (profiles.isEmpty && accounts.length == 1) {
          _errorMessage =
              'No se encontraron fichas de jugador para ese documento.';
        }
      });
    } on FirebaseException catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage =
            'No se pudo buscar la información (${error.code}). Verifica que tu cuenta tenga permisos de administración.';
      });
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  String _accountLabel(Map<String, dynamic> data) => _firstNonEmpty([
    data['displayName'],
    data['name'],
    data['nombre'],
    data['email'],
    data['correo'],
  ]);

  String _profileLabel(Map<String, dynamic> data) => _firstNonEmpty([
    data['leagueName'],
    data['displayName'],
    data['name'],
    data['nombre'],
  ]);

  Future<bool> _confirmMerge({
    required int sourceAccounts,
    required int rosterProfiles,
    required bool transferLinkedProfiles,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirmar unificación'),
        content: Text(
          'Se copiarán datos de $sourceAccounts cuenta(s) y $rosterProfiles ficha(s) al perfil seleccionado. '
          'Los registros de origen se conservarán marcados como migrados. '
          'No se eliminan cuentas Auth ni se copian roles o correos de otras cuentas. '
          'El acceso a la app con una cuenta migrada quedará bloqueado.'
          '${transferLinkedProfiles ? '\n\nUna o más fichas ya estaban vinculadas a otra cuenta; se cambiará el UID receptor.' : ''}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Unificar'),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _mergeSelected() async {
    final targetUid = _targetUid;
    final normalizedDocument = _normalizeDocument(_document.text);
    if (targetUid == null) {
      setState(
        () => _errorMessage = 'Selecciona la cuenta que conservará los datos.',
      );
      return;
    }

    final selectedSourceAccounts = _accounts
        .where(
          (account) =>
              account.id != targetUid && _sourceAccountIds.contains(account.id),
        )
        .toList();
    final selectedProfiles = _rosterProfiles
        .where((profile) => _rosterProfileIds.contains(profile.id))
        .toList();
    if (selectedSourceAccounts.isEmpty && selectedProfiles.isEmpty) {
      setState(() => _errorMessage = 'Selecciona al menos un origen de datos.');
      return;
    }

    final transferLinkedProfiles = selectedProfiles.any((profile) {
      final linkedUid = profile.data()['linkedUid']?.toString().trim() ?? '';
      return linkedUid.isNotEmpty && linkedUid != targetUid;
    });
    if (!await _confirmMerge(
      sourceAccounts: selectedSourceAccounts.length,
      rosterProfiles: selectedProfiles.length,
      transferLinkedProfiles: transferLinkedProfiles,
    )) {
      return;
    }

    setState(() {
      _saving = true;
      _errorMessage = null;
    });
    try {
      final firestore = FirebaseFirestore.instance;
      final targetRef = firestore.collection('users').doc(targetUid);
      final sourceAccountRefs = selectedSourceAccounts
          .map((account) => firestore.collection('users').doc(account.id))
          .toList();
      final rosterRefs = selectedProfiles
          .map(
            (profile) =>
                firestore.collection('profile_directory').doc(profile.id),
          )
          .toList();

      await firestore.runTransaction((transaction) async {
        final targetSnapshot = await transaction.get(targetRef);
        final sourceSnapshots = <DocumentSnapshot<Map<String, dynamic>>>[];
        for (final ref in sourceAccountRefs) {
          sourceSnapshots.add(await transaction.get(ref));
        }
        final rosterSnapshots = <DocumentSnapshot<Map<String, dynamic>>>[];
        for (final ref in rosterRefs) {
          rosterSnapshots.add(await transaction.get(ref));
        }

        final targetData = targetSnapshot.data();
        if (!targetSnapshot.exists ||
            targetData == null ||
            (targetData['uid'] != null &&
                targetData['uid'].toString() != targetUid) ||
            !_matchesDocument(targetData, normalizedDocument)) {
          throw StateError(
            'La cuenta destino cambió o ya no coincide con el documento.',
          );
        }
        final targetMergedIntoUid =
            targetData['mergedIntoUid']?.toString().trim() ?? '';
        if (targetMergedIntoUid.isNotEmpty &&
            targetMergedIntoUid != targetUid) {
          throw StateError('La cuenta destino ya fue migrada a otra cuenta.');
        }

        final sourceData = <Map<String, dynamic>>[];
        for (final snapshot in sourceSnapshots) {
          final data = snapshot.data();
          if (!snapshot.exists ||
              data == null ||
              snapshot.id == targetUid ||
              (data['uid'] != null && data['uid'].toString() != snapshot.id) ||
              !_matchesDocument(data, normalizedDocument)) {
            throw StateError(
              'Una cuenta de origen ya no coincide con el documento.',
            );
          }
          final mergedIntoUid = data['mergedIntoUid']?.toString().trim() ?? '';
          if (mergedIntoUid.isNotEmpty && mergedIntoUid != targetUid) {
            throw StateError(
              'Una cuenta de origen ya fue migrada a otra cuenta.',
            );
          }
          final roles = [
            if (data['roles'] is List) ...data['roles'] as List,
            data['rol'],
          ].whereType<String>().map((role) => role.trim().toLowerCase());
          if (roles.any(const {'admin', 'admin_liga'}.contains)) {
            throw StateError(
              'No se pueden migrar cuentas administrativas con esta herramienta.',
            );
          }
          sourceData.add(data);
        }

        final rosterData = <Map<String, dynamic>>[];
        for (var index = 0; index < rosterSnapshots.length; index++) {
          final snapshot = rosterSnapshots[index];
          final data = snapshot.data();
          if (!snapshot.exists ||
              data == null ||
              !_isPlayerProfile(data) ||
              !_matchesDocument(
                data,
                normalizedDocument,
                profileId: snapshot.id,
              )) {
            throw StateError(
              'Una ficha ya no coincide con el documento o no es de jugador.',
            );
          }
          final approvedUid = data['approvedUid']?.toString().trim() ?? '';
          if (approvedUid.isNotEmpty && approvedUid != targetUid) {
            throw StateError(
              'Una ficha tiene un rol aprobado para otra cuenta. No se modificó.',
            );
          }
          final linkedUid = data['linkedUid']?.toString().trim() ?? '';
          if (linkedUid.isNotEmpty &&
              linkedUid != targetUid &&
              !transferLinkedProfiles) {
            throw StateError('La ficha ya está vinculada a otra cuenta.');
          }
          rosterData.add(data);
        }

        final merged = PlayerProfileMerger.merge(
          target: targetData,
          sourceAccounts: sourceData,
          rosterProfiles: rosterData,
          normalizedDocument: normalizedDocument,
        );
        transaction.set(targetRef, {
          ...merged,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));

        for (var index = 0; index < sourceSnapshots.length; index++) {
          final source = sourceSnapshots[index];
          transaction.set(sourceAccountRefs[index], {
            'mergedIntoUid': targetUid,
            if (source.data()?['mergedIntoUid'] != targetUid)
              'mergedAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        }

        for (var index = 0; index < rosterSnapshots.length; index++) {
          final profile = rosterSnapshots[index];
          final data = profile.data()!;
          transaction.set(rosterRefs[index], {
            'linkedUid': targetUid,
            if (data['linkedUid'] != targetUid)
              'linkedAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        }
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Los datos se unificaron correctamente.')),
      );
      await _search();
    } on StateError catch (error) {
      if (mounted) setState(() => _errorMessage = error.message);
    } on FirebaseException catch (error) {
      if (mounted) {
        setState(() {
          _errorMessage =
              'No se pudo completar la unificación (${error.code}). No se guardaron cambios.';
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _sectionTitle(String title, String subtitle) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final authState = context.watch<AuthBloc>().state;
    final roles = authState is AuthAuthenticated
        ? authState.user.roles
        : const <String>[];
    final isAdmin = hasTournamentAdminRole(roles: roles);
    if (!isAdmin) {
      return Scaffold(
        appBar: AppBar(title: const Text('Vincular ficha de jugador')),
        body: const Center(
          child: Text(
            'Esta herramienta está disponible solo para administración.',
          ),
        ),
      );
    }

    final canMerge =
        !_saving &&
        _targetUid != null &&
        (_rosterProfileIds.isNotEmpty ||
            _sourceAccountIds.any((id) => id != _targetUid));

    return Scaffold(
      appBar: AppBar(title: const Text('Vincular ficha de jugador')),
      bottomNavigationBar: const AppBottomNavigationBar(selectedIndex: null),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Busca por documento para comparar cuentas duplicadas y fichas de planilla. '
            'Elige la cuenta destino y selecciona los datos de origen que deben conservarse.',
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _document,
            enabled: !_searching && !_saving,
            keyboardType: TextInputType.text,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9 .-]')),
            ],
            decoration: InputDecoration(
              labelText: 'Número de documento',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                tooltip: 'Buscar cuentas y fichas',
                onPressed: _searching || _saving ? null : _search,
                icon: _searching
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.search),
              ),
            ),
            onSubmitted: (_) => _search(),
          ),
          if (_accounts.isNotEmpty) ...[
            _sectionTitle(
              'Cuenta que conservará la información',
              'Selecciona el perfil de la cuenta nueva o principal.',
            ),
            RadioGroup<String>(
              groupValue: _targetUid,
              onChanged: (value) {
                if (_saving || value == null) return;
                setState(() {
                  _targetUid = value;
                  _sourceAccountIds.remove(value);
                });
              },
              child: Column(
                children: _accounts.map((account) {
                  final data = account.data();
                  final details = _firstNonEmpty([
                    data['email'],
                    data['correo'],
                  ]);
                  return Card(
                    child: RadioListTile<String>(
                      value: account.id,
                      title: Text(
                        _accountLabel(data).isEmpty
                            ? 'Cuenta sin nombre'
                            : _accountLabel(data),
                      ),
                      subtitle: Text(
                        '${details.isEmpty ? 'Correo no registrado' : details}\nUID: ${account.id}',
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
          if (_accounts.length > 1) ...[
            _sectionTitle(
              'Cuentas de origen',
              'Marca solo cuentas antiguas o temporales cuyos datos quieras trasladar.',
            ),
            ..._accounts.where((account) => account.id != _targetUid).map((
              account,
            ) {
              final data = account.data();
              return Card(
                child: CheckboxListTile(
                  value: _sourceAccountIds.contains(account.id),
                  onChanged: _saving
                      ? null
                      : (selected) => setState(() {
                          if (selected == true) {
                            _sourceAccountIds.add(account.id);
                          } else {
                            _sourceAccountIds.remove(account.id);
                          }
                        }),
                  title: Text(
                    _accountLabel(data).isEmpty
                        ? 'Cuenta sin nombre'
                        : _accountLabel(data),
                  ),
                  subtitle: Text(
                    '${_firstNonEmpty([data['email'], data['correo']])}\nUID: ${account.id}',
                  ),
                ),
              );
            }),
          ],
          if (_rosterProfiles.isNotEmpty) ...[
            _sectionTitle(
              'Fichas de planilla',
              'Selecciona las fichas de jugador que se deben importar.',
            ),
            ..._rosterProfiles.map((profile) {
              final data = profile.data();
              final linkedUid = data['linkedUid']?.toString().trim() ?? '';
              return Card(
                child: CheckboxListTile(
                  value: _rosterProfileIds.contains(profile.id),
                  onChanged: _saving
                      ? null
                      : (selected) => setState(() {
                          if (selected == true) {
                            _rosterProfileIds.add(profile.id);
                          } else {
                            _rosterProfileIds.remove(profile.id);
                          }
                        }),
                  title: Text(
                    _profileLabel(data).isEmpty
                        ? 'Ficha sin nombre'
                        : _profileLabel(data),
                  ),
                  subtitle: Text(
                    linkedUid.isEmpty
                        ? 'ID: ${profile.id} · Sin vincular'
                        : 'ID: ${profile.id} · Vinculada a $linkedUid',
                  ),
                ),
              );
            }),
          ],
          if (_errorMessage != null) ...[
            const SizedBox(height: 12),
            Text(
              _errorMessage!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          if (_accounts.isNotEmpty || _rosterProfiles.isNotEmpty) ...[
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: canMerge ? _mergeSelected : null,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.merge_type),
              label: Text(
                _saving ? 'Unificando...' : 'Unificar datos seleccionados',
              ),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            'Los registros de origen se conservan marcados. No se borran cuentas de Firebase Authentication ni se transfieren roles.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
