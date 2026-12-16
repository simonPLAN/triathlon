import 'package:flutter/material.dart';

import '../../../application/use_cases/epreuve/gerer_partage_epreuve.dart';
import '../../../domain/entities/competition.dart';
import '../../../domain/entities/epreuve.dart';
import '../../../domain/entities/manche.dart';
import '../../controllers/affiches_epreuve_controller.dart';
import '../../controllers/inscription_controller.dart';
import '../../controllers/manche_controller.dart';
import '../../controllers/resultat_controller.dart';
import '../../pages/resultat/resultats_manche_page.dart';
import '../epreuve/galerie_affiches_epreuve.dart';
import 'carte_manche.dart';

/// Manches d'une épreuve, affichées dépliées sous la carte de l'épreuve.
///
/// Le [MancheController] ne contient les manches que d'une épreuve à la fois :
/// une seule section doit donc être ouverte à la fois.
class SectionManchesEpreuve extends StatefulWidget {
  const SectionManchesEpreuve({
    super.key,
    required this.competition,
    required this.epreuve,
    required this.controller,
    required this.resultatController,
    required this.inscriptionController,
    this.affichesController,
    this.saisieDeleguee = false,
    this.partages,
  });

  final Competition competition;
  final Epreuve epreuve;
  final MancheController controller;
  final ResultatController resultatController;
  final InscriptionController inscriptionController;
  final AffichesEpreuveController? affichesController;
  final bool saisieDeleguee;
  final GererPartageEpreuve? partages;

  @override
  State<SectionManchesEpreuve> createState() => _SectionManchesEpreuveState();
}

class _SectionManchesEpreuveState extends State<SectionManchesEpreuve> {
  MancheController get _controller => widget.controller;

  bool get _generationAutorisee =>
      !widget.saisieDeleguee && widget.competition.estBrouillon;

  /// Manches de cette épreuve uniquement : le contrôleur partagé peut encore
  /// contenir celles d'une autre épreuve pendant le chargement.
  List<Manche> get _manches => _controller.manches
      .where((m) => m.epreuveId == widget.epreuve.id)
      .toList(growable: false);

  @override
  void initState() {
    super.initState();
    _controller.addListener(_actualiser);
    _chargerEtGenererSiNecessaire();
  }

  @override
  void didUpdateWidget(covariant SectionManchesEpreuve oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_actualiser);
      widget.controller.addListener(_actualiser);
    }
    if (oldWidget.epreuve.id != widget.epreuve.id) {
      _chargerEtGenererSiNecessaire();
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_actualiser);
    super.dispose();
  }

  void _actualiser() {
    if (mounted) setState(() {});
  }

  Future<void> _charger() => _controller.charger(widget.epreuve.id);

  Future<void> _chargerEtGenererSiNecessaire() async {
    await _charger();
    if (!mounted ||
        !widget.competition.estBrouillon ||
        _manches.isNotEmpty ||
        _controller.generationEnCours) {
      return;
    }
    await _controller.generer(widget.epreuve);
  }

  Future<void> _genererManches() async {
    final confirmation = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Générer les manches ?'),
        content: Text(
          '${widget.epreuve.nombreManches} manche(s) '
          'seront créées pour l’épreuve « ${widget.epreuve.nom} ».',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Générer'),
          ),
        ],
      ),
    );
    if (confirmation != true || !mounted) return;

    final manches = await _controller.generer(widget.epreuve);
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      manches == null
          ? SnackBar(
              content: Text(
                _controller.erreur ?? 'Les manches n’ont pas pu être générées.',
              ),
              backgroundColor: Theme.of(context).colorScheme.error,
            )
          : SnackBar(content: Text('${manches.length} manche(s) générée(s).')),
    );
  }

  Future<void> _publierTousLesResultats() async {
    if (_controller.actionEnCours || _controller.chargement) return;
    final nombre = _manches.where((m) => m.peutPublierResultats).length;
    if (nombre == 0) return;

    final confirme = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Publier tous les résultats ?'),
        content: Text(
          'Les résultats de $nombre manche(s) terminée(s) seront visibles '
          'par les athlètes inscrits. Les manches en cours ou à venir '
          'ne seront pas publiées.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Publier'),
          ),
        ],
      ),
    );
    if (confirme != true || !mounted) return;

    final nombrePublie = await _controller.publierTousLesResultats();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          nombrePublie == null
              ? _controller.erreur ?? 'La publication a échoué.'
              : '$nombrePublie manche(s) publiée(s).',
        ),
      ),
    );
  }

  Future<void> _ouvrirManche(Manche manche) async {
    widget.resultatController.reinitialiser();
    await Navigator.of(context).push<Manche>(
      MaterialPageRoute<Manche>(
        builder: (context) => ResultatsManchePage(
          competition: widget.competition,
          epreuve: widget.epreuve,
          manche: manche,
          mancheController: _controller,
          resultatController: widget.resultatController,
          inscriptionController: widget.inscriptionController,
          saisieDeleguee: widget.saisieDeleguee,
          partages: widget.partages,
        ),
      ),
    );
    // L'écran de la manche a pu charger une autre épreuve dans le
    // contrôleur partagé (enchaînement) : on recharge celle-ci.
    if (mounted) await _charger();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final manches = _manches;
    final occupe =
        _controller.actionEnCours ||
        _controller.chargement ||
        _controller.generationEnCours;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 0, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.saisieDeleguee)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Accès délégué : consultation des manches et saisie des résultats.',
                style: theme.textTheme.bodySmall,
              ),
            ),
          if (_controller.chargement && manches.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_controller.erreur != null && manches.isEmpty) ...[
            Text(
              _controller.erreur!,
              style: TextStyle(color: theme.colorScheme.error),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _charger,
                icon: const Icon(Icons.refresh),
                label: const Text('Réessayer'),
              ),
            ),
          ] else if (manches.isEmpty) ...[
            Text(
              _generationAutorisee
                  ? 'Aucune manche. ${widget.epreuve.nombreManches} manche(s) peuvent être générées.'
                  : 'Aucune manche n’a encore été créée pour cette épreuve.',
            ),
            if (_generationAutorisee)
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.tonalIcon(
                  onPressed: _controller.generationEnCours
                      ? null
                      : _genererManches,
                  icon: const Icon(Icons.auto_awesome),
                  label: const Text('Générer les manches'),
                ),
              ),
          ] else
            for (final manche in manches)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: CarteManche(
                  manche: manche,
                  onTap: () => _ouvrirManche(manche),
                ),
              ),
          Wrap(
            spacing: 8,
            children: [
              if (!widget.saisieDeleguee &&
                  manches.any((m) => m.peutPublierResultats))
                FilledButton.icon(
                  onPressed: occupe ? null : _publierTousLesResultats,
                  icon: const Icon(Icons.publish_outlined),
                  label: const Text('Publier tous les résultats'),
                ),
              if (widget.affichesController != null)
                TextButton.icon(
                  onPressed: () => ouvrirGalerieAffichesEpreuve(
                    context: context,
                    epreuveId: widget.epreuve.id,
                    controller: widget.affichesController!,
                    titre: 'Affiches — ${widget.epreuve.nom}',
                  ),
                  icon: const Icon(Icons.image_outlined),
                  label: const Text('Voir les affiches'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
