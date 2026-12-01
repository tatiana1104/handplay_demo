import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../bloc/auth_bloc.dart';
import '../bloc/auth_event.dart';
import '../bloc/auth_state.dart';
import '../../domain/entities/app_user.dart';
import '../../../../shared/widgets/app_bottom_navigation_bar.dart';
import '../../../../shared/widgets/profile_information_section.dart';
import '../../../../core/routing/route_names.dart';
import 'profile_completion_screen.dart';
import '../widgets/club_account_profile_section.dart';

/// Vista de la cuenta actualmente autenticada.
/// Firebase Auth es la fuente de verdad para el correo y el nombre visible.
class ProfileScreen extends StatelessWidget {
  /// ES: Crea la vista del perfil autenticado.
  /// EN: Creates the authenticated user's profile view.
  const ProfileScreen({super.key});

  /// ES: Convierte el identificador de rol en una etiqueta visible.
  /// EN: Converts a stored role identifier into a user-facing label.
  static String _roleLabel(String role) {
    switch (role) {
      case 'admin':
      case 'admin_liga':
        return 'Administrador';
      case 'arbitro':
        return 'Árbitro';
      case 'entrenador':
        return 'Entrenador';
      case 'club':
        return 'Club';
      case 'jugador':
        return 'Jugador';
      default:
        return role;
    }
  }

  /// ES: Construye el perfil con el estado de auth y datos Firestore en vivo.
  /// EN: Builds profile details from auth state and live Firestore data.
  @override
  Widget build(BuildContext context) {
    final authState = context.watch<AuthBloc>().state;
    final user = authState is AuthAuthenticated ? authState.user : null;
    final displayName = _displayName(user);
    final email = user?.email ?? 'Sin correo disponible';
    if (user == null) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
        bottomNavigationBar: AppBottomNavigationBar(selectedIndex: null),
      );
    }

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .snapshots(),
      builder: (context, snapshot) {
        final profile = snapshot.data?.data() ?? const <String, dynamic>{};
        final documentNumber =
            profile['document']?.toString() ??
            profile['documentNumber']?.toString() ??
            'No registrado';
        final roles = <String>{
          ...user.roles.map((value) => value.trim().toLowerCase()),
          ...((profile['roles'] as List?) ?? const [])
              .map((value) => value.toString().trim().toLowerCase())
              .where((value) => value.isNotEmpty),
        };
        final storedPrimaryRole = profile['rol']
            ?.toString()
            .trim()
            .toLowerCase();
        if (storedPrimaryRole != null && storedPrimaryRole.isNotEmpty) {
          roles.add(storedPrimaryRole);
        }
        final roleLabel = roles.map(ProfileScreen._roleLabel).join(', ');
        bool hasRole(String role) => roles.contains(role);
        final normalizedRoles = roles
            .map((item) => item.trim().toLowerCase())
            .toSet();
        final currentDisplayName =
            profile['displayName']?.toString() ?? displayName;
        final currentEmail = profile['email']?.toString() ?? email;
        final refereeProfile = <String, dynamic>{
          ...profile,
          'document':
              profile['document'] ??
              profile['documentNumber'] ??
              documentNumber,
          'email': profile['email'] ?? currentEmail,
        };
        final role =
            normalizedRoles.contains('jugador') ||
                normalizedRoles.contains('player')
            ? 'jugador'
            : normalizedRoles.contains('entrenador') ||
                  normalizedRoles.contains('coach')
            ? 'entrenador'
            : normalizedRoles.contains('arbitro') ||
                  normalizedRoles.contains('referee') ||
                  normalizedRoles.contains('árbitro')
            ? 'arbitro'
            : normalizedRoles.contains('admin_liga')
            ? 'admin_liga'
            : normalizedRoles.contains('admin')
            ? 'admin'
            : (normalizedRoles.isNotEmpty ? normalizedRoles.first : 'jugador');
        final hasPlayerRole =
            normalizedRoles.contains('jugador') ||
            normalizedRoles.contains('player');
        final isPublicProfile =
            normalizedRoles.contains('publico') ||
            normalizedRoles.contains('public') ||
            normalizedRoles.contains('público');
        final isClubOnly =
            hasRole('club') && normalizedRoles.every((item) => item == 'club');
        final hasDocument =
            profile['documentNumber']?.toString().trim().isNotEmpty == true;
        final hasPlayerData =
            profile['shirtNumber'] != null &&
            int.tryParse(profile['shirtNumber'].toString()) != null &&
            profile['position']?.toString().trim().isNotEmpty == true;
        final hasRequiredProfileData =
            hasDocument && (!hasPlayerRole || hasPlayerData);
        final completedByRole =
            (profile['profileCompletedByRole'] as Map?)?.map(
              (key, value) => MapEntry(
                key.toString().trim().toLowerCase(),
                value == true || value.toString().toLowerCase() == 'true',
              ),
            ) ??
            const <String, bool>{};
        final completedForAllRoles =
            isPublicProfile ||
            normalizedRoles
                .where(
                  (item) =>
                      item != 'publico' &&
                      item != 'public' &&
                      item != 'público',
                )
                .every((item) => completedByRole[item] == true) ||
            (profile['profileCompleted'] == true ||
                profile['profileComplete'] == true);
        final profileCompleted =
            completedForAllRoles ||
            profile['profileCompleted'] == true ||
            profile['profileComplete'] == true ||
            profile['profileCompleted']?.toString().toLowerCase() == 'true' ||
            profile['profileComplete']?.toString().toLowerCase() == 'true' ||
            completedByRole[role] == true ||
            hasRequiredProfileData;
        final profileReadyToEvaluate =
            snapshot.connectionState == ConnectionState.active ||
            snapshot.connectionState == ConnectionState.done;
        if (profileReadyToEvaluate && !snapshot.hasError && !profileCompleted) {
          return ProfileCompletionScreen(role: role);
        }
        return Scaffold(
          appBar: AppBar(title: const Text('Perfil')),
          // La barra inferior se mantiene también en el perfil para que todos
          // los roles puedan regresar al home o consultar las demás secciones.
          bottomNavigationBar: AppBottomNavigationBar(
            selectedIndex:
                user.roles.any(
                  (role) => role == 'admin' || role == 'admin_liga',
                )
                ? (hasRole('club') ? 4 : 3)
                : (hasRole('club') ? 3 : 2),
            isAdmin: user.roles.any(
              (role) => role == 'admin' || role == 'admin_liga',
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              CircleAvatar(
                radius: 42,
                backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                child: Text(
                  currentDisplayName.isEmpty
                      ? '?'
                      : currentDisplayName[0].toUpperCase(),
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                currentDisplayName,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(
                currentEmail,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 4),
              Text(
                roleLabel,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelMedium,
              ),
              const SizedBox(height: 32),
              ProfileInformationSection(
                title: 'Información de la cuenta',
                items: [
                  ProfileInformationItem(
                    label: 'Nombre de la cuenta',
                    value: currentDisplayName,
                  ),
                  if (!hasRole('club'))
                    ProfileInformationItem(
                      label: 'Número de documento',
                      value: documentNumber,
                    ),
                  ProfileInformationItem(
                    label: 'Correo electrónico',
                    value: currentEmail,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (!isClubOnly)
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => context.push(
                          RouteNames.editProfile,
                          extra: profile,
                        ),
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('Editar perfil'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () =>
                            context.push(RouteNames.changePassword),
                        icon: const Icon(Icons.lock_reset_outlined),
                        label: const Text('Cambiar contraseña'),
                      ),
                    ),
                  ],
                ),
              if (hasRole('entrenador'))
                _roleButton(
                  context,
                  'Entrenador',
                  Icons.sports_outlined,
                  () =>
                      _showRoleSheet(context, 'Ficha de entrenador', profile, [
                        'coachName',
                        'coachDocument',
                        'coachEmail',
                        'phone',
                        'clubName',
                        'teamName',
                        'category',
                      ], registrationsField: 'coachRegistrations'),
                ),
              if (hasRole('arbitro') ||
                  hasRole('árbitro') ||
                  hasRole('referee'))
                _roleButton(
                  context,
                  'Árbitro',
                  Icons.sports_handball_outlined,
                  () => _showRoleSheet(
                    context,
                    'Ficha de árbitro',
                    refereeProfile,
                    [
                      'document',
                      'accreditation',
                      'category',
                      'certifications',
                      'experience',
                      'specialty',
                      'phone',
                      'email',
                    ],
                  ),
                ),
              if (hasRole('jugador') || hasRole('player'))
                _roleButton(
                  context,
                  'Jugador',
                  Icons.person_outline,
                  () => _showRoleSheet(context, 'Ficha de jugador', profile, [
                    'shirtNumber',
                    'position',
                    'teamName',
                  ], registrationsField: 'playerRegistrations'),
                ),
              if (hasRole('club')) ...[
                ClubAccountProfileSection(
                  clubId: profile['clubId']?.toString() ?? '',
                ),
              ],
              const SizedBox(height: 24),
              OutlinedButton.icon(
                onPressed: () =>
                    context.read<AuthBloc>().add(const AuthLogoutRequested()),
                icon: const Icon(Icons.logout),
                label: const Text('Cerrar sesión'),
              ),
            ],
          ),
        );
      },
    );
  }

  /// ES: Crea un botón para abrir la ficha de un rol específico.
  /// EN: Builds a button that opens a role-specific profile sheet.
  Widget _roleButton(
    BuildContext context,
    String label,
    IconData icon,
    VoidCallback onPressed,
  ) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon),
        label: Text(label),
      ),
    );
  }

  /// ES: Muestra los detalles del rol en una hoja inferior modal.
  /// EN: Shows the selected role's details in a modal bottom sheet.
  void _showRoleSheet(
    BuildContext context,
    String title,
    Map<String, dynamic> profile,
    List<String> fields, {
    String? registrationsField,
  }) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          shrinkWrap: true,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            for (final field in fields)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(_fieldLabel(field)),
                subtitle: Text(_fieldValue(profile[field])),
              ),
            if (registrationsField != null)
              ..._registrationTiles(profile, registrationsField),
          ],
        ),
      ),
    );
  }

  List<Widget> _registrationTiles(
    Map<String, dynamic> profile,
    String registrationsField,
  ) {
    final value = profile[registrationsField];
    if (value is! Map || value.isEmpty) return const [];
    final registrations =
        value.entries
            .where((entry) => entry.value is Map)
            .map(
              (entry) => MapEntry(
                entry.key.toString(),
                Map<String, dynamic>.from(entry.value as Map),
              ),
            )
            .toList()
          ..sort((first, second) {
            final firstName = first.value['tournamentName']?.toString() ?? '';
            final secondName = second.value['tournamentName']?.toString() ?? '';
            return firstName.compareTo(secondName);
          });
    if (registrations.isEmpty) return const [];

    return [
      const Divider(height: 28),
      const Text(
        'Inscripciones verificadas por la liga',
        style: TextStyle(fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 8),
      for (final registration in registrations)
        Card(
          child: ListTile(
            title: Text(
              registration.value['teamName']?.toString().trim().isNotEmpty ==
                      true
                  ? registration.value['teamName'].toString()
                  : 'Equipo',
            ),
            subtitle: Text(
              [
                    registration.value['tournamentName'],
                    registration.value['name'],
                    registration.value['clubName'],
                    registration.value['category'],
                    if (registration.value['shirtNumber'] != null)
                      'Dorsal ${registration.value['shirtNumber']}',
                    registration.value['position'],
                    registration.value['coachEmail'],
                    registration.value['coachPhone'],
                  ]
                  .map((item) => item?.toString().trim() ?? '')
                  .where((item) => item.isNotEmpty)
                  .join(' · '),
            ),
          ),
        ),
    ];
  }

  /// ES: Traduce nombres de campos Firestore a etiquetas legibles.
  /// EN: Maps Firestore field names to readable profile labels.
  String _fieldLabel(String field) {
    const labels = {
      'clubName': 'Nombre del club',
      'clubEmail': 'Correo del club',
      'representativeName': 'Representante',
      'representativeDocument': 'Documento del representante',
      'representativeEmail': 'Correo del representante',
      'email': 'Correo de acceso',
      'document': 'Número de documento',
      'coachName': 'Entrenador',
      'coachDocument': 'Documento del entrenador',
      'coachEmail': 'Correo del entrenador',
      'assistantName': 'Asistente',
      'assistantDocument': 'Documento del asistente',
      'assistantEmail': 'Correo del asistente',
      'teamName': 'Equipo',
      'category': 'Categoría',
      'accreditation': 'Acreditación de árbitro',
      'certifications': 'Certificaciones',
      'experience': 'Experiencia',
      'specialty': 'Especialidad',
      'phone': 'Teléfono',
      'shirtNumber': 'Número de camiseta',
      'position': 'Posición',
    };
    return labels[field] ?? field;
  }

  String _fieldValue(dynamic value) {
    if (value is Iterable) {
      final values = value
          .map((item) => item?.toString().trim() ?? '')
          .where((item) => item.isNotEmpty)
          .toList();
      return values.isEmpty ? 'No registrado' : values.join(' · ');
    }
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? 'No registrado' : text;
  }

  /// ES: Elige un nombre visible o usa el prefijo del correo como alternativa.
  /// EN: Selects a display name, falling back to the email prefix or app default.
  String _displayName(AppUser? user) {
    final name = user?.displayName?.trim();
    if (name != null && name.isNotEmpty) return name;
    final email = user?.email?.trim();
    if (email != null && email.isNotEmpty) return email.split('@').first;
    return 'Usuario HandPlay';
  }
}
