import '../../../domain/entities/manche.dart';
import '../../../domain/entities/resultat.dart';
import '../../../domain/ports/annulation_arrivee_repository.dart';

/// Annule la dernière arrivée d'une manche en cours (mauvais participant
/// touché). Renvoie l'heure d'arrivée, à réattribuer.
class AnnulerDerniereArrivee {
  const AnnulerDerniereArrivee(this._repository);

  final AnnulationArriveeRepository _repository;

  Future<DateTime> executer({
    required Manche manche,
    required Resultat resultat,
  }) {
    if (!manche.estEnCours) {
      throw StateError('Une arrivée ne s’annule que pendant la manche.');
    }
    if (!resultat.estArrive || resultat.mancheId != manche.id) {
      throw ArgumentError('Seule une arrivée de cette manche s’annule.');
    }
    return _repository.annulerDerniere(
      mancheId: manche.id,
      resultatId: resultat.id,
    );
  }
}
