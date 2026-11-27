// ignore_for_file: subtype_of_sealed_class

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handplay_demo/features/tournaments/data/club_team_registration_repository.dart';
import 'package:mocktail/mocktail.dart';

class _MockFirestore extends Mock implements FirebaseFirestore {}

class _MockRegistrationQuery extends Mock
    implements Query<Map<String, dynamic>> {}

void main() {
  test('watches registrations for the normalized official club email', () {
    final firestore = _MockFirestore();
    final query = _MockRegistrationQuery();
    final snapshots = Stream<QuerySnapshot<Map<String, dynamic>>>.empty();

    when(() => firestore.collectionGroup('registrations')).thenReturn(query);
    when(
      () => query.where('clubEmail', isEqualTo: 'club@example.com'),
    ).thenReturn(query);
    when(() => query.snapshots()).thenAnswer((_) => snapshots);

    final result = ClubTeamRegistrationRepository(
      firestore: firestore,
    ).watchByClubEmail(' CLUB@Example.com ');

    expect(result, same(snapshots));
    verify(
      () => query.where('clubEmail', isEqualTo: 'club@example.com'),
    ).called(1);
  });
}
