import 'package:flutter/material.dart';

import '../../../domain/entities/donnee_statistique.dart';
import '../../widgets/resultat/statistiques_resultats.dart';

import '../../widgets/commun/carte_section.dart';
import '../../widgets/commun/message_erreur.dart';

import '../../../domain/entities/competition.dart';
import '../../../domain/entities/epreuve.dart';
import '../../controllers/dashboard_resultats_controller.dart';
import '../../controllers/epreuve_controller.dart';
import '../../controllers/manche_controller.dart';
import '../../controllers/resultat_controller.dart';
import '../../formatters/temps_resultat.dart';

class DashboardResultatsCompetitionPage extends StatefulWidget {
  const DashboardResultatsCompetitionPage({
    super.key,
    required this.competition,
    required this.epreuveController,
    required this.mancheController,
    required this.resultatController,
  });

  final Competition competition;
  final EpreuveController epreuveController;
  final MancheController mancheController;
  final ResultatController resultatController;

  @override
  State<DashboardResultatsCompetitionPage> createState() =>
      _DashboardResultatsCompetitionPageState();
}

class _DashboardResultatsCompetitionPageState
    extends State<DashboardResultatsCompetitionPage> {
  late final DashboardResultatsController _controller;

  @override
  void initState() {
    super.initState();
    _controller = DashboardResultatsController(
      widget.epreuveController,
      widget.mancheController,
      widget.resultatController,
      consulter: widget.epreuveController.consulterResultatsCompetition,
    )..addListener(_actualiser);
    _controller.charger(widget.competition.id);
  }

  @override
  void dispose() {
    _controller.removeListener(_actualiser);
    _controller.dispose();
    super.dispose();
  }

  void _actualiser() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Résultats et statistiques'),
        actions: [
          IconButton(
            tooltip: 'Actualiser',
            onPressed: _controller.chargement
                ? null
                : () => _controller.charger(widget.competition.id),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _controller.chargement
          ? const Center(child: CircularProgressIndicator())
          : _controller.erreur != null
          ? _ErreurDashboard(
              message: _controller.erreur!,
              onReessayer: () => _controller.charger(widget.competition.id),
            )
          : RefreshIndicator(
              onRefresh: () => _controller.charger(widget.competition.id),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                children: [
                  CarteSection(
                    titre: widget.competition.nom,
                    sousTitre: 'Vue d’ensemble des résultats de la compétition',
                    icone: Icons.leaderboard_outlined,
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        Chip(
                          label: Text(
                            '${_controller.classement.length} athlète(s) classé(s)',
                          ),
                        ),
                        Chip(
                          label: Text(
                            '${_controller.lignes.length} résultat(s)',
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  _FiltreEpreuve(
                    epreuves: _controller.epreuves,
                    valeur: _controller.filtreEpreuveId,
                    onChanged: _controller.filtrerParEpreuve,
                  ),
                  const SizedBox(height: 20),
                  StatistiquesResultats(
                    provenance:
                        'Résultats enregistrés, provisoires et publiés. '
                        'Le filtre d’épreuve s’applique aux graphiques.',
                    donnees: [
                      for (final ligne in _controller.lignes)
                        DonneeStatistique(
                          athleteId: ligne.resultat.athlete.id,
                          nomAthlete: ligne.resultat.athlete.nomComplet,
                          epreuveId: ligne.epreuve.id,
                          nomEpreuve: ligne.epreuve.nom,
                          mancheId: ligne.manche.id,
                          numeroManche: ligne.manche.numero,
                          points: ligne.resultat.points,
                          statut: ligne.resultat.statut.name == 'horsDelai'
                              ? 'hors_delai'
                              : ligne.resultat.statut.name,
                          tempsMillisecondes:
                              ligne.resultat.tempsTotalMillisecondes,
                        ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Classement cumulé',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  if (_controller.classement.isEmpty)
                    const Text('Aucun résultat enregistré.')
                  else
                    ..._controller.classement.asMap().entries.map(
                      (entry) => _CarteClassement(
                        rang: entry.value.rang,
                        classement: entry.value,
                      ),
                    ),
                  for (final classement in _controller.classementsAuTemps) ...[
                    const SizedBox(height: 24),
                    _ClassementAuTemps(classement: classement),
                  ],
                  const SizedBox(height: 24),
                  Text(
                    'Détail par manche',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  if (_controller.lignes.isEmpty)
                    const Text('Aucun détail disponible.')
                  else
                    ..._controller.lignes.map(
                      (ligne) => _CarteDetail(ligne: ligne),
                    ),
                ],
              ),
            ),
    );
  }
}

class _FiltreEpreuve extends StatelessWidget {
  const _FiltreEpreuve({
    required this.epreuves,
    required this.valeur,
    required this.onChanged,
  });

  final List<Epreuve> epreuves;
  final String? valeur;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String?>(
      initialValue: valeur,
      decoration: const InputDecoration(
        labelText: 'Filtrer par épreuve',
        border: OutlineInputBorder(),
      ),
      items: [
        const DropdownMenuItem<String?>(
          value: null,
          child: Text('Toutes les épreuves'),
        ),
        ...epreuves.map(
          (epreuve) => DropdownMenuItem<String?>(
            value: epreuve.id,
            child: Text(epreuve.nom),
          ),
        ),
      ],
      onChanged: onChanged,
    );
  }
}

class _CarteClassement extends StatelessWidget {
  const _CarteClassement({required this.rang, required this.classement});

  final int rang;
  final DashboardAthleteStanding classement;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: CircleAvatar(child: Text('$rang')),
        title: Text(classement.nom),
        subtitle: Text('${classement.manches} manche(s) comptabilisée(s)'),
        trailing: Text(
          '${classement.points} pt',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}

class _CarteDetail extends StatelessWidget {
  const _CarteDetail({required this.ligne});

  final DashboardResultatLine ligne;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        title: Text(ligne.resultat.athlete.nomComplet),
        subtitle: Text(
          '${ligne.epreuve.nom} • Manche ${ligne.manche.numero} • '
          '${ligne.resultat.statut.name}',
        ),
        trailing: Text('${ligne.resultat.points} pt'),
      ),
    );
  }
}

class _ErreurDashboard extends StatelessWidget {
  const _ErreurDashboard({required this.message, required this.onReessayer});
  final String message;
  final Future<void> Function() onReessayer;

  @override
  Widget build(BuildContext context) => MessageErreur(
    titre: 'Impossible de charger le classement',
    message: message,
    onReessayer: onReessayer,
  );
}

class _ClassementAuTemps extends StatelessWidget {
  const _ClassementAuTemps({required this.classement});

  final ClassementTempsEpreuve classement;

  @override
  Widget build(BuildContext context) {
    final lignes = classement.lignes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Temps cumulé — ${classement.epreuve.nom}',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 4),
        Text(
          'Plus petit temps total sur toutes les manches. Ceux qui n’ont pas '
          'fini chaque manche sont classés après.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        if (lignes.isEmpty)
          const Text('Aucun temps enregistré.')
        else
          for (final ligne in lignes)
            Card(
              child: ListTile(
                leading: CircleAvatar(child: Text('${ligne.rang}')),
                title: Text(ligne.nom),
                subtitle: Text(
                  ligne.complet
                      ? '${ligne.manchesTerminees} manche(s) terminée(s)'
                      : '${ligne.manchesTerminees}/${ligne.manchesCourues} manche(s) terminée(s)',
                ),
                trailing: Text(
                  TempsResultat.formater(ligne.tempsTotalMillisecondes),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ),
      ],
    );
  }
}
