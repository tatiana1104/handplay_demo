// ignore_for_file: subtype_of_sealed_class

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handplay_demo/features/teams/data/club_repository.dart';
import 'package:mocktail/mocktail.dart';

class _MockFirestore extends Mock implements FirebaseFirestore {}

class _MockClubCollection extends Mock
    implements CollectionReference<Map<String, dynamic>> {}

class _MockClubQuery extends Mock implements Query<Map<String, dynamic>> {}

class _MockClubSnapshot extends Mock
    implements QuerySnapshot<Map<String, dynamic>> {}

class _MockClubDocument extends Mock
    implements QueryDocumentSnapshot<Map<String, dynamic>> {}

void main() {
  late _MockFirestore firestore;
  late _MockClubCollection collection;
  late _MockClubQuery query;
  late _MockClubSnapshot snapshot;

  setUp(() {
    firestore = _MockFirestore();
    collection = _MockClubCollection();
    query = _MockClubQuery();
    snapshot = _MockClubSnapshot();

    when(() => firestore.collection('clubs')).thenReturn(collection);
    when(
      () => collection.where('email', isEqualTo: 'club@example.com'),
    ).thenReturn(query);
    when(() => query.limit(2)).thenReturn(query);
    when(() => query.get()).thenAnswer((_) async => snapshot);
  });

  test('finds an existing club by normalized contact email', () async {
    final document = _MockClubDocument();
    when(() => snapshot.docs).thenReturn([document]);
    when(() => document.id).thenReturn('club-1');
    when(() => document.data()).thenReturn({
      'name': 'Club Ejemplo',
      'email': 'club@example.com',
      'coachName': 'Entrenadora',
      'assistantName': 'Asistente',
    });

    final club = await ClubRepository(
      firestore: firestore,
    ).findClubByEmail(' CLUB@Example.com ');

    expect(club?.id, 'club-1');
    expect(club?.name, 'Club Ejemplo');
    expect(club?.coachName, 'Entrenadora');
    expect(club?.assistantName, 'Asistente');
    verify(
      () => collection.where('email', isEqualTo: 'club@example.com'),
    ).called(1);
  });

  test('rejects ambiguous duplicate club emails', () async {
    when(
      () => snapshot.docs,
    ).thenReturn([_MockClubDocument(), _MockClubDocument()]);

    await expectLater(
      ClubRepository(firestore: firestore).findClubByEmail('club@example.com'),
      throwsA(isA<StateError>()),
    );
  });
}
