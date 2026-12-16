import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/entities/saisie_locale_manche.dart';
import '../../domain/ports/saisie_locale_repository.dart';

class SaisieLocaleSharedPreferences implements SaisieLocaleRepository {
  const SaisieLocaleSharedPreferences();

  static String _cle(String mancheId) => 'saisie_locale_manche_$mancheId';

  @override
  Future<SaisieLocaleManche> lire(String mancheId) async {
    final preferences = await SharedPreferences.getInstance();
    final texte = preferences.getString(_cle(mancheId));
    if (texte == null) return SaisieLocaleManche();
    try {
      final json = jsonDecode(texte) as Map<String, dynamic>;
      return SaisieLocaleManche(
        tops: [
          for (final top in json['tops'] as List? ?? const [])
            DateTime.parse(top as String).toLocal(),
        ],
        enAttente: [
          for (final arrivee in json['en_attente'] as List? ?? const [])
            ArriveeEnAttente.depuisJson(
              Map<String, dynamic>.from(arrivee as Map),
            ),
        ],
      );
    } on FormatException {
      return SaisieLocaleManche();
    }
  }

  @override
  Future<void> ecrire(String mancheId, SaisieLocaleManche saisie) async {
    final preferences = await SharedPreferences.getInstance();
    if (saisie.estVide) {
      await preferences.remove(_cle(mancheId));
      return;
    }
    await preferences.setString(
      _cle(mancheId),
      jsonEncode({
        'tops': [for (final top in saisie.tops) top.toUtc().toIso8601String()],
        'en_attente': [for (final a in saisie.enAttente) a.versJson()],
      }),
    );
  }
}
