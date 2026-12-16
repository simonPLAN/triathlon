import 'package:flutter/material.dart';

import 'carte_action_coach.dart';

class GrilleActionsCoach extends StatelessWidget {
  const GrilleActionsCoach({
    super.key,
    required this.onVoirCompetitions,
    required this.onVoirEpreuvesPartagees,
    required this.onVoirAthletes,
  });

  final VoidCallback onVoirCompetitions;
  final VoidCallback onVoirEpreuvesPartagees;
  final VoidCallback onVoirAthletes;

  @override
  Widget build(BuildContext context) {
    final couleurs = Theme.of(context).colorScheme;
    final cartes = [
      CarteActionCoach(
        titre: 'Mes compétitions',
        description: 'Épreuves, inscriptions, équipes et résultats.',
        icone: Icons.emoji_events_outlined,
        couleur: couleurs.primary,
        onTap: onVoirCompetitions,
      ),
      CarteActionCoach(
        titre: 'Épreuves partagées',
        description: 'Saisir les résultats confiés par un autre coach.',
        icone: Icons.assignment_ind_outlined,
        couleur: couleurs.tertiary,
        onTap: onVoirEpreuvesPartagees,
      ),
      CarteActionCoach(
        titre: 'Athlètes',
        description: 'Profils, groupes et athlètes de votre club.',
        icone: Icons.groups_outlined,
        couleur: couleurs.secondary,
        onTap: onVoirAthletes,
      ),
    ];
    return LayoutBuilder(
      builder: (context, contraintes) {
        if (contraintes.maxWidth < 640) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              cartes[0],
              const SizedBox(height: 16),
              cartes[1],
              const SizedBox(height: 16),
              cartes[2],
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            cartes[0],
            const SizedBox(height: 16),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: cartes[1]),
                  const SizedBox(width: 16),
                  Expanded(child: cartes[2]),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
