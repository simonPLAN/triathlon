import '../entities/saisie_locale_manche.dart';

/// Stockage sur l'appareil de la saisie en cours d'une manche, pour ne rien
/// perdre si l'écran se ferme ou si le réseau coupe.
abstract interface class SaisieLocaleRepository {
  Future<SaisieLocaleManche> lire(String mancheId);
  Future<void> ecrire(String mancheId, SaisieLocaleManche saisie);
}
