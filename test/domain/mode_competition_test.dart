import 'package:flutter_test/flutter_test.dart';
import 'package:triathlon/domain/entities/mode_competition.dart';
import 'package:triathlon/domain/services/validation_mode_competition.dart';

void main() {
  group('ModeCompetition', () {
    test('convertit les valeurs de la base', () {
      expect(
        ModeCompetition.depuisValeurBase('classique'),
        ModeCompetition.classique,
      );
      expect(
        ModeCompetition.depuisValeurBase('equipe'),
        ModeCompetition.equipe,
      );
      expect(ModeCompetition.classique.valeurBase, 'classique');
      expect(ModeCompetition.equipe.valeurBase, 'equipe');
    });

    test('une valeur absente correspond au mode classique historique', () {
      expect(ModeCompetition.depuisValeurBase(null), ModeCompetition.classique);
    });

    test('refuse un mode inconnu', () {
      expect(
        () => ModeCompetition.depuisValeurBase('backyard'),
        throwsFormatException,
      );
    });
  });

  group('ValidationModeCompetition', () {
    test('conserve une taille valide en mode équipe', () {
      expect(
        ValidationModeCompetition.normaliserTailleEquipe(
          mode: ModeCompetition.equipe,
          tailleEquipeMax: 3,
        ),
        3,
      );
      expect(
        ValidationModeCompetition.normaliserTailleEquipe(
          mode: ModeCompetition.equipe,
        ),
        isNull,
      );
    });

    test('ignore la taille hors mode équipe', () {
      expect(
        ValidationModeCompetition.normaliserTailleEquipe(
          mode: ModeCompetition.classique,
          tailleEquipeMax: 5,
        ),
        isNull,
      );
    });

    test('refuse une taille hors bornes', () {
      for (final taille in [0, 1, 21, -3]) {
        expect(
          () => ValidationModeCompetition.normaliserTailleEquipe(
            mode: ModeCompetition.equipe,
            tailleEquipeMax: taille,
          ),
          throwsArgumentError,
          reason: 'taille $taille',
        );
      }
    });
  });
}
