import 'package:cloud_firestore/cloud_firestore.dart';

/// ES: Representa un club oficial registrado por la liga.
/// EN: Represents an official club registered by the league.
class ClubModel {
  /// ES: Crea un club con su ID de Firestore y nombre visible.
  /// EN: Creates a club with its Firestore ID and display name.
  const ClubModel({
    required this.id,
    required this.name,
    this.email = '',
    this.representativeName = '',
    this.representativeDocument = '',
    this.representativeEmail = '',
    this.coachName = '',
    this.coachDocument = '',
    this.coachEmail = '',
    this.assistantName = '',
    this.assistantDocument = '',
    this.assistantEmail = '',
  });

  final String id;
  final String name;
  final String email;
  final String representativeName;
  final String representativeDocument;
  final String representativeEmail;
  final String coachName;
  final String coachDocument;
  final String coachEmail;
  final String assistantName;
  final String assistantDocument;
  final String assistantEmail;

  /// ES: Convierte un documento de la colección `clubs` en un modelo.
  /// EN: Converts a document from the `clubs` collection into a model.
  factory ClubModel.fromDocument(
    QueryDocumentSnapshot<Map<String, dynamic>> document,
  ) => ClubModel.fromMap(document.id, document.data());

  /// ES: Construye un club desde sus campos Firestore, incluyendo formatos antiguos.
  /// EN: Builds a club from Firestore fields while supporting legacy documents.
  factory ClubModel.fromMap(String id, Map<String, dynamic> data) {
    return ClubModel(
      id: id,
      name: data['name']?.toString() ?? '',
      email: data['email']?.toString() ?? '',
      representativeName: data['representativeName']?.toString() ?? '',
      representativeDocument: data['representativeDocument']?.toString() ?? '',
      representativeEmail: data['representativeEmail']?.toString() ?? '',
      coachName: data['coachName']?.toString() ?? '',
      coachDocument: data['coachDocument']?.toString() ?? '',
      coachEmail: data['coachEmail']?.toString() ?? '',
      assistantName: data['assistantName']?.toString() ?? '',
      assistantDocument: data['assistantDocument']?.toString() ?? '',
      assistantEmail: data['assistantEmail']?.toString() ?? '',
    );
  }
}
