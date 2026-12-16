import 'package:flutter/material.dart';

import '../../../domain/entities/competition.dart';
import '../../../domain/entities/epreuve.dart';
import '../../controllers/epreuve_controller.dart';
import '../../widgets/commun/carte_section.dart';
import '../../widgets/epreuve/formulaire_epreuve.dart';
import '../../widgets/epreuve/gestion_affiches_epreuve.dart';

/// Écran unique de création et de modification d'une épreuve.
///
/// En création, l'écran se ferme avec l'épreuve créée.
/// En modification, il se ferme avec `true` une fois l'épreuve enregistrée.
class EditionEpreuvePage extends StatefulWidget {
  const EditionEpreuvePage.creation({
    super.key,
    required Competition this.competition,
    required this.controller,
  }) : epreuve = null,
       relaisDisponibleEnModification = false;

  const EditionEpreuvePage.modification({
    super.key,
    required Epreuve this.epreuve,
    required this.controller,
    this.relaisDisponibleEnModification = false,
  }) : competition = null;

  /// Compétition de rattachement ; renseignée uniquement en création.
  final Competition? competition;

  /// Épreuve modifiée ; `null` en création.
  final Epreuve? epreuve;

  final EpreuveController controller;

  /// En modification : la compétition est par équipes.
  final bool relaisDisponibleEnModification;

  /// Le relais n'existe qu'en compétition par équipes.
  bool get relaisDisponible =>
      competition?.estParEquipes ?? relaisDisponibleEnModification;

  @override
  State<EditionEpreuvePage> createState() => _EditionEpreuvePageState();
}

class _EditionEpreuvePageState extends State<EditionEpreuvePage> {
  /// En création : épreuve déjà enregistrée alors que l'envoi des affiches
  /// a échoué. Les champs principaux sont alors verrouillés.
  Epreuve? _epreuveCreee;
  bool _envoiAffiches = false;
  String? _erreurAffiches;

  EpreuveController get _controller => widget.controller;
  bool get _estCreation => widget.epreuve == null;

  bool get _operationEnCours => _estCreation
      ? _controller.creationEnCours ||
            _envoiAffiches ||
            (_controller.affiches?.operationEnCours ?? false)
      : _controller.operationEnCours ||
            (_controller.affiches?.operationEnCours ?? false);

  @override
  void initState() {
    super.initState();
    if (_estCreation) {
      _controller.affiches?.reinitialiser();
    }
  }

  Future<void> _creer(DonneesFormulaireEpreuve donnees) async {
    if (_operationEnCours) return;
    _controller.effacerErreur();
    setState(() {
      _envoiAffiches = true;
      _erreurAffiches = null;
    });

    try {
      var epreuve = _epreuveCreee;
      if (epreuve == null) {
        epreuve = await _controller.creer(
          competitionId: widget.competition!.id,
          discipline: donnees.discipline,
          nom: donnees.nom,
          distanceMetres: donnees.distanceMetres,
          nombreManches: donnees.nombreManches,
          ordre: donnees.ordre,
          dureeLimiteSecondes: donnees.dureeLimiteSecondes,
          modeChrono: donnees.modeChrono,
          tempsManchesSecondes: donnees.tempsManchesSecondes,
          eliminationHorsTemps: donnees.eliminationHorsTemps,
          modeClassement: donnees.modeClassement,
          relais: donnees.relais,
        );
        if (!mounted) return;
        if (epreuve == null) {
          _afficherErreur(
            _controller.erreur ?? 'L’épreuve n’a pas pu être créée.',
          );
          return;
        }
        setState(() => _epreuveCreee = epreuve);
      }

      final affiches = _controller.affiches;
      if (affiches != null) {
        for (var index = 0; index < donnees.affiches.length; index++) {
          final position = index + 1;
          if (affiches.affiches.any((a) => a.position == position)) continue;
          final attente = donnees.affiches[index];
          final succes = await affiches.ajouterFichier(
            epreuveId: epreuve.id,
            position: position,
            texteAlternatif: attente.texteAlternatif,
            fichier: attente.fichier,
          );
          if (!mounted) return;
          if (!succes) {
            setState(() {
              _erreurAffiches =
                  affiches.erreur ??
                  'L’épreuve est créée, mais une affiche n’a pas été envoyée.';
            });
            return;
          }
        }
      }

      if (mounted) Navigator.of(context).pop(epreuve);
    } finally {
      if (mounted) setState(() => _envoiAffiches = false);
    }
  }

  Future<void> _modifier(DonneesFormulaireEpreuve donnees) async {
    final succes = await _controller.modifier(
      widget.epreuve!.copierAvec(
        discipline: donnees.discipline,
        nom: donnees.nom,
        distanceMetres: donnees.distanceMetres,
        nombreManches: donnees.nombreManches,
        ordre: donnees.ordre,
        dureeLimiteSecondes: donnees.dureeLimiteSecondes,
        modeChrono: donnees.modeChrono,
        tempsManchesSecondes: donnees.tempsManchesSecondes,
        eliminationHorsTemps: donnees.eliminationHorsTemps,
        modeClassement: donnees.modeClassement,
        relais: donnees.relais,
      ),
    );
    if (!mounted) return;
    if (succes) {
      Navigator.of(context).pop(true);
    } else {
      _afficherErreur(_controller.erreur ?? 'Modification impossible.');
    }
  }

  void _afficherErreur(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Theme.of(context).colorScheme.error,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return PopScope(
          canPop: !_operationEnCours,
          child: Scaffold(
            appBar: AppBar(
              title: Text(
                _estCreation ? 'Créer une épreuve' : 'Modifier l’épreuve',
              ),
            ),
            body: SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: _estCreation
                          ? _contenuCreation(context)
                          : _contenuModification(),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  List<Widget> _contenuCreation(BuildContext context) {
    return [
      _EnteteCreationEpreuve(nomCompetition: widget.competition!.nom),
      if (_epreuveCreee != null) ...[
        const SizedBox(height: 16),
        Material(
          color: Theme.of(context).colorScheme.secondaryContainer,
          borderRadius: BorderRadius.circular(12),
          child: const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'L’épreuve est créée. Les informations principales sont verrouillées pendant la reprise de l’envoi des affiches.',
            ),
          ),
        ),
      ],
      const SizedBox(height: 24),
      if (_controller.erreur != null) ...[
        _MessageErreurEpreuve(
          message: _controller.erreur!,
          onFermer: _controller.effacerErreur,
        ),
        const SizedBox(height: 16),
      ],
      if (_erreurAffiches != null) ...[
        _MessageErreurEpreuve(
          message: _erreurAffiches!,
          onFermer: () => setState(() => _erreurAffiches = null),
        ),
        const SizedBox(height: 16),
      ],
      FormulaireEpreuve(
        ordreInitial: _controller.prochainOrdre(),
        relaisDisponible: widget.relaisDisponible,
        enregistrementEnCours: _operationEnCours,
        champsPrincipauxActifs: _epreuveCreee == null,
        affichesController: _controller.affiches,
        libelleBouton: _epreuveCreee == null
            ? 'Créer l’épreuve'
            : 'Réessayer l’envoi',
        onValider: _creer,
      ),
    ];
  }

  List<Widget> _contenuModification() {
    final epreuve = widget.epreuve!;
    final affiches = _controller.affiches;
    return [
      CarteSection(
        titre: epreuve.nom,
        sousTitre:
            'Les manches à venir sont ajustées automatiquement au nombre choisi. '
            'Les manches déjà commencées ou avec résultats sont protégées.',
        child: FormulaireEpreuve(
          disciplineInitiale: epreuve.discipline,
          nomInitial: epreuve.nom,
          distanceInitiale: epreuve.distanceMetres,
          nombreManchesInitial: epreuve.nombreManches,
          ordreInitial: epreuve.ordre,
          dureeLimiteInitiale: epreuve.dureeLimiteSecondes,
          modeChronoInitial: epreuve.modeChrono,
          tempsManchesInitiaux: epreuve.tempsManchesSecondes,
          eliminationInitiale: epreuve.eliminationHorsTemps,
          modeClassementInitial: epreuve.modeClassement,
          relaisInitial: epreuve.relais,
          relaisDisponible: widget.relaisDisponible,
          enregistrementEnCours: _controller.operationEnCours,
          libelleBouton: 'Enregistrer les modifications',
          onValider: _modifier,
        ),
      ),
      if (affiches != null) ...[
        const SizedBox(height: 16),
        CarteSection(
          titre: 'Affiches de l’épreuve',
          sousTitre: 'Les affiches sont modifiables tant que la compétition reste en brouillon.',
          child: GestionAffichesEpreuve(
            epreuveId: epreuve.id,
            controller: affiches,
          ),
        ),
      ],
    ];
  }
}

class _EnteteCreationEpreuve extends StatelessWidget {
  const _EnteteCreationEpreuve({required this.nomCompetition});

  final String nomCompetition;

  @override
  Widget build(BuildContext context) {
    final couleurs = Theme.of(context).colorScheme;
    return Card(
      color: couleurs.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            Icon(
              Icons.sports_outlined,
              size: 42,
              color: couleurs.onPrimaryContainer,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Nouvelle épreuve',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    nomCompetition,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageErreurEpreuve extends StatelessWidget {
  const _MessageErreurEpreuve({required this.message, required this.onFermer});

  final String message;
  final VoidCallback onFermer;

  @override
  Widget build(BuildContext context) {
    final couleurs = Theme.of(context).colorScheme;

    return Material(
      color: couleurs.errorContainer,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Row(
          children: [
            Icon(Icons.error_outline, color: couleurs.onErrorContainer),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: couleurs.onErrorContainer),
              ),
            ),
            IconButton(
              tooltip: 'Fermer le message',
              onPressed: onFermer,
              icon: Icon(Icons.close, color: couleurs.onErrorContainer),
            ),
          ],
        ),
      ),
    );
  }
}
