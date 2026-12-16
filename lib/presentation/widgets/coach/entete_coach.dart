import 'package:flutter/material.dart';

import '../../../domain/entities/profil_utilisateur.dart';
import '../../theme/couleurs_application.dart';

/// Bandeau d'accueil du coach : compact, avec le prénom et l'identité du club.
class EnteteCoach extends StatelessWidget {
  const EnteteCoach({super.key, required this.profil});
  final ProfilUtilisateur profil;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final prenom = profil.prenom.trim();
    final initiale = prenom.isEmpty ? '?' : prenom.substring(0, 1);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [CouleursApplication.primaire, Color(0xFF1F5AA6)],
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
        child: Row(
          children: [
            Container(
              width: 56,
              height: 56,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: CouleursApplication.secondaire,
                shape: BoxShape.circle,
              ),
              child: Text(
                initiale.toUpperCase(),
                style: theme.textTheme.titleLarge?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'LE MANS TRIATHLON',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: Colors.white70,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    prenom.isEmpty ? 'Bonjour' : 'Bonjour $prenom',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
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
