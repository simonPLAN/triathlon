import 'package:flutter_test/flutter_test.dart';
import 'package:triathlon/application/use_cases/equipe/gerer_equipes.dart';
import 'package:triathlon/domain/entities/competition.dart';
import 'package:triathlon/domain/entities/equipe.dart';
import 'package:triathlon/domain/entities/mode_competition.dart';
import 'package:triathlon/domain/entities/statut_competition.dart';
import 'package:triathlon/domain/ports/equipe_repository.dart';

class _DepotEquipes implements EquipeRepository {
  final List<Equipe> equipes = [];
  String? derniereSuppression;

  @override
  Future<List<Equipe>> lister(String competitionId) async => equipes
      .where((equipe) => equipe.competitionId == competitionId)
      .toList(growable: false);

  @override
  Future<Equipe> enregistrer({
    required String competitionId,
    String? id,
    required String nom,
    required List<String> athleteIds,
  }) async {
    final equipe = Equipe(
      id: id ?? 'equipe-${equipes.length + 1}',
      competitionId: competitionId,
      nom: nom,
      athleteIds: athleteIds,
    );
    equipes
      ..removeWhere((existante) => existante.id == equipe.id)
      ..add(equipe);
    return equipe;
  }

  @override
  Future<void> supprimer(String id) async {
    derniereSuppression = id;
    equipes.removeWhere((equipe) => equipe.id == id);
  }
}

Competition _competition({
  ModeCompetition mode = ModeCompetition.equipe,
  StatutCompetition statut = StatutCompetition.brouillon,
  int? tailleEquipeMax,
}) => Competition(
  id: 'c1',
  nom: 'Triathlon du Mans',
  dateCompetition: DateTime(2026, 12, 20),
  coachId: 'coach-1',
  statut: statut,
  dateCreation: DateTime(2026, 12, 1),
  dateModification: DateTime(2026, 12, 1),
  demarrageAutomatiqueMancheSuivante: false,
  mode: mode,
  tailleEquipeMax: tailleEquipeMax,
);

void main() {
  test('crée une équipe nommée sans membre en double', () async {
    final depot = _DepotEquipes();
    final service = GererEquipes(depot);

    final equipe = await service.enregistrer(
      competition: _competition(),
      nom: '  Les Requins  ',
      athleteIds: const ['a1', 'a2', 'a1'],
    );

    expect(equipe.nom, 'Les Requins');
    expect(equipe.athleteIds, {'a1', 'a2'});
    expect(equipe.competitionId, 'c1');
    expect(equipe.nombreMembres, 2);
    expect(equipe.contient('a1'), isTrue);
  });

  test('modifie une équipe existante en conservant son identifiant', () async {
    final depot = _DepotEquipes();
    final service = GererEquipes(depot);
    final creee = await service.enregistrer(
      competition: _competition(),
      nom: 'Requins',
      athleteIds: const ['a1'],
    );

    final modifiee = await service.enregistrer(
      competition: _competition(),
      id: creee.id,
      nom: 'Gros Requins',
      athleteIds: const ['a1', 'a2'],
    );

    expect(modifiee.id, creee.id);
    expect(depot.equipes, hasLength(1));
    expect(depot.equipes.single.nom, 'Gros Requins');
  });

  test('refuse un nom invalide et une équipe vide', () {
    final service = GererEquipes(_DepotEquipes());

    expect(
      () => service.enregistrer(
        competition: _competition(),
        nom: 'A',
        athleteIds: const ['a1'],
      ),
      throwsArgumentError,
    );
    expect(
      () => service.enregistrer(
        competition: _competition(),
        nom: 'x' * 61,
        athleteIds: const ['a1'],
      ),
      throwsArgumentError,
    );
    expect(
      () => service.enregistrer(
        competition: _competition(),
        nom: 'Requins',
        athleteIds: const [],
      ),
      throwsArgumentError,
    );
  });

  test('applique la taille maximale de la compétition', () async {
    final service = GererEquipes(_DepotEquipes());
    final competition = _competition(tailleEquipeMax: 2);

    expect(
      () => service.enregistrer(
        competition: competition,
        nom: 'Trop grande',
        athleteIds: const ['a1', 'a2', 'a3'],
      ),
      throwsArgumentError,
    );
    final duo = await service.enregistrer(
      competition: competition,
      nom: 'Duo',
      athleteIds: const ['a1', 'a2'],
    );
    expect(duo.nombreMembres, 2);
  });

  test('refuse une compétition classique ou déjà démarrée', () {
    final service = GererEquipes(_DepotEquipes());

    expect(
      () => service.enregistrer(
        competition: _competition(mode: ModeCompetition.classique),
        nom: 'Requins',
        athleteIds: const ['a1'],
      ),
      throwsStateError,
    );
    for (final statut in [
      StatutCompetition.enCours,
      StatutCompetition.terminee,
      StatutCompetition.annulee,
    ]) {
      expect(
        () => service.enregistrer(
          competition: _competition(statut: statut),
          nom: 'Requins',
          athleteIds: const ['a1'],
        ),
        throwsStateError,
        reason: '$statut',
      );
    }
  });

  test('accepte une compétition ouverte', () async {
    final service = GererEquipes(_DepotEquipes());

    final equipe = await service.enregistrer(
      competition: _competition(statut: StatutCompetition.ouverte),
      nom: 'Requins',
      athleteIds: const ['a1'],
    );

    expect(equipe.nom, 'Requins');
  });

  test(
    'liste les équipes d’une compétition et refuse un identifiant vide',
    () async {
      final depot = _DepotEquipes();
      final service = GererEquipes(depot);
      await service.enregistrer(
        competition: _competition(),
        nom: 'Requins',
        athleteIds: const ['a1'],
      );

      expect(await service.lister('c1'), hasLength(1));
      expect(await service.lister('autre'), isEmpty);
      expect(() => service.lister('  '), throwsArgumentError);
    },
  );

  test('supprime une équipe tant que la compétition n’a pas démarré', () async {
    final depot = _DepotEquipes();
    final service = GererEquipes(depot);
    final equipe = await service.enregistrer(
      competition: _competition(),
      nom: 'Requins',
      athleteIds: const ['a1'],
    );

    expect(
      () => service.supprimer(
        competition: _competition(statut: StatutCompetition.enCours),
        equipeId: equipe.id,
      ),
      throwsStateError,
    );
    expect(
      () => service.supprimer(competition: _competition(), equipeId: ' '),
      throwsArgumentError,
    );
    await service.supprimer(competition: _competition(), equipeId: equipe.id);
    expect(depot.derniereSuppression, equipe.id);
    expect(depot.equipes, isEmpty);
  });
}
