import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:triathlon/domain/entities/mode_classement_epreuve.dart';
import 'package:triathlon/presentation/widgets/epreuve/formulaire_epreuve.dart';

Future<DonneesFormulaireEpreuve?> _remplir(
  WidgetTester tester, {
  required bool relaisDisponible,
  required Future<void> Function() actions,
}) async {
  DonneesFormulaireEpreuve? recues;
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: FormulaireEpreuve(
            nomInitial: 'Natation',
            distanceInitiale: 100,
            nombreManchesInitial: 2,
            relaisDisponible: relaisDisponible,
            onValider: (donnees) async => recues = donnees,
          ),
        ),
      ),
    ),
  );
  await actions();
  await tester.ensureVisible(find.text('Créer l’épreuve'));
  await tester.tap(find.text('Créer l’épreuve'));
  await tester.pumpAndSettle();
  return recues;
}

void main() {
  testWidgets(
    'classement au temps cumulé et relais en compétition par équipes',
    (tester) async {
      final donnees = await _remplir(
        tester,
        relaisDisponible: true,
        actions: () async {
          await tester.tap(find.text('Au temps cumulé'));
          await tester.pumpAndSettle();
          await tester.ensureVisible(
            find.byKey(const Key('interrupteur-relais')),
          );
          await tester.tap(find.byKey(const Key('interrupteur-relais')));
          await tester.pumpAndSettle();
        },
      );
      expect(donnees?.modeClassement, ModeClassementEpreuve.tempsCumule);
      expect(donnees?.relais, isTrue);
    },
  );

  testWidgets('pas de relais hors compétition par équipes', (tester) async {
    final donnees = await _remplir(
      tester,
      relaisDisponible: false,
      actions: () async {
        expect(find.byKey(const Key('interrupteur-relais')), findsNothing);
      },
    );
    expect(donnees?.modeClassement, ModeClassementEpreuve.points);
    expect(donnees?.relais, isFalse);
  });
}
