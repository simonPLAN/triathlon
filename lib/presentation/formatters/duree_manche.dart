/// Saisie et affichage des temps de manche au format « m:ss » (ex. 1:55).
abstract final class DureeManche {
  /// 125 → « 2:05 ».
  static String formater(int secondes) {
    final minutes = secondes ~/ 60;
    final reste = (secondes % 60).toString().padLeft(2, '0');
    return '$minutes:$reste';
  }

  /// Accepte « 1:55 », « 1'55 », « 1.55 » ou un nombre de secondes (« 115 »).
  /// Retourne `null` si la saisie est invalide.
  static int? analyser(String texte) {
    final valeur = texte.trim();
    if (valeur.isEmpty) return null;
    final morceaux = valeur.split(RegExp(r"[:'.]"));
    if (morceaux.length == 1) return int.tryParse(valeur);
    if (morceaux.length != 2) return null;
    final minutes = int.tryParse(morceaux[0]);
    final secondes = int.tryParse(morceaux[1]);
    if (minutes == null || secondes == null || secondes >= 60) return null;
    if (minutes < 0 || secondes < 0) return null;
    return minutes * 60 + secondes;
  }
}
