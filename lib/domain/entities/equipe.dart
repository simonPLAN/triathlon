/// Équipe nommée d'une compétition en mode équipe.
///
/// Ses membres sont des athlètes inscrits à la même compétition ; un athlète
/// ne peut appartenir qu'à une seule équipe par compétition.
class Equipe {
  Equipe({
    required this.id,
    required this.competitionId,
    required this.nom,
    required Iterable<String> athleteIds,
  }) : athleteIds = Set.unmodifiable(athleteIds);

  final String id;
  final String competitionId;
  final String nom;
  final Set<String> athleteIds;

  int get nombreMembres => athleteIds.length;

  bool contient(String athleteId) => athleteIds.contains(athleteId);
}
