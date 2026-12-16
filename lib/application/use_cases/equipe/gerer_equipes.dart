import '../../../domain/entities/competition.dart';
import '../../../domain/entities/equipe.dart';
import '../../../domain/ports/equipe_repository.dart';

/// Création, modification et suppression des équipes d'une compétition.
///
/// Les règles sont revérifiées côté base (fonctions `enregistrer_equipe` et
/// `supprimer_equipe`) : ici elles évitent un aller-retour inutile et donnent
/// des messages clairs.
class GererEquipes {
  const GererEquipes(this._repository);

  static const int longueurNomMinimale = 2;
  static const int longueurNomMaximale = 60;

  final EquipeRepository _repository;

  Future<List<Equipe>> lister(String competitionId) {
    if (competitionId.trim().isEmpty) {
      throw ArgumentError('La compétition est introuvable.');
    }
    return _repository.lister(competitionId);
  }

  /// Crée l'équipe (`id` nul) ou remplace son nom et ses membres.
  Future<Equipe> enregistrer({
    required Competition competition,
    String? id,
    required String nom,
    required List<String> athleteIds,
  }) {
    _verifierModifiable(competition);
    final nomNettoye = nom.trim();
    if (nomNettoye.length < longueurNomMinimale ||
        nomNettoye.length > longueurNomMaximale) {
      throw ArgumentError(
        'Le nom de l’équipe doit contenir entre $longueurNomMinimale '
        'et $longueurNomMaximale caractères.',
      );
    }
    final membres = athleteIds.toSet().toList(growable: false);
    if (membres.isEmpty) {
      throw ArgumentError('Sélectionne au moins un athlète.');
    }
    final tailleMax = competition.tailleEquipeMax;
    if (tailleMax != null && membres.length > tailleMax) {
      throw ArgumentError(
        'Une équipe ne peut pas dépasser $tailleMax athlètes.',
      );
    }
    return _repository.enregistrer(
      competitionId: competition.id,
      id: id,
      nom: nomNettoye,
      athleteIds: membres,
    );
  }

  Future<void> supprimer({
    required Competition competition,
    required String equipeId,
  }) {
    _verifierModifiable(competition);
    if (equipeId.trim().isEmpty) {
      throw ArgumentError('L’équipe est introuvable.');
    }
    return _repository.supprimer(equipeId);
  }

  void _verifierModifiable(Competition competition) {
    if (!competition.estParEquipes) {
      throw StateError('Cette compétition n’est pas en mode équipe.');
    }
    if (!competition.estBrouillon && !competition.estOuverte) {
      throw StateError(
        'Les équipes ne se modifient plus une fois la compétition démarrée.',
      );
    }
  }
}
