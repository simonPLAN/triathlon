import '../entities/equipe.dart';

abstract interface class EquipeRepository {
  /// Équipes d'une compétition, avec leurs membres.
  Future<List<Equipe>> lister(String competitionId);

  /// Crée l'équipe (`id` nul) ou remplace son nom et ses membres.
  Future<Equipe> enregistrer({
    required String competitionId,
    String? id,
    required String nom,
    required List<String> athleteIds,
  });

  Future<void> supprimer(String id);
}
