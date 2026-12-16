/// Façon dont une épreuve désigne son vainqueur.
enum ModeClassementEpreuve {
  points(
    valeurBase: 'points',
    libelle: 'Aux points',
    description: 'Chaque manche rapporte des points selon la place.',
  ),
  tempsCumule(
    valeurBase: 'temps_cumule',
    libelle: 'Au temps cumulé',
    description:
        'Le plus petit temps total sur toutes les manches gagne ; '
        'ceux qui n’ont pas fini toutes les manches sont classés après.',
  );

  const ModeClassementEpreuve({
    required this.valeurBase,
    required this.libelle,
    required this.description,
  });

  /// Valeur stockée dans la colonne `epreuves.mode_classement`.
  final String valeurBase;
  final String libelle;
  final String description;

  /// Une valeur absente correspond aux épreuves créées avant ce réglage.
  static ModeClassementEpreuve depuisValeurBase(String? valeur) {
    if (valeur == null) return ModeClassementEpreuve.points;
    for (final mode in ModeClassementEpreuve.values) {
      if (mode.valeurBase == valeur) return mode;
    }
    throw FormatException('Mode de classement inconnu : $valeur');
  }
}
