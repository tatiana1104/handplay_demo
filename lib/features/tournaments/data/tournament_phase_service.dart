import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/models/tournament_models.dart';
import '../presentation/utils/standings_calculator.dart';

class PhaseAdvanceResult {
  const PhaseAdvanceResult({
    required this.fromPhase,
    required this.toPhase,
    required this.createdMatchCount,
  });

  final int fromPhase;
  final int toPhase;
  final int createdMatchCount;
}

/// Assigns approved teams and creates first-phase round-robin fixtures.
class TournamentPhaseService {
  TournamentPhaseService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  /// ES: Genera la fase regular aleatoriamente y permite reemplazar el calendario existente.
  /// EN: Randomly generates the regular phase and optionally replaces its current schedule.
  Future<void> assignPhaseOne(
    Tournament tournament, {
    bool replaceExisting = false,
  }) async {
    final tournamentRef = _firestore
        .collection('tournaments')
        .doc(tournament.id);
    final registrations = tournamentRef.collection('registrations');
    final matches = tournamentRef.collection('matches');
    final generationId =
        'phase1_${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(1 << 32)}';

    final previousGenerationId = await _claimGeneration(
      tournamentRef,
      generationId,
      replaceExisting: replaceExisting,
    );
    var replacementStarted = false;
    try {
      final snapshot = await registrations
          .where('status', isEqualTo: 'approved')
          .get();
      final teams = snapshot.docs.toList()..shuffle(Random.secure());
      if (teams.length < 2) {
        throw StateError(
          'Se necesitan al menos dos equipos aprobados para generar la fase 1.',
        );
      }

      final groupCount = tournament.format == 'por_grupos'
          ? max(2, min(tournament.groupCount, teams.length))
          : 1;
      if (tournament.format == 'por_grupos' && teams.length < groupCount * 2) {
        throw StateError(
          'Se necesitan al menos ${groupCount * 2} equipos aprobados para '
          'formar $groupCount grupos de dos o más equipos.',
        );
      }

      if (replaceExisting) {
        final existingMatches = await matches.get();
        if (existingMatches.docs.any(
          (match) => (_phaseNumber(match.data()['phase']) ?? 1) > 1,
        )) {
          throw StateError(
            'No se puede rehacer la fase regular después de generar '
            'semifinales o finales.',
          );
        }
        replacementStarted = true;
        await _deletePhaseOneMatches(existingMatches.docs);
        await _clearPhaseOneAssignments(registrations);
      } else {
        final existing = await matches
            .where('phase', isEqualTo: 1)
            .limit(1)
            .get();
        if (existing.docs.isNotEmpty) {
          throw StateError(
            'La fase 1 ya tiene partidos. No se regeneró para conservar fechas, '
            'sedes, árbitros y resultados existentes.',
          );
        }
      }

      final groups = List.generate(
        groupCount,
        (_) => <DocumentSnapshot<Map<String, dynamic>>>[],
      );
      for (var index = 0; index < teams.length; index++) {
        groups[index % groupCount].add(teams[index]);
      }

      var matchBatch = _firestore.batch();
      var writesInBatch = 0;
      for (var groupIndex = 0; groupIndex < groups.length; groupIndex++) {
        final group = groups[groupIndex];
        final groupName = tournament.format == 'por_grupos'
            ? _groupName(groupIndex)
            : 'General';
        for (final fixture in roundRobinFixtures(group.length)) {
          final home = group[fixture.$1];
          final away = group[fixture.$2];
          final match = matches.doc();
          matchBatch.set(match, {
            'id': match.id,
            'phase': 1,
            'phaseOneGenerationId': generationId,
            'jornada': fixture.$3,
            'round': fixture.$3,
            'leg': fixture.$4,
            'group': groupName,
            'homeTeamId': home.id,
            'homeTeamName': home.data()?['teamName'] ?? '',
            'awayTeamId': away.id,
            'awayTeamName': away.data()?['teamName'] ?? '',
            'status': 'scheduled',
            'createdAt': FieldValue.serverTimestamp(),
          });
          writesInBatch++;
          if (writesInBatch == 450) {
            await matchBatch.commit();
            matchBatch = _firestore.batch();
            writesInBatch = 0;
          }
        }
      }
      if (writesInBatch > 0) await matchBatch.commit();

      var teamBatch = _firestore.batch();
      writesInBatch = 0;
      for (var groupIndex = 0; groupIndex < groups.length; groupIndex++) {
        final groupName = tournament.format == 'por_grupos'
            ? _groupName(groupIndex)
            : 'General';
        for (final team in groups[groupIndex]) {
          teamBatch.set(team.reference, {
            'phaseOneGroup': groupName,
            'phaseOnePosition': null,
            'phaseOneAssignedAt': FieldValue.serverTimestamp(),
            'phaseOneGenerationId': generationId,
          }, SetOptions(merge: true));
          writesInBatch++;
          if (writesInBatch == 450) {
            await teamBatch.commit();
            teamBatch = _firestore.batch();
            writesInBatch = 0;
          }
        }
      }
      if (writesInBatch > 0) await teamBatch.commit();

      await tournamentRef.update({
        'currentPhase': 1,
        'phaseOneGeneratedAt': FieldValue.serverTimestamp(),
        'phaseOneGenerationStartedAt': FieldValue.delete(),
        'phaseOneRegenerationInProgress': FieldValue.delete(),
      });
    } catch (error, stackTrace) {
      try {
        await _rollbackGeneration(
          tournamentRef,
          registrations,
          matches,
          generationId,
          previousGenerationId: previousGenerationId,
          clearGeneratedAt: replacementStarted,
        );
      } on Object catch (rollbackError) {
        throw StateError(
          'No se pudo generar la fase 1 ($error) y la limpieza automática '
          'también falló ($rollbackError).',
        );
      }
      Error.throwWithStackTrace(error, stackTrace);
    }
  }

  Future<PhaseAdvanceResult> advancePhase(Tournament tournament) async {
    final tournamentRef = _firestore
        .collection('tournaments')
        .doc(tournament.id);
    final tournamentSnapshot = await tournamentRef.get();
    if (!tournamentSnapshot.exists) {
      throw StateError('No se encontró el torneo.');
    }

    final currentPhase =
        _phaseNumber(tournamentSnapshot.data()?['currentPhase']) ?? 1;
    if (currentPhase == 1) {
      return _advanceToSemifinals(tournamentRef);
    }
    if (currentPhase == 2) {
      return _advanceToFinals(tournamentRef);
    }
    throw StateError(
      'El torneo ya está en su fase final o no tiene una transición disponible.',
    );
  }

  Future<PhaseAdvanceResult> _advanceToSemifinals(
    DocumentReference<Map<String, dynamic>> tournamentRef,
  ) async {
    final matches = tournamentRef.collection('matches');
    final phaseOneMatches = (await matches.get()).docs
        .where((doc) => _phaseNumber(doc.data()['phase']) == 1)
        .toList();
    _requireCompletedPhase(phaseOneMatches, 'fase regular');
    if (phaseOneMatches.isEmpty) {
      throw StateError('La fase regular todavía no tiene partidos.');
    }

    final approvedTeams = await tournamentRef
        .collection('public_teams')
        .where('status', isEqualTo: 'approved')
        .get();
    final standings = calculateStandings(
      registrations: approvedTeams.docs,
      matches: phaseOneMatches,
    );
    if (standings.length < 4) {
      throw StateError(
        'Se necesitan al menos cuatro equipos aprobados para generar semifinales.',
      );
    }
    final qualified = standings.take(4).toList();
    final standingsSnapshot = [
      for (var index = 0; index < standings.length; index++)
        {
          'position': index + 1,
          'teamId': standings[index].teamId,
          'teamName': standings[index].team,
          'points': standings[index].points,
          'goalDifference': standings[index].goalDifference,
          'goalsFor': standings[index].goalsFor,
        },
    ];
    final semifinalOne = matches.doc('phase2_semifinal_1');
    final semifinalTwo = matches.doc('phase2_semifinal_2');
    final existingSemifinalOne = await semifinalOne.get();
    final existingSemifinalTwo = await semifinalTwo.get();
    if (existingSemifinalOne.exists || existingSemifinalTwo.exists) {
      throw StateError(
        'Ya existen partidos de semifinal. No se generaron duplicados.',
      );
    }

    await _firestore.runTransaction((transaction) async {
      final current = await transaction.get(tournamentRef);
      if (!current.exists ||
          (_phaseNumber(current.data()?['currentPhase']) ?? 1) != 1) {
        throw StateError(
          'La fase del torneo cambió; vuelve a cargar la pantalla.',
        );
      }
      for (final match in phaseOneMatches) {
        final fresh = await transaction.get(match.reference);
        final freshData = fresh.data();
        if (!fresh.exists ||
            freshData == null ||
            !_isApprovedCompletedMatch(freshData) ||
            !_sameFinalizedResult(match.data(), freshData)) {
          throw StateError(
            'Un partido de la fase regular cambió durante el avance. Verifica los resultados e inténtalo otra vez.',
          );
        }
      }
      final freshSemifinalOne = await transaction.get(semifinalOne);
      final freshSemifinalTwo = await transaction.get(semifinalTwo);
      if (freshSemifinalOne.exists || freshSemifinalTwo.exists) {
        throw StateError('Las semifinales ya fueron generadas.');
      }
      transaction.set(
        semifinalOne,
        _knockoutMatch(
          id: semifinalOne.id,
          phase: 2,
          stage: 'semifinal',
          bracket: 'semifinal_1',
          home: qualified[0],
          away: qualified[3],
          sourcePhase: 1,
        ),
      );
      transaction.set(
        semifinalTwo,
        _knockoutMatch(
          id: semifinalTwo.id,
          phase: 2,
          stage: 'semifinal',
          bracket: 'semifinal_2',
          home: qualified[1],
          away: qualified[2],
          sourcePhase: 1,
        ),
      );
      transaction.update(tournamentRef, {
        'currentPhase': 2,
        'phaseOneStandings': standingsSnapshot,
        'phaseTwoGeneratedAt': FieldValue.serverTimestamp(),
      });
    });

    return const PhaseAdvanceResult(
      fromPhase: 1,
      toPhase: 2,
      createdMatchCount: 2,
    );
  }

  Future<PhaseAdvanceResult> _advanceToFinals(
    DocumentReference<Map<String, dynamic>> tournamentRef,
  ) async {
    final matches = tournamentRef.collection('matches');
    final semifinals =
        (await matches.where('phase', isEqualTo: 2).get()).docs
            .where((doc) => doc.data()['stage'] == 'semifinal')
            .toList()
          ..sort((a, b) => a.id.compareTo(b.id));
    if (semifinals.length != 2) {
      throw StateError('No se encontraron las dos semifinales del torneo.');
    }
    _requireCompletedPhase(semifinals, 'semifinales');
    final winners = <String>[];
    final losers = <String>[];
    for (final semifinal in semifinals) {
      final result = _resolveKnockoutMatch(semifinal.data());
      if (result == null) {
        throw StateError(
          'Una semifinal terminó empatada. Registra la prórroga y los lanzamientos de 7 m antes de avanzar.',
        );
      }
      winners.add(result.$1);
      losers.add(result.$2);
    }

    final finalMatch = matches.doc('phase3_final');
    final thirdPlaceMatch = matches.doc('phase3_third_place');
    final existingFinal = await finalMatch.get();
    final existingThirdPlace = await thirdPlaceMatch.get();
    if (existingFinal.exists || existingThirdPlace.exists) {
      throw StateError(
        'La final o el partido por el tercer puesto ya existen.',
      );
    }

    await _firestore.runTransaction((transaction) async {
      final current = await transaction.get(tournamentRef);
      if (!current.exists ||
          _phaseNumber(current.data()?['currentPhase']) != 2) {
        throw StateError(
          'La fase del torneo cambió; vuelve a cargar la pantalla.',
        );
      }
      final freshResults = <(String, String)>[];
      for (final semifinal in semifinals) {
        final fresh = await transaction.get(semifinal.reference);
        final data = fresh.data();
        if (!fresh.exists || data == null || !_isApprovedCompletedMatch(data)) {
          throw StateError(
            'Una semifinal cambió durante el avance. Verifica sus resultados e inténtalo otra vez.',
          );
        }
        final result = _resolveKnockoutMatch(data);
        if (result == null) {
          throw StateError(
            'Una semifinal necesita un ganador; registra la prórroga y los lanzamientos de 7 m.',
          );
        }
        freshResults.add(result);
      }
      final freshFinal = await transaction.get(finalMatch);
      final freshThirdPlace = await transaction.get(thirdPlaceMatch);
      if (freshFinal.exists || freshThirdPlace.exists) {
        throw StateError('La final ya fue generada.');
      }
      final winnerOne = _standingFor(semifinals[0].data(), freshResults[0].$1);
      final winnerTwo = _standingFor(semifinals[1].data(), freshResults[1].$1);
      final loserOne = _standingFor(semifinals[0].data(), freshResults[0].$2);
      final loserTwo = _standingFor(semifinals[1].data(), freshResults[1].$2);
      transaction.set(
        finalMatch,
        _knockoutMatch(
          id: finalMatch.id,
          phase: 3,
          stage: 'final',
          bracket: 'final',
          home: winnerOne,
          away: winnerTwo,
          sourcePhase: 2,
          sourceMatchIds: [semifinals[0].id, semifinals[1].id],
        ),
      );
      transaction.set(
        thirdPlaceMatch,
        _knockoutMatch(
          id: thirdPlaceMatch.id,
          phase: 3,
          stage: 'third_place',
          bracket: 'third_place',
          home: loserOne,
          away: loserTwo,
          sourcePhase: 2,
          sourceMatchIds: [semifinals[0].id, semifinals[1].id],
        ),
      );
      transaction.update(tournamentRef, {
        'currentPhase': 3,
        'phaseThreeGeneratedAt': FieldValue.serverTimestamp(),
      });
    });

    return const PhaseAdvanceResult(
      fromPhase: 2,
      toPhase: 3,
      createdMatchCount: 2,
    );
  }

  Map<String, dynamic> _knockoutMatch({
    required String id,
    required int phase,
    required String stage,
    required String bracket,
    required StandingEntry home,
    required StandingEntry away,
    required int sourcePhase,
    List<String> sourceMatchIds = const [],
  }) => {
    'id': id,
    'phase': phase,
    'phaseName': stage,
    'stage': stage,
    'bracket': bracket,
    'sourcePhase': sourcePhase,
    'sourceMatchIds': sourceMatchIds,
    'homeTeamId': home.teamId,
    'homeTeamName': home.team,
    'awayTeamId': away.teamId,
    'awayTeamName': away.team,
    'status': 'scheduled',
    'createdAt': FieldValue.serverTimestamp(),
  };

  void _requireCompletedPhase(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> matches,
    String phaseName,
  ) {
    final incomplete = matches.where(
      (match) => !_isApprovedCompletedMatch(match.data()),
    );
    if (incomplete.isNotEmpty) {
      throw StateError(
        'No se puede cerrar $phaseName: todos sus partidos deben estar finalizados y tener la planilla aprobada.',
      );
    }
  }

  bool _isApprovedCompletedMatch(Map<String, dynamic> data) {
    final status = data['status']?.toString().trim().toLowerCase();
    final lineup =
        (data['lineupStatus'] ??
                data['rosterStatus'] ??
                data['planillaStatus'] ??
                data['lineup_status'])
            ?.toString()
            .trim()
            .toLowerCase();
    return const {
          'finished',
          'finished_match',
          'completed',
          'complete',
          'finalizado',
          'finalizada',
        }.contains(status) &&
        const {'approved', 'aprobada', 'aprobado'}.contains(lineup);
  }

  bool _sameFinalizedResult(
    Map<String, dynamic> original,
    Map<String, dynamic> current,
  ) {
    for (final key in [
      'finalHomeScore',
      'finalAwayScore',
      'homeScore',
      'awayScore',
      'shootoutHomeScore',
      'shootoutAwayScore',
      'lineupStatus',
      'rosterStatus',
      'planillaStatus',
      'lineup_status',
    ]) {
      if (original[key] != current[key]) return false;
    }
    return true;
  }

  (String, String)? _resolveKnockoutMatch(Map<String, dynamic> data) {
    final homeId =
        data['homeTeamId']?.toString() ?? data['homeTeam']?.toString() ?? '';
    final awayId =
        data['awayTeamId']?.toString() ?? data['awayTeam']?.toString() ?? '';
    final homeScore = _score(data['finalHomeScore'] ?? data['homeScore']);
    final awayScore = _score(data['finalAwayScore'] ?? data['awayScore']);
    if (homeScore > awayScore) return (homeId, awayId);
    if (awayScore > homeScore) return (awayId, homeId);
    final homeShootout = _score(data['shootoutHomeScore']);
    final awayShootout = _score(data['shootoutAwayScore']);
    if (homeShootout > awayShootout) return (homeId, awayId);
    if (awayShootout > homeShootout) return (awayId, homeId);
    final storedWinner = data['winnerTeamId']?.toString();
    if (storedWinner == homeId) return (homeId, awayId);
    if (storedWinner == awayId) return (awayId, homeId);
    return null;
  }

  StandingEntry _standingFor(Map<String, dynamic> match, String teamId) {
    final home =
        match['homeTeamId']?.toString() ?? match['homeTeam']?.toString() ?? '';
    final away =
        match['awayTeamId']?.toString() ?? match['awayTeam']?.toString() ?? '';
    final isHome = teamId == home;
    final name = isHome
        ? match['homeTeamName']?.toString() ?? home
        : match['awayTeamName']?.toString() ?? away;
    return StandingEntry(
      teamId: teamId,
      team: name,
      played: 0,
      wins: 0,
      draws: 0,
      losses: 0,
      goalsFor: 0,
      goalsAgainst: 0,
      points: 0,
    );
  }

  int? _phaseNumber(Object? value) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '');
  }

  int _score(Object? value) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  Future<String?> _claimGeneration(
    DocumentReference<Map<String, dynamic>> tournamentRef,
    String generationId, {
    bool replaceExisting = false,
  }) {
    return _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(tournamentRef);
      final data = snapshot.data();
      if (!snapshot.exists || data == null) {
        throw StateError('No se encontró el torneo.');
      }
      if (data['phaseOneGeneratedAt'] != null && !replaceExisting) {
        throw StateError(
          'La fase 1 ya fue generada. Edite los partidos existentes o contacte '
          'con administración si necesita corregirla.',
        );
      }
      if ((_phaseNumber(data['currentPhase']) ?? 1) != 1) {
        throw StateError(
          'Solo se puede rehacer el calendario antes de avanzar a eliminatorias.',
        );
      }
      if (data['phaseOneRegenerationInProgress'] == true) {
        throw StateError('Ya hay una regeneración del calendario en proceso.');
      }
      final activeGeneration = data['phaseOneGenerationId'];
      final startedAt = data['phaseOneGenerationStartedAt'];
      if (data['phaseOneGeneratedAt'] == null && activeGeneration != null) {
        final isStale =
            startedAt is Timestamp &&
            DateTime.now().difference(startedAt.toDate()) >
                const Duration(minutes: 10);
        if (!isStale) {
          throw StateError('La generación de la fase 1 ya está en proceso.');
        }
      }
      transaction.update(tournamentRef, {
        'phaseOneGenerationId': generationId,
        'phaseOneGenerationStartedAt': FieldValue.serverTimestamp(),
        if (replaceExisting) 'phaseOneRegenerationInProgress': true,
      });
      return activeGeneration?.toString();
    });
  }

  /// ES: Elimina solo partidos de la fase regular en lotes seguros para Firestore.
  /// EN: Deletes only regular-phase matches in Firestore-safe batches.
  Future<void> _deletePhaseOneMatches(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> documents,
  ) async {
    final phaseOne = documents
        .where((match) => (_phaseNumber(match.data()['phase']) ?? 1) == 1)
        .toList();
    for (var start = 0; start < phaseOne.length; start += 450) {
      final batch = _firestore.batch();
      final end = min(start + 450, phaseOne.length);
      for (final match in phaseOne.sublist(start, end)) {
        batch.delete(match.reference);
      }
      await batch.commit();
    }
  }

  /// ES: Quita grupos y posiciones anteriores antes de asignar el nuevo sorteo.
  /// EN: Clears old groups and positions before assigning the new draw.
  Future<void> _clearPhaseOneAssignments(
    CollectionReference<Map<String, dynamic>> registrations,
  ) async {
    final teams = await registrations.get();
    for (var start = 0; start < teams.docs.length; start += 450) {
      final batch = _firestore.batch();
      final end = min(start + 450, teams.docs.length);
      for (final team in teams.docs.sublist(start, end)) {
        batch.update(team.reference, {
          'phaseOneGroup': FieldValue.delete(),
          'phaseOnePosition': FieldValue.delete(),
          'phaseOneAssignedAt': FieldValue.delete(),
          'phaseOneGenerationId': FieldValue.delete(),
        });
      }
      await batch.commit();
    }
  }

  Future<void> _rollbackGeneration(
    DocumentReference<Map<String, dynamic>> tournamentRef,
    CollectionReference<Map<String, dynamic>> registrations,
    CollectionReference<Map<String, dynamic>> matches,
    String generationId, {
    String? previousGenerationId,
    bool clearGeneratedAt = false,
  }) async {
    await _deleteGeneratedMatches(matches, generationId);
    final assignedTeams = await registrations
        .where('phaseOneGenerationId', isEqualTo: generationId)
        .get();
    for (var start = 0; start < assignedTeams.docs.length; start += 450) {
      final batch = _firestore.batch();
      final end = min(start + 450, assignedTeams.docs.length);
      for (final team in assignedTeams.docs.sublist(start, end)) {
        batch.update(team.reference, {
          'phaseOneGroup': FieldValue.delete(),
          'phaseOnePosition': FieldValue.delete(),
          'phaseOneAssignedAt': FieldValue.delete(),
          'phaseOneGenerationId': FieldValue.delete(),
        });
      }
      await batch.commit();
    }
    await _firestore.runTransaction((transaction) async {
      final current = await transaction.get(tournamentRef);
      if (current.data()?['phaseOneGenerationId'] == generationId) {
        transaction.update(tournamentRef, {
          if (previousGenerationId == null)
            'phaseOneGenerationId': FieldValue.delete()
          else
            'phaseOneGenerationId': previousGenerationId,
          'phaseOneGenerationStartedAt': FieldValue.delete(),
          'phaseOneRegenerationInProgress': FieldValue.delete(),
          if (clearGeneratedAt) 'phaseOneGeneratedAt': FieldValue.delete(),
        });
      }
    });
  }

  Future<void> _deleteGeneratedMatches(
    CollectionReference<Map<String, dynamic>> matches,
    String generationId,
  ) async {
    while (true) {
      final generated = await matches
          .where('phaseOneGenerationId', isEqualTo: generationId)
          .limit(450)
          .get();
      if (generated.docs.isEmpty) return;
      final batch = _firestore.batch();
      for (final match in generated.docs) {
        batch.delete(match.reference);
      }
      await batch.commit();
    }
  }

  String _groupName(int index) =>
      String.fromCharCode('A'.codeUnitAt(0) + index);
}

List<(int, int, int, String)> roundRobinFixtures(int teamCount) {
  if (teamCount < 2) return [];

  final slots = List<int?>.generate(teamCount, (index) => index);
  if (slots.length.isOdd) slots.add(null);
  final roundCount = slots.length - 1;
  final firstLeg = <(int, int, int, String)>[];

  for (var round = 0; round < roundCount; round++) {
    for (var slot = 0; slot < slots.length ~/ 2; slot++) {
      var home = slots[slot];
      var away = slots[slots.length - 1 - slot];
      if (home == null || away == null) continue;
      if ((round + slot).isOdd) {
        final previousHome = home;
        home = away;
        away = previousHome;
      }
      firstLeg.add((home, away, round + 1, 'ida'));
    }

    final lastSlot = slots.removeLast();
    slots.insert(1, lastSlot);
  }

  return [
    ...firstLeg,
    for (final fixture in firstLeg)
      (fixture.$2, fixture.$1, fixture.$3 + roundCount, 'vuelta'),
  ];
}

List<int> advancingPositions(Tournament tournament) =>
    tournament.advancingPositions;
