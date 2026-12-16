import 'package:flutter/material.dart';

import '../../../domain/entities/competition.dart';
import '../../../domain/entities/profil_utilisateur.dart';
import '../../controllers/competition_controller.dart';
import '../../widgets/competition/formulaire_competition.dart';

/// Écran unique de création et de modification d'une compétition.
///
/// En création, l'écran se ferme avec `true` une fois la compétition créée.
/// En modification, il se ferme avec la compétition modifiée.
class EditionCompetitionPage extends StatelessWidget {
  const EditionCompetitionPage.creation({
    super.key,
    required this.controller,
    required ProfilUtilisateur this.profilCoach,
  }) : competition = null;

  const EditionCompetitionPage.modification({
    super.key,
    required this.controller,
    required Competition this.competition,
  }) : profilCoach = null;

  final CompetitionController controller;

  /// Compétition modifiée ; `null` en création.
  final Competition? competition;

  /// Coach créateur ; renseigné uniquement en création.
  final ProfilUtilisateur? profilCoach;

  bool get _estCreation => competition == null;

  bool get _enregistrementEnCours => _estCreation
      ? controller.creationEnCours
      : controller.modificationEnCours;

  Future<void> _enregistrer(
    BuildContext context,
    DonneesFormulaireCompetition donnees,
  ) async {
    controller.effacerErreur();

    final competitionExistante = competition;
    final Competition? resultat;
    if (competitionExistante == null) {
      resultat = await controller.creer(
        nom: donnees.nom,
        description: donnees.description,
        lieu: donnees.lieu,
        dateCompetition: donnees.dateCompetition,
        coachId: profilCoach!.id,
        demarrageAutomatiqueMancheSuivante:
            donnees.demarrageAutomatiqueMancheSuivante,
        mode: donnees.mode,
        tailleEquipeMax: donnees.tailleEquipeMax,
        image: donnees.image,
      );
    } else {
      resultat = await controller.modifier(
        competition: competitionExistante,
        nom: donnees.nom,
        description: donnees.description,
        lieu: donnees.lieu,
        dateCompetition: donnees.dateCompetition,
        demarrageAutomatiqueMancheSuivante:
            donnees.demarrageAutomatiqueMancheSuivante,
        mode: donnees.mode,
        tailleEquipeMax: donnees.tailleEquipeMax,
        image: donnees.image,
        supprimerImage: donnees.supprimerImage,
      );
    }

    if (!context.mounted) {
      return;
    }

    if (resultat != null) {
      if (_estCreation) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('La compétition a été créée.')),
        );
        Navigator.of(context).pop(true);
      } else {
        Navigator.of(context).pop(resultat);
      }
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          controller.erreur ??
              (_estCreation
                  ? 'La compétition n’a pas pu être créée.'
                  : 'La compétition n’a pas pu être modifiée.'),
        ),
        backgroundColor: Theme.of(context).colorScheme.error,
      ),
    );
  }

  Future<bool> _confirmerFermeture(BuildContext context) async {
    if (controller.creationEnCours) {
      return false;
    }

    final quitter = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Quitter la création ?'),
          content: const Text(
            'Les informations saisies ne seront pas enregistrées.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Continuer'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Quitter'),
            ),
          ],
        );
      },
    );

    return quitter ?? false;
  }

  Future<void> _fermerApresConfirmation(BuildContext context) async {
    final quitter = await _confirmerFermeture(context);
    if (quitter && context.mounted) {
      Navigator.of(context).pop(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, child) {
        final competitionExistante = competition;
        return PopScope(
          // En création, on confirme avant de perdre la saisie.
          canPop: !_estCreation && !controller.modificationEnCours,
          onPopInvokedWithResult: (didPop, result) async {
            if (didPop || !_estCreation) {
              return;
            }
            await _fermerApresConfirmation(context);
          },
          child: Scaffold(
            appBar: AppBar(
              title: Text(
                _estCreation
                    ? 'Créer une compétition'
                    : 'Modifier la compétition',
              ),
              leading: _estCreation
                  ? IconButton(
                      tooltip: 'Fermer',
                      onPressed: controller.creationEnCours
                          ? null
                          : () => _fermerApresConfirmation(context),
                      icon: const Icon(Icons.close),
                    )
                  : null,
            ),
            body: SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _EnteteEdition(
                          icone: _estCreation
                              ? Icons.emoji_events_outlined
                              : Icons.edit_outlined,
                          titre: _estCreation
                              ? 'Nouvelle compétition'
                              : 'Modification',
                          sousTitre: _estCreation
                              ? 'Créée par ${profilCoach!.nomComplet}'
                              : competitionExistante!.nom,
                        ),
                        const SizedBox(height: 24),
                        if (controller.erreur != null) ...[
                          _MessageErreur(
                            message: controller.erreur!,
                            onFermer: controller.effacerErreur,
                          ),
                          const SizedBox(height: 16),
                        ],
                        if (competitionExistante == null)
                          FormulaireCompetition(
                            enregistrementEnCours: _enregistrementEnCours,
                            onSelectionnerImage: controller.selectionnerImage,
                            onValider: (donnees) =>
                                _enregistrer(context, donnees),
                          )
                        else
                          FormulaireCompetition(
                            nomInitial: competitionExistante.nom,
                            descriptionInitiale:
                                competitionExistante.description ?? '',
                            lieuInitial: competitionExistante.lieu ?? '',
                            dateInitiale: competitionExistante.dateCompetition,
                            demarrageAutomatiqueInitial: competitionExistante
                                .demarrageAutomatiqueMancheSuivante,
                            modeInitial: competitionExistante.mode,
                            tailleEquipeMaxInitiale:
                                competitionExistante.tailleEquipeMax,
                            modeModifiable: competitionExistante.estBrouillon,
                            imageInitiale: competitionExistante.imageUrl,
                            onSelectionnerImage: controller.selectionnerImage,
                            enregistrementEnCours: _enregistrementEnCours,
                            libelleBouton: 'Enregistrer les modifications',
                            onValider: (donnees) =>
                                _enregistrer(context, donnees),
                          ),
                      ],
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
}

class _EnteteEdition extends StatelessWidget {
  const _EnteteEdition({
    required this.icone,
    required this.titre,
    required this.sousTitre,
  });

  final IconData icone;
  final String titre;
  final String sousTitre;

  @override
  Widget build(BuildContext context) {
    final couleurs = Theme.of(context).colorScheme;
    return Card(
      color: couleurs.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            Icon(icone, size: 42, color: couleurs.onPrimaryContainer),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(titre, style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 4),
                  Text(
                    sousTitre,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium,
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

class _MessageErreur extends StatelessWidget {
  const _MessageErreur({required this.message, required this.onFermer});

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
