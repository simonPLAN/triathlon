import '../../../domain/entities/saisie_locale_manche.dart';
import '../../../domain/ports/saisie_locale_repository.dart';

class GererSaisieLocale {
  const GererSaisieLocale(this._repository);

  final SaisieLocaleRepository _repository;

  Future<SaisieLocaleManche> lire(String mancheId) =>
      _repository.lire(mancheId);

  Future<void> ecrire(String mancheId, SaisieLocaleManche saisie) =>
      _repository.ecrire(mancheId, saisie);
}
