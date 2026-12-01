import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../shared/widgets/app_bottom_navigation_bar.dart';
import '../../../auth/presentation/bloc/auth_bloc.dart';
import '../../../auth/presentation/bloc/auth_state.dart';
import '../../data/club_team_registration_repository.dart';
import '../../domain/models/tournament_models.dart';
import 'club_team_registration_detail_screen.dart';

/// ES: Muestra al club sus equipos inscritos y el estado de cada planilla.
/// EN: Shows a club its registered teams and each form's review status.
class ClubTeamRegistrationsScreen extends StatefulWidget {
  /// ES: Abre la lista privada asociada al correo oficial del club.
  /// EN: Opens the private registrations list for the club's official email.
  const ClubTeamRegistrationsScreen({this.clubEmail = '', super.key});

  final String clubEmail;

  @override
  State<ClubTeamRegistrationsScreen> createState() =>
      _ClubTeamRegistrationsScreenState();
}

class _ClubTeamRegistrationsScreenState
    extends State<ClubTeamRegistrationsScreen> {
  final _repository = ClubTeamRegistrationRepository();
  final Map<String, Future<Tournament?>> _tournaments = {};
  late String _clubEmail;
  String? _clubEmailError;

  /// ES: Cachea torneos para evitar repetir lecturas al reconstruir tarjetas.
  /// EN: Caches tournaments to avoid repeated reads when cards rebuild.
  Future<Tournament?> _tournament(String tournamentId) => _tournaments
      .putIfAbsent(tournamentId, () => _repository.getTournament(tournamentId));

  @override
  void initState() {
    super.initState();
    _clubEmail = widget.clubEmail.trim().toLowerCase();
    if (_clubEmail.isEmpty) _loadClubEmail();
  }

  /// ES: Resuelve el correo oficial del club desde el perfil autenticado.
  /// EN: Resolves the club's official email from the authenticated profile.
  Future<void> _loadClubEmail() async {
    final authState = context.read<AuthBloc>().state;
    if (authState is! AuthAuthenticated) {
      setState(() => _clubEmailError = 'Inicia sesión con una cuenta de club.');
      return;
    }

    try {
      final email =
          await _repository.getClubEmailForUser(authState.user.uid) ??
          authState.user.email?.trim().toLowerCase();
      if (!mounted) return;
      if (email == null || email.isEmpty) {
        setState(
          () => _clubEmailError =
              'No se encontró el correo oficial del club en el perfil.',
        );
        return;
      }
      setState(() => _clubEmail = email);
    } on FirebaseException catch (error) {
      if (!mounted) return;
      setState(
        () => _clubEmailError =
            'No se pudo cargar el club asociado (${error.code}).',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = context.watch<AuthBloc>().state;
    final roles = authState is AuthAuthenticated
        ? authState.user.roles.map((role) => role.trim().toLowerCase()).toSet()
        : const <String>{};
    final isAdmin = roles.contains('admin') || roles.contains('admin_liga');
    return Scaffold(
      appBar: AppBar(title: const Text('Mis equipos inscritos')),
      bottomNavigationBar: AppBottomNavigationBar(
        selectedIndex: isAdmin ? 3 : 2,
        isAdmin: isAdmin,
      ),
      body: _clubEmailError != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(_clubEmailError!, textAlign: TextAlign.center),
              ),
            )
          : _clubEmail.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _repository.watchByClubEmail(_clubEmail),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  final error = snapshot.error;
                  final detail = error is FirebaseException
                      ? ' (${error.code}) ${error.message ?? ''}'
                      : '$error';
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'No se pudieron cargar las planillas del club$detail. '
                        'Verifica que las reglas y los índices de Firestore estén publicados.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                }
                final documents = snapshot.data?.docs;
                if (documents == null) {
                  return const Center(child: CircularProgressIndicator());
                }

                final registrations = documents.toList()
                  ..sort((first, second) {
                    final firstDate = first.data()['updatedAt'];
                    final secondDate = second.data()['updatedAt'];
                    final firstMillis = firstDate is Timestamp
                        ? firstDate.millisecondsSinceEpoch
                        : 0;
                    final secondMillis = secondDate is Timestamp
                        ? secondDate.millisecondsSinceEpoch
                        : 0;
                    return secondMillis.compareTo(firstMillis);
                  });
                if (registrations.isEmpty) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Este club todavía no tiene equipos inscritos en torneos.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: registrations.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final registration = registrations[index];
                    final data = registration.data();
                    final status =
                        data['status']?.toString().toLowerCase() ?? '';
                    final tournamentId =
                        data['tournamentId']?.toString() ??
                        registration.reference.parent.parent?.id ??
                        '';
                    final players = data['players'] is List
                        ? (data['players'] as List).length
                        : (data['playerCount'] as num?)?.toInt() ?? 0;
                    return Card(
                      margin: EdgeInsets.zero,
                      child: ListTile(
                        leading: const CircleAvatar(
                          child: Icon(Icons.description_outlined),
                        ),
                        title: Text(
                          data['teamName']?.toString().trim().isNotEmpty == true
                              ? data['teamName'].toString()
                              : 'Equipo sin nombre',
                        ),
                        subtitle: FutureBuilder<Tournament?>(
                          future: tournamentId.isEmpty
                              ? Future<Tournament?>.value(null)
                              : _tournament(tournamentId),
                          builder: (context, tournamentSnapshot) => Text(
                            '${tournamentSnapshot.data?.name ?? 'Torneo'} · '
                            '$players jugadores · ${_statusLabel(status)}',
                          ),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => ClubTeamRegistrationDetailScreen(
                              registration: registration,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
    );
  }
}

String _statusLabel(String status) => switch (status) {
  'approved' => 'Aprobada',
  'rejected' => 'Rechazada · corregible',
  'pending' => 'Pendiente',
  _ => 'Estado no disponible',
};
