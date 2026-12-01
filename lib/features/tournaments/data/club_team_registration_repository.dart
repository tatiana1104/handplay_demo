import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/models/tournament_models.dart';

/// ES: Consulta inscripciones del club autenticado y torneos relacionados.
/// EN: Queries the authenticated club's registrations and their tournaments.
class ClubTeamRegistrationRepository {
  /// ES: Permite inyectar Firestore para pruebas y usa la instancia activa por defecto.
  /// EN: Accepts Firestore injection for tests and defaults to the active instance.
  ClubTeamRegistrationRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  /// ES: Obtiene el correo oficial del club asociado al perfil del usuario.
  /// EN: Loads the official club email linked to the user's profile.
  Future<String?> getClubEmailForUser(String userId) async {
    final profile = await _firestore.collection('users').doc(userId).get();
    final email = profile.data()?['clubEmail']?.toString().trim().toLowerCase();
    return email == null || email.isEmpty ? null : email;
  }

  /// ES: Escucha solo planillas cuyo correo pertenece a este club.
  /// EN: Watches only registration forms owned by this club email.
  Stream<QuerySnapshot<Map<String, dynamic>>> watchByClubEmail(String email) {
    final normalizedEmail = email.trim().toLowerCase();
    return _firestore
        .collectionGroup('registrations')
        .where('clubEmail', isEqualTo: normalizedEmail)
        .snapshots();
  }

  /// ES: Recupera el torneo para abrir su formulario al editar una planilla.
  /// EN: Loads the tournament needed to open a registration form for editing.
  Future<Tournament?> getTournament(String tournamentId) async {
    final snapshot = await _firestore
        .collection('tournaments')
        .doc(tournamentId)
        .get();
    return snapshot.exists ? Tournament.fromDocument(snapshot) : null;
  }
}
