/// Façon dont le temps limite d'une manche est décompté.
enum ModeChronoEpreuve {
  delaiApresPremier(
    valeurBase: 'delai_apres_premier',
    libelle: 'Délai après le premier',
    description:
        'Le compte à rebours démarre à la première arrivée ; '
        'les suivants ont ce délai pour arriver.',
  ),
  contreLaMontre(
    valeurBase: 'contre_la_montre',
    libelle: 'Contre la montre',
    description:
        'Chaque manche a son propre temps, décompté dès le départ '
        '(ex. 2:00, puis 1:55…).',
  );

  const ModeChronoEpreuve({
    required this.valeurBase,
    required this.libelle,
    required this.description,
  });

  /// Valeur stockée dans la colonne `epreuves.mode_chrono`.
  final String valeurBase;
  final String libelle;
  final String description;

  /// Une valeur absente correspond aux épreuves créées avant ce mode.
  static ModeChronoEpreuve depuisValeurBase(String? valeur) {
    if (valeur == null) return ModeChronoEpreuve.delaiApresPremier;
    for (final mode in ModeChronoEpreuve.values) {
      if (mode.valeurBase == valeur) return mode;
    }
    throw FormatException('Mode de chrono inconnu : $valeur');
  }
}
