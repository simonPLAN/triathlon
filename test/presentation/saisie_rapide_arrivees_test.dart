import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:triathlon/presentation/widgets/manche/saisie_rapide_arrivees.dart';

void main() {
  testWidgets('top, suppression d’un top et saisie au dossard', (tester) async {
    final depart = DateTime(2026, 12, 17, 10);
    final tops = <DateTime>[depart.add(const Duration(seconds: 65))];
    var nombreTops = 0;
    int? supprime;
    final dossards = <int>[];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SaisieRapideArrivees(
            tops: tops,
            heureDepart: depart,
            topActif: true,
            attributionActive: true,
            dossardDisponible: true,
            onTop: () => nombreTops++,
            onSupprimerTop: (i) => supprime = i,
            onDossard: (n) async => dossards.add(n),
          ),
        ),
      ),
    );

    expect(find.textContaining('reçoit 01:05.000'), findsOneWidget);

    await tester.tap(find.byKey(const Key('bouton-top-arrivee')));
    expect(nombreTops, 1);

    await tester.tap(find.byTooltip('Supprimer ce top'));
    expect(supprime, 0);

    await tester.enterText(find.byKey(const Key('champ-dossard')), '42');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(dossards, [42]);
    expect(find.text('42'), findsNothing);
  });

  testWidgets('pas de champ dossard pour les équipes', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SaisieRapideArrivees(
            tops: const [],
            heureDepart: DateTime(2026),
            topActif: true,
            attributionActive: true,
            dossardDisponible: false,
            onTop: () {},
            onSupprimerTop: (_) {},
            onDossard: (_) async {},
          ),
        ),
      ),
    );
    expect(find.byKey(const Key('champ-dossard')), findsNothing);
  });
}
