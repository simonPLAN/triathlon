import '../../../domain/entities/mode_chrono_epreuve.dart';
import '../../../domain/entities/mode_classement_epreuve.dart';

/// Lecture des colonnes de chrono d'une ligne `epreuves`.
///
/// Les colonnes absentes (lignes antérieures au contre la montre) donnent
/// le mode historique « délai après le premier ».
abstract final class ConversionChronoEpreuve {
  static const colonnes =
      'mode_chrono,temps_manches_secondes,elimination_hors_temps,'
      'mode_classement,relais';

  static ModeChronoEpreuve mode(Map<String, dynamic> ligne) =>
      ModeChronoEpreuve.depuisValeurBase(ligne['mode_chrono'] as String?);

  static List<int> temps(Map<String, dynamic> ligne) {
    final valeur = ligne['temps_manches_secondes'];
    if (valeur is! List) return const [];
    return List.unmodifiable(valeur.map((e) => (e as num).toInt()));
  }

  static bool elimination(Map<String, dynamic> ligne) =>
      ligne['elimination_hors_temps'] as bool? ?? false;

  static ModeClassementEpreuve classement(Map<String, dynamic> ligne) =>
      ModeClassementEpreuve.depuisValeurBase(
        ligne['mode_classement'] as String?,
      );

  static bool relais(Map<String, dynamic> ligne) =>
      ligne['relais'] as bool? ?? false;
}
