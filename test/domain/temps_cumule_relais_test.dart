import 'package:flutter_test/flutter_test.dart';
import 'package:triathlon/domain/entities/mode_classement_epreuve.dart';
import 'package:triathlon/domain/entities/passage_relais.dart';
import 'package:triathlon/domain/entities/resultat_publie.dart';
import 'package:triathlon/domain/services/calcul_classement_temps_cumule.dart';
import 'package:triathlon/domain/services/temps_relais.dart';

ResultatPublie _resultat(
  String athlete,
  String manche,
  int? temps, {
  String statut = 'arrive',
}) => ResultatPublie(
  athleteId: athlete,
  nomAthlete: athlete,
  epreuveId: 'e',
  nomEpreuve: 'Natation',
  mancheId: manche,
  numeroManche: manche == 'm1' ? 1 : 2,
  position: null,
  points: 0,
  statut: statut,
  tempsMillisecondes: temps,
);

void main() {
  group('ModeClassementEpreuve', () {
    test('absent : aux points', () {
      expect(
        ModeClassementEpreuve.depuisValeurBase(null),
        ModeClassementEpreuve.points,
      );
      expect(
        ModeClassementEpreuve.depuisValeurBase('temps_cumule'),
        ModeClassementEpreuve.tempsCumule,
      );
      expect(
        () => ModeClassementEpreuve.depuisValeurBase('autre'),
        throwsFormatException,
      );
    });
  });

  group('CalculClassementTempsCumule', () {
    const calcul = CalculClassementTempsCumule();

    test('classe au plus petit temps total', () {
      final classement = calcul.calculer([
        _resultat('Alice', 'm1', 60000),
        _resultat('Alice', 'm2', 62000),
        _resultat('Bob', 'm1', 58000),
        _resultat('Bob', 'm2', 61000),
      ]);
      expect(classement.map((l) => l.nom), ['Bob', 'Alice']);
      expect(classement.first.tempsTotalMillisecondes, 119000);
      expect(classement.first.rang, 1);
      expect(classement.first.complet, isTrue);
    });

    test('ceux qui n’ont pas tout fini passent après, même plus rapides', () {
      final classement = calcul.calculer([
        _resultat('Alice', 'm1', 60000),
        _resultat('Alice', 'm2', 70000),
        _resultat('Bob', 'm1', 50000),
        _resultat('Bob', 'm2', null, statut: 'hors_delai'),
        _resultat('Chloé', 'm1', 55000),
        _resultat('Chloé', 'm2', null, statut: 'abandon'),
      ]);
      expect(classement.map((l) => l.nom), ['Alice', 'Bob', 'Chloé']);
      expect(classement[1].complet, isFalse);
      expect(classement[1].manchesTerminees, 1);
      expect(classement[1].manchesCourues, 2);
      expect(classement[1].tempsTotalMillisecondes, 50000);
    });

    test('égalité parfaite : même rang', () {
      final classement = calcul.calculer([
        _resultat('Alice', 'm1', 60000),
        _resultat('Bob', 'm1', 60000),
        _resultat('Chloé', 'm1', 61000),
      ]);
      expect(classement.map((l) => l.rang), [1, 1, 3]);
    });
  });

  test('TempsRelais : chaque relais part du passage précédent', () {
    final depart = DateTime(2026, 12, 16, 10);
    PassageRelais passage(String athlete, int numero, int secondes) =>
        PassageRelais(
          mancheId: 'm',
          equipeId: 'e',
          athleteId: athlete,
          numeroRelais: numero,
          heurePassage: depart.add(Duration(seconds: secondes)),
        );
    final temps = TempsRelais.parRelayeur(
      heureDepart: depart,
      passagesEquipe: [passage('b', 2, 130), passage('a', 1, 62)],
    );
    expect(temps['a'], const Duration(seconds: 62));
    expect(temps['b'], const Duration(seconds: 68));
  });
}
