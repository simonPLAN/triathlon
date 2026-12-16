abstract interface class AnnulationArriveeRepository {
  /// Supprime la dernière arrivée d'une manche en cours et renvoie son heure.
  Future<DateTime> annulerDerniere({
    required String mancheId,
    required String resultatId,
  });
}
