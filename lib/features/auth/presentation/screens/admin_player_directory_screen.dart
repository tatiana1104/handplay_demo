import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../shared/widgets/app_bottom_navigation_bar.dart';
import '../../domain/entities/app_user.dart';
import '../../domain/player_directory_entry.dart';
import '../bloc/auth_bloc.dart';
import '../bloc/auth_state.dart';

class AdminPlayerDirectoryScreen extends StatefulWidget {
  const AdminPlayerDirectoryScreen({super.key});

  @override
  State<AdminPlayerDirectoryScreen> createState() =>
      _AdminPlayerDirectoryScreenState();
}

class _AdminPlayerDirectoryScreenState
    extends State<AdminPlayerDirectoryScreen> {
  final _searchController = TextEditingController();
  Future<List<PlayerDirectoryEntry>>? _playersFuture;
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = _authenticatedUser(context);
    if (user == null || !_isLeagueAdmin(user)) {
      return Scaffold(
        appBar: AppBar(title: const Text('Jugadores')),
        body: const Center(
          child: Text('Esta pantalla solo está disponible para la liga.'),
        ),
      );
    }

    _playersFuture ??= _loadPlayers();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Jugadores'),
        actions: [
          IconButton(
            tooltip: 'Actualizar lista',
            onPressed: _startRefresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      bottomNavigationBar: AppBottomNavigationBar(
        selectedIndex:
            user.roles.any((role) => role.trim().toLowerCase() == 'club')
            ? 4
            : 3,
        isAdmin: true,
      ),
      body: FutureBuilder<List<PlayerDirectoryEntry>>(
        future: _playersFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return _DirectoryMessage(
              message: _loadErrorMessage(snapshot.error),
              icon: Icons.cloud_off_outlined,
              onRefresh: _refresh,
            );
          }

          final players = snapshot.data ?? const <PlayerDirectoryEntry>[];
          final filteredPlayers = players
              .where((player) => _matchesSearch(player, _searchQuery))
              .toList();
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                TextField(
                  controller: _searchController,
                  onChanged: (value) =>
                      setState(() => _searchQuery = value.trim().toLowerCase()),
                  decoration: InputDecoration(
                    labelText: 'Buscar jugador',
                    hintText: 'Nombre, documento, correo o equipo',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _searchQuery.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Limpiar búsqueda',
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                            icon: const Icon(Icons.close),
                          ),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  '${filteredPlayers.length} de ${players.length} jugadores',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 8),
                if (filteredPlayers.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 36),
                    child: Center(
                      child: Text(
                        players.isEmpty
                            ? 'No se encontraron jugadores registrados.'
                            : 'No hay jugadores que coincidan con la búsqueda.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                else
                  for (final player in filteredPlayers)
                    Card(
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        leading: CircleAvatar(
                          child: Text(
                            player.name.isEmpty
                                ? '?'
                                : player.name[0].toUpperCase(),
                          ),
                        ),
                        title: Text(player.name),
                        subtitle: Text(_playerSummary(player)),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                _AdminPlayerDetailScreen(player: player),
                          ),
                        ),
                      ),
                    ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<List<PlayerDirectoryEntry>> _loadPlayers() async {
    final firestore = FirebaseFirestore.instance;
    final snapshots = await Future.wait<QuerySnapshot<Map<String, dynamic>>>([
      firestore.collection('users').get(),
      firestore.collection('profile_directory').get(),
      firestore.collectionGroup('registrations').get(),
    ]);
    final records = <PlayerDirectoryRecord>[
      for (final document in snapshots[0].docs)
        PlayerDirectoryRecord(
          collection: 'users',
          id: document.id,
          data: document.data(),
        ),
      for (final document in snapshots[1].docs)
        PlayerDirectoryRecord(
          collection: 'profile_directory',
          id: document.id,
          data: document.data(),
        ),
    ];
    for (final registration in snapshots[2].docs) {
      final tournamentId = registration.reference.parent.parent?.id;
      if (tournamentId == null) continue;
      records.addAll(
        PlayerDirectoryRecord.fromTeamRegistration(
          tournamentId: tournamentId,
          registrationId: registration.id,
          registration: registration.data(),
        ),
      );
    }
    return PlayerDirectoryEntry.group([...records]);
  }

  Future<void> _refresh() async {
    final future = _loadPlayers();
    setState(() => _playersFuture = future);
    try {
      await future;
    } on FirebaseException {
      // FutureBuilder displays the Firestore error in the screen.
    }
  }

  void _startRefresh() {
    setState(() => _playersFuture = _loadPlayers());
  }

  bool _matchesSearch(PlayerDirectoryEntry player, String query) {
    if (query.isEmpty) return true;
    return [
      player.name,
      player.document,
      player.email,
      player.team,
    ].any((value) => value.toLowerCase().contains(query));
  }

  String _playerSummary(PlayerDirectoryEntry player) {
    final details = <String>[
      if (player.document.isNotEmpty) 'Documento: ${player.document}',
      if (player.team.isNotEmpty) 'Equipo: ${player.team}',
      '${player.records.length} ${player.records.length == 1 ? 'ficha' : 'fichas'}',
    ];
    return details.join(' · ');
  }

  String _loadErrorMessage(Object? error) {
    if (error is FirebaseException) {
      return 'No se pudo cargar la lista de jugadores (${error.code}). '
          'Verifica los permisos de administración y la conexión.';
    }
    return 'No se pudo cargar la lista de jugadores: $error';
  }
}

class _AdminPlayerDetailScreen extends StatelessWidget {
  const _AdminPlayerDetailScreen({required this.player});

  final PlayerDirectoryEntry player;

  @override
  Widget build(BuildContext context) {
    final user = _authenticatedUser(context);
    if (user == null || !_isLeagueAdmin(user)) {
      return Scaffold(
        appBar: AppBar(title: const Text('Ficha del jugador')),
        body: const Center(
          child: Text('Esta información solo está disponible para la liga.'),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Ficha del jugador')),
      bottomNavigationBar: AppBottomNavigationBar(
        selectedIndex:
            user.roles.any((role) => role.trim().toLowerCase() == 'club')
            ? 4
            : 3,
        isAdmin: true,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 32,
                    child: Text(
                      player.name.isEmpty ? '?' : player.name[0].toUpperCase(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    player.name,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  if (player.document.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text('Documento: ${player.document}'),
                  ],
                  if (player.email.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(player.email, textAlign: TextAlign.center),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          for (final record in player.records)
            _PlayerRecordCard(record: record),
        ],
      ),
    );
  }
}

class _PlayerRecordCard extends StatelessWidget {
  const _PlayerRecordCard({required this.record});

  final PlayerDirectoryRecord record;

  @override
  Widget build(BuildContext context) {
    final registrations = _asMap(record.data['playerRegistrations']);
    final sourceLabel = switch (record.collection) {
      'users' => 'Cuenta de usuario',
      'registrations' => 'Inscripción de torneo',
      _ => 'Ficha de liga',
    };
    final visibleFields =
        record.data.entries
            .where(
              (entry) =>
                  entry.key != 'playerRegistrations' &&
                  !_isPrivateField(entry.key),
            )
            .toList()
          ..sort((left, right) => left.key.compareTo(right.key));

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(sourceLabel, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              'Registro: ${record.id}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const Divider(height: 24),
            for (final field in visibleFields)
              _DetailField(
                label: _fieldLabel(field.key),
                value: _formatValue(field.value),
              ),
            if (registrations.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'Inscripciones y planillas',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              for (final registration in registrations.entries)
                _RegistrationDetails(
                  id: registration.key,
                  registration: registration.value,
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _RegistrationDetails extends StatelessWidget {
  const _RegistrationDetails({required this.id, required this.registration});

  final String id;
  final dynamic registration;

  @override
  Widget build(BuildContext context) {
    if (registration is! Map) {
      return _DetailField(label: id, value: _formatValue(registration));
    }
    final fields =
        _asMap(
            registration,
          ).entries.where((entry) => !_isPrivateField(entry.key)).toList()
          ..sort((left, right) => left.key.compareTo(right.key));
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(id, style: Theme.of(context).textTheme.labelLarge),
          for (final field in fields)
            _DetailField(
              label: _fieldLabel(field.key),
              value: _formatValue(field.value),
            ),
        ],
      ),
    );
  }
}

class _DetailField extends StatelessWidget {
  const _DetailField({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(height: 2),
        SelectableText(value.isEmpty ? 'No registrado' : value),
      ],
    ),
  );
}

class _DirectoryMessage extends StatelessWidget {
  const _DirectoryMessage({
    required this.message,
    required this.icon,
    required this.onRefresh,
  });

  final String message;
  final IconData icon;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) => ListView(
    physics: const AlwaysScrollableScrollPhysics(),
    padding: const EdgeInsets.all(24),
    children: [
      const SizedBox(height: 100),
      Icon(icon, size: 48),
      const SizedBox(height: 16),
      Text(message, textAlign: TextAlign.center),
      const SizedBox(height: 16),
      Center(
        child: OutlinedButton.icon(
          onPressed: onRefresh,
          icon: const Icon(Icons.refresh),
          label: const Text('Reintentar'),
        ),
      ),
    ],
  );
}

AppUser? _authenticatedUser(BuildContext context) {
  final state = context.watch<AuthBloc>().state;
  return state is AuthAuthenticated ? state.user : null;
}

bool _isLeagueAdmin(AppUser user) => user.roles.any((role) {
  final normalized = role.trim().toLowerCase();
  return normalized == 'admin' || normalized == 'admin_liga';
});

bool _isPrivateField(String key) {
  final normalized = key.toLowerCase();
  return normalized.contains('password') ||
      normalized.contains('secret') ||
      normalized.contains('token') ||
      normalized.contains('credential') ||
      normalized == 'devices' ||
      normalized == 'providerdata';
}

Map<String, dynamic> _asMap(dynamic value) {
  if (value is! Map) return const {};
  return value.map((key, item) => MapEntry(key.toString(), item));
}

String _fieldLabel(String key) {
  final spaced = key
      .replaceAll('_', ' ')
      .replaceAllMapped(
        RegExp(r'([a-z0-9])([A-Z])'),
        (match) => '${match[1]} ${match[2]}',
      );
  return spaced.isEmpty
      ? spaced
      : '${spaced[0].toUpperCase()}${spaced.substring(1)}';
}

String _formatValue(dynamic value) {
  if (value == null) return '';
  if (value is Timestamp) return value.toDate().toLocal().toString();
  if (value is DateTime) return value.toLocal().toString();
  if (value is Map) {
    return value.entries
        .where((entry) => !_isPrivateField(entry.key.toString()))
        .map(
          (entry) =>
              '${_fieldLabel(entry.key.toString())}: ${_formatValue(entry.value)}',
        )
        .join('\n');
  }
  if (value is Iterable) {
    return value.map(_formatValue).where((item) => item.isNotEmpty).join(', ');
  }
  return value.toString();
}
