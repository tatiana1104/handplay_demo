import 'package:flutter_test/flutter_test.dart';
import 'package:handplay_demo/features/referees/domain/referee_accreditations.dart';

void main() {
  group('RefereeAccreditations.fromHighestLevel', () {
    test(
      'includes each prerequisite accreditation up to the current level',
      () {
        expect(RefereeAccreditations.fromHighestLevel('nacional'), [
          'Municipal (básico)',
          'Departamental (intermedio)',
          'Nacional (alto)',
        ]);
      },
    );

    test('returns an empty list when no level is stored', () {
      expect(RefereeAccreditations.fromHighestLevel(null), isEmpty);
    });

    test('preserves an unrecognized existing level', () {
      expect(RefereeAccreditations.fromHighestLevel('Internacional'), [
        'Internacional',
      ]);
    });
  });
}
