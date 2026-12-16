import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:triathlon/domain/entities/saisie_locale_manche.dart';
import 'package:triathlon/infrastructure/stockage/saisie_locale_shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('la saisie d’une manche survit à la fermeture de l’écran', () async {
    const stockage = SaisieLocaleSharedPreferences();
    final top = DateTime(2026, 12, 17, 10, 2, 14, 300);
    final arrivee = ArriveeEnAttente(
      participantId: 'a1',
      nom: 'Léa',
      estEquipe: false,
      heureArrivee: DateTime(2026, 12, 17, 10, 2, 10),
    );

    await stockage.ecrire(
      'm1',
      SaisieLocaleManche(tops: [top], enAttente: [arrivee]),
    );
    final relue = await stockage.lire('m1');

    expect(relue.tops, [top]);
    expect(relue.enAttente.single.participantId, 'a1');
    expect(relue.enAttente.single.nom, 'Léa');
    expect(relue.enAttente.single.heureArrivee, arrivee.heureArrivee);
    expect((await stockage.lire('m2')).estVide, isTrue);
  });

  test('une saisie vide efface la manche', () async {
    const stockage = SaisieLocaleSharedPreferences();
    await stockage.ecrire('m1', SaisieLocaleManche(tops: [DateTime(2026)]));
    await stockage.ecrire('m1', SaisieLocaleManche());
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getKeys(), isEmpty);
  });
}
