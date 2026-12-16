import '../entities/mode_competition.dart';

class ValidationModeCompetition {
  const ValidationModeCompetition._();

  static const int tailleEquipeMinimale = 2;
  static const int tailleEquipeMaximale = 20;

  /// Retourne la taille maximale d'équipe à enregistrer.
  ///
  /// Elle n'a de sens qu'en mode équipe : dans les autres modes elle est
  /// ignorée. `null` signifie « sans limite ».
  static int? normaliserTailleEquipe({
    required ModeCompetition mode,
    int? tailleEquipeMax,
  }) {
    if (mode != ModeCompetition.equipe || tailleEquipeMax == null) return null;
    if (tailleEquipeMax < tailleEquipeMinimale ||
        tailleEquipeMax > tailleEquipeMaximale) {
      throw ArgumentError(
        'La taille maximale d’une équipe doit être comprise entre '
        '$tailleEquipeMinimale et $tailleEquipeMaximale.',
      );
    }
    return tailleEquipeMax;
  }
}
