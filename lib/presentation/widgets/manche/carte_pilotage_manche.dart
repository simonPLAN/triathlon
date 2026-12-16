import 'package:flutter/material.dart';

import '../../../domain/entities/manche.dart';
import 'badge_statut_manche.dart';
import 'informations_manche.dart';

/// Pilotage d'une manche par le coach responsable : participants et ordre de
/// départ, démarrage, fin et annulation. Les détails horaires sont repliés.
class CartePilotageManche extends StatelessWidget {
  const CartePilotageManche({
    super.key,
    required this.manche,
    required this.resumeParticipants,
    required this.actionEnCours,
    required this.configurationEnCours,
    required this.saisieDeleguee,
    required this.onConfigurer,
    required this.onDemarrer,
    required this.onTerminer,
    required this.onAnnuler,
  });

  final Manche manche;

  /// Ex. « 8 participants affectés · délai 120 s ».
  final String resumeParticipants;
  final bool actionEnCours;
  final bool configurationEnCours;

  /// Coach invité : il saisit les arrivées mais ne pilote pas la manche.
  final bool saisieDeleguee;

  final VoidCallback onConfigurer;
  final VoidCallback onDemarrer;
  final VoidCallback onTerminer;
  final VoidCallback onAnnuler;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final inactif = actionEnCours || configurationEnCours;
    final peutAnnuler = !manche.estTerminee && !manche.estAnnulee;

    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Row(
              children: [
                BadgeStatutManche(statut: manche.statut),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    resumeParticipants,
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
          ),
          if (saisieDeleguee)
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Text(
                'Le coach responsable conserve la configuration et le contrôle de la manche.',
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (manche.estAVenir) ...[
                    OutlinedButton.icon(
                      onPressed: inactif ? null : onConfigurer,
                      icon: configurationEnCours
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.people_outline),
                      label: Text(
                        configurationEnCours
                            ? 'Chargement des participants…'
                            : 'Participants et départs',
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: inactif ? null : onDemarrer,
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('Démarrer la manche'),
                    ),
                  ],
                  if (manche.estEnCours)
                    FilledButton.icon(
                      onPressed: inactif ? null : onTerminer,
                      icon: const Icon(Icons.flag_outlined),
                      label: const Text('Terminer la manche'),
                    ),
                  if (peutAnnuler)
                    TextButton.icon(
                      onPressed: inactif ? null : onAnnuler,
                      icon: const Icon(Icons.cancel_outlined),
                      label: const Text('Annuler la manche'),
                    ),
                ],
              ),
            ),
          ExpansionTile(
            shape: const Border(),
            collapsedShape: const Border(),
            title: Text('Horaires', style: theme.textTheme.titleSmall),
            children: [InformationsManche(manche: manche)],
          ),
        ],
      ),
    );
  }
}
