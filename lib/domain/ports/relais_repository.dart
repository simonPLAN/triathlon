import '../entities/passage_relais.dart';

abstract interface class RelaisRepository {
  Future<List<PassageRelais>> lister(String mancheId);

  /// Enregistre la fin du relais de [athleteId]. Au dernier relayeur de
  /// l'équipe, son arrivée est enregistrée dans la même opération.
  Future<SaisiePassageRelais> enregistrer({
    required String mancheId,
    required String athleteId,
    required DateTime heurePassage,
  });

  /// Annule le dernier passage d'une équipe encore en course.
  Future<void> annuler({required String mancheId, required String athleteId});
}
