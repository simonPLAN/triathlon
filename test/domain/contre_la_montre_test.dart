import 'package:flutter_test/flutter_test.dart';
import 'package:triathlon/domain/entities/athlete.dart';
import 'package:triathlon/domain/entities/epreuve.dart';
import 'package:triathlon/domain/entities/manche.dart';
import 'package:triathlon/domain/entities/mode_chrono_epreuve.dart';
import 'package:triathlon/domain/entities/resultat.dart';
import 'package:triathlon/domain/entities/statut_manche.dart';
import 'package:triathlon/domain/entities/statut_resultat.dart';
import 'package:triathlon/domain/entities/type_discipline.dart';
import 'package:triathlon/domain/services/elimination_contre_la_montre.dart';
import 'package:triathlon/domain/services/validation_epreuve.dart';

final _date = DateTime(2026, 12, 16, 10);

Epreuve _epreuve({
  ModeChronoEpreuve mode = ModeChronoEpreuve.contreLaMontre,
  List<int> temps = const [120, 115, 110],
  int nombreManches = 3,
  int? dureeLimite,
  bool elimination = false,
}) {
  return Epreuve(
    id: 'e',
    competitionId: 'c',
    discipline: TypeDiscipline.natation,
    nom: 'Natation',
    distanceMetres: 100,
    nombreManches: nombreManches,
    ordre: 1,
    dureeLimiteSecondes: dureeLimite ?? (temps.isEmpty ? 60 : temps.first),
    dateCreation: _date,
    dateModification: _date,
    modeChrono: mode,
    tempsManchesSecondes: temps,
    eliminationHorsTemps: elimination,
  );
}

Manche _manche() => Manche(
  id: 'm',
  epreuveId: 'e',
  numero: 1,
  statut: StatutManche.aVenir,
  resultatsPublies: false,
  dateCreation: _date,
  dateModification: _date,
);

Resultat _resultat(String athleteId, StatutResultat statut) => Resultat(
  id: 'r-$athleteId',
  mancheId: 'm',
  athlete: Athlete.equipe(id: athleteId, nomEquipe: athleteId),
  points: 0,
  statut: statut,
  dateCreation: _date,
  dateModification: _date,
);

void main() {
  group('ModeChronoEpreuve', () {
    test('convertit les valeurs de la base', () {
      expect(
        ModeChronoEpreuve.depuisValeurBase('contre_la_montre'),
        ModeChronoEpreuve.contreLaMontre,
      );
      expect(
        ModeChronoEpreuve.depuisValeurBase(null),
        ModeChronoEpreuve.delaiApresPremier,
      );
      expect(
        () => ModeChronoEpreuve.depuisValeurBase('inconnu'),
        throwsFormatException,
      );
    });
  });

  group('Epreuve.dureePourManche', () {
    test('donne le temps propre à chaque manche', () {
      final epreuve = _epreuve();
      expect(epreuve.dureePourManche(1), 120);
      expect(epreuve.dureePourManche(2), 115);
      expect(epreuve.dureePourManche(3), 110);
    });

    test('garde le dernier temps au-delà de la liste', () {
      expect(_epreuve().dureePourManche(5), 110);
    });

    test('utilise le délai de l’épreuve hors contre la montre', () {
      final epreuve = _epreuve(
        mode: ModeChronoEpreuve.delaiApresPremier,
        temps: const [],
        dureeLimite: 45,
      );
      expect(epreuve.dureePourManche(2), 45);
    });
  });

  group('ValidationEpreuve contre la montre', () {
    test('accepte une liste complète et cohérente', () {
      expect(() => ValidationEpreuve.verifier(_epreuve()), returnsNormally);
    });

    test('exige un temps par manche', () {
      expect(
        () => ValidationEpreuve.verifier(_epreuve(temps: const [120, 115])),
        throwsArgumentError,
      );
    });

    test('refuse un temps nul ou supérieur à 24 h', () {
      expect(
        () => ValidationEpreuve.verifier(_epreuve(temps: const [120, 0, 110])),
        throwsArgumentError,
      );
      expect(
        () => ValidationEpreuve.verifier(
          _epreuve(temps: const [120, 86401, 110]),
        ),
        throwsArgumentError,
      );
    });

    test('refuse l’élimination hors contre la montre', () {
      expect(
        () => ValidationEpreuve.verifier(
          _epreuve(
            mode: ModeChronoEpreuve.delaiApresPremier,
            temps: const [],
            elimination: true,
          ),
        ),
        throwsArgumentError,
      );
    });
  });

  group('Manche contre la montre', () {
    test('le départ fixe la fin du délai', () {
      final depart = DateTime(2026, 12, 16, 10, 0, 0);
      final manche = _manche().demarrer(
        heure: depart,
        dureeContreLaMontreSecondes: 115,
      );
      expect(manche.heureFinDelai, depart.add(const Duration(seconds: 115)));
    });

    test('sans contre la montre, le départ ne fixe pas de délai', () {
      final manche = _manche().demarrer(heure: _date);
      expect(manche.heureFinDelai, isNull);
    });

    test('la première arrivée ne repousse pas la fin du délai', () {
      final depart = DateTime(2026, 12, 16, 10, 0, 0);
      final demarree = _manche().demarrer(
        heure: depart,
        dureeContreLaMontreSecondes: 120,
      );
      final apres = demarree.enregistrerPremiereArrivee(
        heureArrivee: depart.add(const Duration(seconds: 90)),
        dureeLimiteSecondes: 120,
      );
      expect(apres.heureFinDelai, depart.add(const Duration(seconds: 120)));
    });
  });

  group('EliminationContreLaMontre', () {
    test('élimine les hors délai, abandons et disqualifiés', () {
      final elimines = EliminationContreLaMontre.participantsElimines([
        _resultat('a', StatutResultat.arrive),
        _resultat('b', StatutResultat.horsDelai),
        _resultat('c', StatutResultat.abandon),
        _resultat('d', StatutResultat.disqualifie),
      ]);
      expect(elimines, {'b', 'c', 'd'});
    });
  });
}
