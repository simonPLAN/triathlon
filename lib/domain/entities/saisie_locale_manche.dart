/// Arrivée saisie sur l'appareil, pas encore confirmée par le serveur.
class ArriveeEnAttente {
  const ArriveeEnAttente({
    required this.participantId,
    required this.nom,
    required this.estEquipe,
    required this.heureArrivee,
  });

  final String participantId;
  final String nom;
  final bool estEquipe;
  final DateTime heureArrivee;

  Map<String, Object> versJson() => {
    'participant_id': participantId,
    'nom': nom,
    'est_equipe': estEquipe,
    'heure_arrivee': heureArrivee.toUtc().toIso8601String(),
  };

  static ArriveeEnAttente depuisJson(Map<String, dynamic> json) =>
      ArriveeEnAttente(
        participantId: json['participant_id'] as String,
        nom: json['nom'] as String,
        estEquipe: json['est_equipe'] as bool,
        heureArrivee: DateTime.parse(json['heure_arrivee'] as String).toLocal(),
      );
}

/// Saisie d'une manche gardée sur l'appareil : temps topés à attribuer et
/// arrivées en attente d'envoi, dans l'ordre.
class SaisieLocaleManche {
  SaisieLocaleManche({
    Iterable<DateTime> tops = const [],
    Iterable<ArriveeEnAttente> enAttente = const [],
  }) : tops = List.unmodifiable(tops),
       enAttente = List.unmodifiable(enAttente);

  final List<DateTime> tops;
  final List<ArriveeEnAttente> enAttente;

  bool get estVide => tops.isEmpty && enAttente.isEmpty;
}
