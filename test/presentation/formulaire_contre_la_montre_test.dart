import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:triathlon/domain/entities/mode_chrono_epreuve.dart';
import 'package:triathlon/presentation/formatters/duree_manche.dart';
import 'package:triathlon/presentation/widgets/epreuve/formulaire_epreuve.dart';

void main() {
  group('DureeManche', () {
    test('formate en m:ss', () {
      expect(DureeManche.formater(120), '2:00');
      expect(DureeManche.formater(115), '1:55');
      expect(DureeManche.formater(5), '0:05');
    });

    test('analyse m:ss ou des secondes', () {
      expect(DureeManche.analyser('1:55'), 115);
      expect(DureeManche.analyser("1'55"), 115);
      expect(DureeManche.analyser('90'), 90);
      expect(DureeManche.analyser('1:75'), isNull);
      expect(DureeManche.analyser('abc'), isNull);
      expect(DureeManche.analyser(''), isNull);
    });
  });

  testWidgets('le formulaire produit les temps contre la montre', (
    tester,
  ) async {
    DonneesFormulaireEpreuve? recues;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: FormulaireEpreuve(
              nomInitial: 'Natation',
              distanceInitiale: 100,
              nombreManchesInitial: 3,
              onValider: (donnees) async => recues = donnees,
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Contre la montre'));
    await tester.pumpAndSettle();
    expect(find.text('Manche 3'), findsOneWidget);

    // Remplissage rapide avec les valeurs proposées : 2:00, −5 s.
    await tester.ensureVisible(find.text('Remplir'));
    await tester.tap(find.text('Remplir'));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Créer l’épreuve'));
    await tester.tap(find.text('Créer l’épreuve'));
    await tester.pumpAndSettle();

    expect(recues, isNotNull);
    expect(recues!.modeChrono, ModeChronoEpreuve.contreLaMontre);
    expect(recues!.tempsManchesSecondes, [120, 115, 110]);
    expect(recues!.dureeLimiteSecondes, 120);
    expect(recues!.eliminationHorsTemps, isTrue);
  });

  testWidgets('un champ de temps ajouté reprend le dernier temps', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: FormulaireEpreuve(
              nombreManchesInitial: 2,
              modeChronoInitial: ModeChronoEpreuve.contreLaMontre,
              tempsManchesInitiaux: const [120, 110],
              onValider: (_) async {},
            ),
          ),
        ),
      ),
    );

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nombre de manches'),
      '3',
    );
    await tester.pumpAndSettle();

    final champ = tester.widget<TextFormField>(
      find.widgetWithText(TextFormField, 'Manche 3'),
    );
    expect(champ.controller!.text, '1:50');
  });
}
