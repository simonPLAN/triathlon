import '../entities/resultat.dart';
import '../entities/statut_resultat.dart';

/// Contre la montre avec élimination : un participant qui n'a pas terminé une
/// manche dans le temps (hors délai, abandon, disqualification) ne court plus
/// les manches suivantes de l'épreuve.
abstract final class EliminationContreLaMontre {
  static const statutsEliminatoires = {
    StatutResultat.horsDelai,
    StatutResultat.abandon,
    StatutResultat.disqualifie,
  };

  /// Identifiants des participants (athlètes ou équipes) éliminés d'après les
  /// résultats des manches précédentes de l'épreuve.
  static Set<String> participantsElimines(Iterable<Resultat> resultats) {
    return {
      for (final resultat in resultats)
        if (statutsEliminatoires.contains(resultat.statut)) resultat.athlete.id,
    };
  }
}
