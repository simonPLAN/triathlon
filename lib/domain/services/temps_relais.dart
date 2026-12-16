import '../entities/passage_relais.dart';

/// Temps de chaque relais d'une équipe : du départ de la manche (premier
/// relais) ou du passage précédent jusqu'au passage du relayeur.
abstract final class TempsRelais {
  static Map<String, Duration> parRelayeur({
    required DateTime heureDepart,
    required Iterable<PassageRelais> passagesEquipe,
  }) {
    final passages = passagesEquipe.toList()
      ..sort((a, b) => a.numeroRelais.compareTo(b.numeroRelais));
    final temps = <String, Duration>{};
    var precedent = heureDepart;
    for (final passage in passages) {
      temps[passage.athleteId] = passage.heurePassage.difference(precedent);
      precedent = passage.heurePassage;
    }
    return temps;
  }
}
