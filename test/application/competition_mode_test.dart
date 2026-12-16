import 'package:flutter_test/flutter_test.dart';
import 'package:triathlon/application/use_cases/competition/creer_competition.dart';
import 'package:triathlon/application/use_cases/competition/modifier_competition.dart';
import 'package:triathlon/domain/entities/competition.dart';
import 'package:triathlon/domain/entities/fichier_affiche_epreuve.dart';
import 'package:triathlon/domain/entities/mode_competition.dart';
import 'package:triathlon/domain/entities/statut_competition.dart';
import 'package:triathlon/domain/ports/competition_repository.dart';

class _DepotCompetitions implements CompetitionRepository {
  Competition? derniere;

  @override
  Future<Competition> creer(Competition competition) async =>
      derniere = competition.copierAvec(id: 'c1');

  @override
  Future<Competition> modifier(Competition competition) async =>
      derniere = competition;

  @override
  Future<List<Competition>> obtenirToutes() async => const [];

  @override
  Future<Competition?> obtenirParId(String id) async => derniere;

  @override
  Future<List<Competition>> obtenirOuvertes() async => const [];

  @override
  Future<Competition> enregistrerImage(
    Competition competition,
    FichierAfficheEpreuve fichier,
  ) async => competition;

  @override
  Future<Competition> supprimerImage(Competition competition) async =>
      competition;

  @override
  Future<void> supprimer(String id) async {}
}

Competition _existante({
  ModeCompetition mode = ModeCompetition.classique,
  StatutCompetition statut = StatutCompetition.brouillon,
  int? tailleEquipeMax,
}) => Competition(
  id: 'c1',
  nom: 'Triathlon',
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
  group('CreerCompetition', () {
    Future<Competition> creer(
      _DepotCompetitions depot, {
      ModeCompetition? mode,
      int? tailleEquipeMax,
    }) => CreerCompetition(depot).executer(
      nom: 'Triathlon',
      dateCompetition: DateTime(2026, 12, 20),
      coachId: 'coach-1',
      demarrageAutomatiqueMancheSuivante: false,
      mode: mode ?? ModeCompetition.classique,
      tailleEquipeMax: tailleEquipeMax,
    );

    test('reste classique par défaut', () async {
      final competition = await creer(_DepotCompetitions());

      expect(competition.mode, ModeCompetition.classique);
      expect(competition.estParEquipes, isFalse);
      expect(competition.tailleEquipeMax, isNull);
    });

    test('crée une compétition par équipes avec une taille maximale', () async {
      final competition = await creer(
        _DepotCompetitions(),
        mode: ModeCompetition.equipe,
        tailleEquipeMax: 3,
      );

      expect(competition.mode, ModeCompetition.equipe);
      expect(competition.estParEquipes, isTrue);
      expect(competition.tailleEquipeMax, 3);
    });

    test('ignore la taille d’équipe hors mode équipe', () async {
      final competition = await creer(_DepotCompetitions(), tailleEquipeMax: 4);

      expect(competition.tailleEquipeMax, isNull);
    });

    test('refuse une taille d’équipe hors bornes', () {
      expect(
        () => creer(
          _DepotCompetitions(),
          mode: ModeCompetition.equipe,
          tailleEquipeMax: 1,
        ),
        throwsArgumentError,
      );
    });
  });

  group('ModifierCompetition', () {
    Future<Competition> modifier(
      Competition competition, {
      ModeCompetition? mode,
      int? tailleEquipeMax,
    }) => ModifierCompetition(_DepotCompetitions()).executer(
      competition: competition,
      nom: 'Triathlon',
      dateCompetition: DateTime(2026, 12, 20),
      demarrageAutomatiqueMancheSuivante: false,
      mode: mode,
      tailleEquipeMax: tailleEquipeMax,
    );

    test(
      'conserve le mode et la taille quand aucun mode n’est fourni',
      () async {
        final modifiee = await modifier(
          _existante(mode: ModeCompetition.equipe, tailleEquipeMax: 3),
        );

        expect(modifiee.mode, ModeCompetition.equipe);
        expect(modifiee.tailleEquipeMax, 3);
      },
    );

    test(
      'passe en mode équipe tant que la compétition est en brouillon',
      () async {
        final modifiee = await modifier(
          _existante(),
          mode: ModeCompetition.equipe,
          tailleEquipeMax: 2,
        );

        expect(modifiee.mode, ModeCompetition.equipe);
        expect(modifiee.tailleEquipeMax, 2);
      },
    );

    test('retire la limite quand le mode est fourni sans taille', () async {
      final modifiee = await modifier(
        _existante(mode: ModeCompetition.equipe, tailleEquipeMax: 3),
        mode: ModeCompetition.equipe,
      );

      expect(modifiee.tailleEquipeMax, isNull);
    });

    test('refuse de changer de mode une fois la compétition ouverte', () {
      expect(
        () => modifier(
          _existante(statut: StatutCompetition.ouverte),
          mode: ModeCompetition.equipe,
        ),
        throwsStateError,
      );
    });

    test(
      'autorise de modifier la taille sans changer de mode après ouverture',
      () async {
        final modifiee = await modifier(
          _existante(
            mode: ModeCompetition.equipe,
            statut: StatutCompetition.ouverte,
            tailleEquipeMax: 3,
          ),
          mode: ModeCompetition.equipe,
          tailleEquipeMax: 4,
        );

        expect(modifiee.tailleEquipeMax, 4);
      },
    );
  });
}
