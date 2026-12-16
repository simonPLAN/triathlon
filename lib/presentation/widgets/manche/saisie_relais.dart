import 'package:flutter/material.dart';

import '../../../domain/entities/equipe.dart';
import '../../../domain/entities/passage_relais.dart';
import '../../../domain/services/temps_relais.dart';
import '../../formatters/temps_resultat.dart';

/// Saisie d'une manche en relais : pour chaque équipe encore en course, le
/// coach touche le relayeur qui termine son relais. L'ordre se construit au
/// fil de la saisie ; le dernier relayeur fait arriver l'équipe.
class SaisieRelais extends StatelessWidget {
  const SaisieRelais({
    super.key,
    required this.equipes,
    required this.passages,
    required this.nomsAthletes,
    required this.heureDepart,
    required this.active,
    required this.onPassage,
    required this.onAnnuler,
  });

  /// Équipes de la manche sans résultat.
  final List<Equipe> equipes;
  final List<PassageRelais> passages;
  final Map<String, String> nomsAthletes;
  final DateTime? heureDepart;
  final bool active;
  final ValueChanged<String> onPassage;
  final ValueChanged<String> onAnnuler;

  @override
  Widget build(BuildContext context) {
    if (equipes.isEmpty) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(20),
          child: Text(
            'Toutes les équipes possèdent déjà un résultat.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final equipe in equipes)
          _CarteEquipeRelais(
            equipe: equipe,
            passages: passages.where((p) => p.equipeId == equipe.id).toList()
              ..sort((a, b) => a.numeroRelais.compareTo(b.numeroRelais)),
            nomsAthletes: nomsAthletes,
            heureDepart: heureDepart,
            active: active,
            onPassage: onPassage,
            onAnnuler: onAnnuler,
          ),
      ],
    );
  }
}

class _CarteEquipeRelais extends StatelessWidget {
  const _CarteEquipeRelais({
    required this.equipe,
    required this.passages,
    required this.nomsAthletes,
    required this.heureDepart,
    required this.active,
    required this.onPassage,
    required this.onAnnuler,
  });

  final Equipe equipe;
  final List<PassageRelais> passages;
  final Map<String, String> nomsAthletes;
  final DateTime? heureDepart;
  final bool active;
  final ValueChanged<String> onPassage;
  final ValueChanged<String> onAnnuler;

  @override
  Widget build(BuildContext context) {
    final passes = {for (final p in passages) p.athleteId};
    final restants =
        equipe.athleteIds.where((id) => !passes.contains(id)).toList()
          ..sort((a, b) => _nom(a).compareTo(_nom(b)));
    final depart = heureDepart;
    final temps = depart == null
        ? const <String, Duration>{}
        : TempsRelais.parRelayeur(
            heureDepart: depart,
            passagesEquipe: passages,
          );
    final relaisEnCours = passages.length + 1;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(equipe.nom, style: Theme.of(context).textTheme.titleMedium),
            Text(
              'Relais $relaisEnCours/${equipe.nombreMembres} : '
              'touche le relayeur qui termine.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final passage in passages)
                  InputChip(
                    key: Key('passage-${passage.athleteId}'),
                    avatar: CircleAvatar(
                      child: Text('${passage.numeroRelais}'),
                    ),
                    label: Text(
                      '${_nom(passage.athleteId)} · '
                      '${TempsResultat.formater(temps[passage.athleteId]?.inMilliseconds ?? 0)}',
                    ),
                    // Seul le dernier passage s'annule.
                    onDeleted: active && passage == passages.last
                        ? () => onAnnuler(passage.athleteId)
                        : null,
                    deleteButtonTooltipMessage: 'Annuler ce passage',
                  ),
                for (final athleteId in restants)
                  FilledButton.tonal(
                    key: Key('relayeur-$athleteId'),
                    onPressed: active ? () => onPassage(athleteId) : null,
                    child: Text(_nom(athleteId)),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _nom(String athleteId) => nomsAthletes[athleteId] ?? 'Relayeur';
}
