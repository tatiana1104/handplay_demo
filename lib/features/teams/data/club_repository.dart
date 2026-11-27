import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/models/club_model.dart';

/// ES: Centraliza las lecturas y escrituras de clubes oficiales.
/// EN: Centralizes reads and writes for official clubs.
class ClubRepository {
  /// ES: Crea el repositorio con Firestore inyectado o su instancia global.
  /// EN: Creates the repository with an injected or default Firestore client.
  ClubRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _clubs =>
      _firestore.collection('clubs');

  /// ES: Emite los clubes ordenados por nombre para listas y selectores.
  /// EN: Streams clubs ordered by name for lists and dropdowns.
  Stream<List<ClubModel>> watchClubs() => _clubs
      .orderBy('name')
      .snapshots()
      .map((snapshot) => snapshot.docs.map(ClubModel.fromDocument).toList());

  /// ES: Escucha el registro oficial para mostrar cambios recientes de la liga.
  /// EN: Watches the official record so league updates appear immediately.
  Stream<ClubModel?> watchClub(String clubId) => _clubs
      .doc(clubId)
      .snapshots()
      .map(
        (snapshot) => snapshot.exists
            ? ClubModel.fromMap(snapshot.id, snapshot.data() ?? const {})
            : null,
      );

  /// Finds one registered club by its normalized contact email.
  Future<ClubModel?> findClubByEmail(String email) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (normalizedEmail.isEmpty) return null;

    final snapshot = await _clubs
        .where('email', isEqualTo: normalizedEmail)
        .limit(2)
        .get();
    if (snapshot.docs.length > 1) {
      throw StateError(
        'Hay varios clubes registrados con ese correo. Contacta a la liga.',
      );
    }
    if (snapshot.docs.isEmpty) return null;
    return ClubModel.fromDocument(snapshot.docs.single);
  }

  /// ES: Crea un club oficial y registra quién lo creó.
  /// EN: Creates an official club and records who created it.
  Future<void> createClub({
    required String name,
    required String email,
    required String createdBy,
    String representativeName = '',
    String representativeDocument = '',
    String representativeEmail = '',
    String coachName = '',
    String coachDocument = '',
    String coachEmail = '',
    String assistantName = '',
    String assistantDocument = '',
    String assistantEmail = '',
  }) {
    final document = _clubs.doc();
    final normalizedEmail = email.trim().toLowerCase();
    final userId =
        'club_${normalizedEmail.replaceAll(RegExp(r'[^a-z0-9]'), '_')}';
    final batch = _firestore.batch();
    batch.set(document, {
      'name': name.trim(),
      'email': normalizedEmail,
      'representativeName': representativeName.trim(),
      'representativeDocument': representativeDocument.trim(),
      'representativeEmail': representativeEmail.trim().toLowerCase(),
      'coachName': coachName.trim(),
      'coachDocument': coachDocument.trim(),
      'coachEmail': coachEmail.trim().toLowerCase(),
      'assistantName': assistantName.trim(),
      'assistantDocument': assistantDocument.trim(),
      'assistantEmail': assistantEmail.trim().toLowerCase(),
      'createdBy': createdBy,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    final userData = {
      'uid': userId,
      'displayName': name.trim(),
      'nombre': name.trim(),
      'email': normalizedEmail,
      'clubId': document.id,
      'clubName': name.trim(),
      'roles': ['club'],
      'rol': 'club',
      'updatedAt': FieldValue.serverTimestamp(),
    };
    batch.set(
      _firestore.collection('users').doc(userId),
      userData,
      SetOptions(merge: true),
    );
    batch.set(
      _firestore.collection('profile_directory').doc(userId),
      userData,
      SetOptions(merge: true),
    );
    return batch.commit();
  }

  /// ES: Actualiza el nombre de un club sin cambiar sus metadatos de creación.
  /// EN: Updates a club name without changing its creation metadata.
  Future<void> updateClub(ClubModel club) {
    final normalizedEmail = club.email.trim().toLowerCase();
    final userId =
        'club_${normalizedEmail.replaceAll(RegExp(r'[^a-z0-9]'), '_')}';
    final batch = _firestore.batch();
    batch.update(_clubs.doc(club.id), {
      'name': club.name.trim(),
      'email': normalizedEmail,
      'representativeName': club.representativeName.trim(),
      'representativeDocument': club.representativeDocument.trim(),
      'representativeEmail': club.representativeEmail.trim().toLowerCase(),
      'coachName': club.coachName.trim(),
      'coachDocument': club.coachDocument.trim(),
      'coachEmail': club.coachEmail.trim().toLowerCase(),
      'assistantName': club.assistantName.trim(),
      'assistantDocument': club.assistantDocument.trim(),
      'assistantEmail': club.assistantEmail.trim().toLowerCase(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    batch.set(_firestore.collection('users').doc(userId), {
      'uid': userId,
      'displayName': club.name.trim(),
      'nombre': club.name.trim(),
      'email': normalizedEmail,
      'clubId': club.id,
      'clubName': club.name.trim(),
      'roles': ['club'],
      'rol': 'club',
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    return batch.commit();
  }

  Future<Map<String, dynamic>?> findPersonByDocument(String document) async {
    final normalized = document.trim();
    if (normalized.isEmpty) return null;
    final matches = <Map<String, dynamic>>[];
    for (final collection in ['profile_directory', 'users']) {
      final result = await _firestore
          .collection(collection)
          .where('document', isEqualTo: normalized)
          .limit(1)
          .get();
      matches.addAll(result.docs.map((doc) => doc.data()));
      final byNumber = await _firestore
          .collection(collection)
          .where('documentNumber', isEqualTo: normalized)
          .limit(1)
          .get();
      matches.addAll(byNumber.docs.map((doc) => doc.data()));
    }
    if (matches.isEmpty) return null;

    final profile = <String, dynamic>{};
    for (final match in matches) {
      profile.addAll(match);
    }
    for (final match in matches) {
      final name =
          [
                match['displayName'],
                match['nombre'],
                match['name'],
                match['fullName'],
              ]
              .map((value) => value?.toString().trim() ?? '')
              .firstWhere((value) => value.isNotEmpty, orElse: () => '');
      if (name.isNotEmpty) {
        profile['displayName'] = name;
        break;
      }
    }
    return profile;
  }

  /// ES: Elimina el club oficial seleccionado.
  /// EN: Deletes the selected official club.
  Future<void> deleteClub(String clubId) => _clubs.doc(clubId).delete();
}
