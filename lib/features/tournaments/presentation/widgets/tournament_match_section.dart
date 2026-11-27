import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../matches/data/match_repository.dart';
import '../../domain/models/tournament_models.dart';
import 'tournament_matchday_view.dart';

class TournamentMatchSection extends StatefulWidget {
  const TournamentMatchSection({
    required this.tournament,
    required this.canManage,
    super.key,
  });

  final Tournament tournament;
  final bool canManage;

  @override
  State<TournamentMatchSection> createState() => _TournamentMatchSectionState();
}

class _TournamentMatchSectionState extends State<TournamentMatchSection> {
  late Stream<QuerySnapshot<Map<String, dynamic>>> _matchesStream;

  @override
  void initState() {
    super.initState();
    _matchesStream = MatchRepository().watchTournamentMatchDocuments(
      widget.tournament.id,
    );
  }

  @override
  void didUpdateWidget(covariant TournamentMatchSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tournament.id != widget.tournament.id) {
      _matchesStream = MatchRepository().watchTournamentMatchDocuments(
        widget.tournament.id,
      );
    }
  }

  @override
  Widget build(BuildContext context) =>
      StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _matchesStream,
        builder: (context, snapshot) {
          if (snapshot.hasError && !snapshot.hasData) {
            return Card(
              child: ListTile(
                leading: Icon(
                  Icons.cloud_off_outlined,
                  color: Theme.of(context).colorScheme.error,
                ),
                title: const Text('No se pudieron cargar las jornadas.'),
                subtitle: Text(
                  snapshot.error is FirebaseException
                      ? 'Código: ${(snapshot.error as FirebaseException).code}'
                      : 'Intenta cargar los partidos nuevamente.',
                ),
              ),
            );
          }

          if (!snapshot.hasData) {
            return const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            );
          }

          final matches = snapshot.data!.docs.map((doc) {
            final data = Map<String, dynamic>.from(doc.data());
            data['id'] = doc.id;
            data['tournamentId'] = widget.tournament.id;
            return data;
          }).toList();

          if (matches.isEmpty) {
            return Card(
              child: ListTile(
                leading: const Icon(Icons.event_note_outlined),
                title: const Text('Aún no hay partidos programados.'),
                subtitle: widget.canManage
                    ? const Text('Agrega partidos o genera la fase regular.')
                    : null,
              ),
            );
          }

          return TournamentMatchdayView(
            tournament: widget.tournament,
            matches: matches,
            canManage: widget.canManage,
          );
        },
      );
}
