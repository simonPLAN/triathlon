import '../entities/resultat_publie.dart';

/// Ligne du classement au temps cumulé d'une épreuve.
class ClassementTempsCumule {
  const ClassementTempsCumule({
    required this.participantId,
    required this.nom,
    required this.tempsTotalMillisecondes,
    required this.manchesTerminees,
    required this.manchesCourues,
    required this.rang,
  });

  final String participantId;
  final String nom;
  final int tempsTotalMillisecondes;

  /// Manches finies avec un temps.
  final int manchesTerminees;

  /// Manches de l'épreuve ayant des résultats.
  final int manchesCourues;
  final int rang;

  bool get complet => manchesTerminees == manchesCourues;
}

/// Classement d'une épreuve au temps total de ses manches.
///
/// Ceux qui ont fini toutes les manches passent devant, au plus petit temps.
/// Les autres suivent, par nombre de manches finies puis par temps : comme au
/// classement général d'une course par étapes.
class CalculClassementTempsCumule {
  const CalculClassementTempsCumule();

  List<ClassementTempsCumule> calculer(Iterable<ResultatPublie> resultats) {
    final manches = <String>{};
    final groupes = <String, List<ResultatPublie>>{};
    for (final resultat in resultats) {
      manches.add(resultat.mancheId);
      groupes.putIfAbsent(resultat.athleteId, () => []).add(resultat);
    }
    final totaux =
        groupes.entries.map((groupe) {
          final finis = <String, int>{};
          for (final r in groupe.value) {
            final temps = r.tempsMillisecondes;
            if (r.statut == 'arrive' && temps != null) {
              finis[r.mancheId] = temps;
            }
          }
          return (
            id: groupe.key,
            nom: groupe.value.first.nomAthlete,
            temps: finis.values.fold<int>(0, (total, t) => total + t),
            finies: finis.length,
          );
        }).toList()..sort((a, b) {
          final finies = b.finies.compareTo(a.finies);
          if (finies != 0) return finies;
          final temps = a.temps.compareTo(b.temps);
          if (temps != 0) return temps;
          final nom = a.nom.toLowerCase().compareTo(b.nom.toLowerCase());
          return nom != 0 ? nom : a.id.compareTo(b.id);
        });

    final classement = <ClassementTempsCumule>[];
    var rang = 0;
    for (var i = 0; i < totaux.length; i++) {
      final total = totaux[i];
      final precedent = i == 0 ? null : totaux[i - 1];
      if (precedent == null ||
          precedent.finies != total.finies ||
          precedent.temps != total.temps) {
        rang = i + 1;
      }
      classement.add(
        ClassementTempsCumule(
          participantId: total.id,
          nom: total.nom,
          tempsTotalMillisecondes: total.temps,
          manchesTerminees: total.finies,
          manchesCourues: manches.length,
          rang: rang,
        ),
      );
    }
    return List.unmodifiable(classement);
  }
}
