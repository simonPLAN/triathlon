import 'package:flutter/material.dart';

import '../../theme/espacements_application.dart';
import '../commun/carte_section.dart';

/// Raccourci de l'accueil : pastille d'icône, titre, courte description.
class CarteActionCoach extends StatelessWidget {
  const CarteActionCoach({
    super.key,
    required this.titre,
    required this.description,
    required this.icone,
    required this.couleur,
    required this.onTap,
  });
  final String titre;
  final String description;
  final IconData icone;
  final Color couleur;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return CarteSection(
      onTap: onTap,
      padding: const EdgeInsets.all(EspacementsApplication.moyen),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: couleur.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(icone, size: 28, color: couleur),
          ),
          const SizedBox(width: EspacementsApplication.moyen),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(titre, style: theme.textTheme.titleMedium),
                const SizedBox(height: 2),
                Text(
                  description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: EspacementsApplication.petit),
          Icon(Icons.chevron_right_rounded, color: theme.colorScheme.outline),
        ],
      ),
    );
  }
}
