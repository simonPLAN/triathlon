/// Fin du relais d'un membre d'équipe dans une manche de relais.
class PassageRelais {
  const PassageRelais({
    required this.mancheId,
    required this.equipeId,
    required this.athleteId,
    required this.numeroRelais,
    required this.heurePassage,
  });

  final String mancheId;
  final String equipeId;
  final String athleteId;

  /// Rang du relayeur dans son équipe : 1 pour le premier relais.
  final int numeroRelais;
  final DateTime heurePassage;
}

/// Réponse à la saisie d'un passage : l'équipe est arrivée si c'était son
/// dernier relayeur.
class SaisiePassageRelais {
  const SaisiePassageRelais({
    required this.passage,
    required this.nombreRelayeurs,
    required this.equipeTerminee,
  });

  final PassageRelais passage;
  final int nombreRelayeurs;
  final bool equipeTerminee;
}
