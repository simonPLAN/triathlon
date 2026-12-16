import '../../../domain/entities/passage_relais.dart';
import '../../../domain/ports/relais_repository.dart';

/// Saisie des passages de relais d'une manche.
///
/// L'ordre des relayeurs se construit au fil de la saisie ; les règles
/// (équipe de la manche, délai, ordre des passages) sont vérifiées côté base
/// par `enregistrer_passage_relais`.
class GererRelais {
  const GererRelais(this._repository);

  final RelaisRepository _repository;

  Future<List<PassageRelais>> lister(String mancheId) {
    _verifier(mancheId);
    return _repository.lister(mancheId);
  }

  Future<SaisiePassageRelais> enregistrer({
    required String mancheId,
    required String athleteId,
    DateTime? heurePassage,
  }) {
    _verifier(mancheId, athleteId);
    return _repository.enregistrer(
      mancheId: mancheId,
      athleteId: athleteId,
      heurePassage: heurePassage ?? DateTime.now(),
    );
  }

  Future<void> annuler({required String mancheId, required String athleteId}) {
    _verifier(mancheId, athleteId);
    return _repository.annuler(mancheId: mancheId, athleteId: athleteId);
  }

  void _verifier(String mancheId, [String athleteId = '-']) {
    if (mancheId.trim().isEmpty || athleteId.trim().isEmpty) {
      throw ArgumentError('Le relais est introuvable.');
    }
  }
}
