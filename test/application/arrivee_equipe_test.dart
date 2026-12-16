import 'package:flutter_test/flutter_test.dart';
import 'package:triathlon/application/use_cases/manche/configurer_manche.dart';
import 'package:triathlon/application/use_cases/resultat/enregistrer_arrivee.dart';
import 'package:triathlon/domain/entities/athlete.dart';
import 'package:triathlon/domain/entities/manche.dart';
import 'package:triathlon/domain/entities/resultat.dart';
import 'package:triathlon/domain/entities/statut_manche.dart';
import 'package:triathlon/domain/entities/statut_resultat.dart';
import 'package:triathlon/domain/ports/configuration_manche_repository.dart';
import 'package:triathlon/domain/ports/resultat_repository.dart';
import 'package:triathlon/domain/services/calcul_points.dart';

class _Resultats implements ResultatRepository {
  final List<Resultat> enregistres = [];

  @override
  Future<List<Resultat>> obtenirParManche(String mancheId) async =>
      List.of(enregistres);

  @override
  Future<Resultat?> obtenirParAthleteEtManche({
    required String mancheId,
    required String athleteId,
  }) async {
    for (final resultat in enregistres) {
      if (resultat.athlete.id == athleteId) return resultat;
    }
    return null;
  }

  @override
  Future<Resultat> enregistrer(Resultat resultat) async {
    final stocke = resultat.copierAvec(id: 'r${enregistres.length + 1}');
    enregistres.add(stocke);
    return stocke;
  }

  @override
  Future<Resultat> modifier(Resultat resultat) async => resultat;

  @override
  Future<List<Resultat>> enregistrerPlusieurs(List<Resultat> resultats) async =>
      resultats;

  @override
  Future<void> supprimer(String resultatId) async {}
}

class _Configuration implements ConfigurationMancheRepository {
  bool? parEquipes;

  @override
  Future<Manche> configurer({
    required String mancheId,
    required List<String> athleteIds,
    required int dureeLimiteSecondes,
    bool parEquipes = false,
  }) async {
    this.parEquipes = parEquipes;
    return _manche().copierAvec(
      participantsDefinis: true,
      participantsAthleteIds: athleteIds,
      participantsParEquipes: parEquipes,
      dureeLimiteSecondes: dureeLimiteSecondes,
    );
  }
}

Manche _manche({
  StatutManche statut = StatutManche.aVenir,
  List<String> participants = const [],
  bool parEquipes = false,
}) => Manche(
  id: 'm1',
  epreuveId: 'e1',
  numero: 1,
  statut: statut,
  resultatsPublies: false,
  heureDepart: statut == StatutManche.enCours
      ? DateTime.now().subtract(const Duration(minutes: 5))
      : null,
  participantsDefinis: participants.isNotEmpty,
  participantsAthleteIds: participants,
  participantsParEquipes: parEquipes,
  dateCreation: DateTime(2026),
  dateModification: DateTime(2026),
);

void main() {
  const requins = Athlete.equipe(id: 'eq1', nomEquipe: 'Les Requins');
  const dauphins = Athlete.equipe(id: 'eq2', nomEquipe: 'Les Dauphins');

  test('une équipe est un participant unique portant son nom', () {
    expect(requins.estEquipe, isTrue);
    expect(requins.nomComplet, 'Les Requins');
    expect(const Athlete(id: 'a', pseudo: 'Léa').estEquipe, isFalse);
  });

  test('la manche mémorise que ses participants sont des équipes', () {
    final manche = _manche(participants: ['eq1', 'eq2'], parEquipes: true);
    expect(manche.participantsParEquipes, isTrue);
    expect(manche.contientParticipant('eq1'), isTrue);
    expect(manche.contientParticipant('athlete-3'), isFalse);
    final copie = manche.copierAvec(dureeLimiteSecondes: 90);
    expect(copie.participantsParEquipes, isTrue);
  });

  test(
    'une arrivée par équipe donne place et points à toute l’équipe',
    () async {
      final depot = _Resultats();
      final service = EnregistrerArrivee(depot, const CalculPoints());
      final manche = _manche(
        statut: StatutManche.enCours,
        participants: ['eq1', 'eq2'],
        parEquipes: true,
      );

      final premier = await service.executer(manche: manche, athlete: dauphins);
      final second = await service.executer(manche: manche, athlete: requins);

      expect((premier.position, premier.points), (1, 5));
      expect((second.position, second.points), (2, 4));
      expect(premier.athlete.estEquipe, isTrue);
      expect(premier.statut, StatutResultat.arrive);
      expect(
        () => service.executer(manche: manche, athlete: dauphins),
        throwsStateError,
      );
    },
  );

  test('une équipe non affectée ne peut pas arriver', () {
    final service = EnregistrerArrivee(_Resultats(), const CalculPoints());
    final manche = _manche(
      statut: StatutManche.enCours,
      participants: ['eq1'],
      parEquipes: true,
    );
    expect(
      () => service.executer(manche: manche, athlete: dauphins),
      throwsStateError,
    );
  });

  test('la configuration transmet le mode équipe au dépôt', () async {
    final depot = _Configuration();
    final configuree = await ConfigurerManche(depot).executer(
      manche: _manche(),
      athleteIds: ['eq2', 'eq1'],
      dureeLimiteSecondes: 60,
      parEquipes: true,
    );
    expect(depot.parEquipes, isTrue);
    expect(configuree.participantsParEquipes, isTrue);
    expect(configuree.participantsAthleteIds, ['eq2', 'eq1']);
    expect(
      () => ConfigurerManche(depot).executer(
        manche: _manche(),
        athleteIds: ['eq1', 'eq1'],
        dureeLimiteSecondes: 60,
        parEquipes: true,
      ),
      throwsArgumentError,
    );
  });
}
