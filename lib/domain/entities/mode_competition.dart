/// Façon dont une compétition est organisée.
enum ModeCompetition {
  classique(
    valeurBase: 'classique',
    libelle: 'Classique',
    description: 'Chaque athlète court pour lui-même, manche après manche.',
  ),
  equipe(
    valeurBase: 'equipe',
    libelle: 'Par équipes',
    description: 'Les athlètes sont regroupés en équipes nommées.',
  );

  const ModeCompetition({
    required this.valeurBase,
    required this.libelle,
    required this.description,
  });

  /// Valeur stockée dans la colonne `competitions.mode_competition`.
  final String valeurBase;
  final String libelle;
  final String description;

  /// Une valeur absente correspond aux compétitions créées avant les modes.
  static ModeCompetition depuisValeurBase(String? valeur) {
    if (valeur == null) return ModeCompetition.classique;
    for (final mode in ModeCompetition.values) {
      if (mode.valeurBase == valeur) return mode;
    }
    throw FormatException('Mode de compétition inconnu : $valeur');
  }
}
