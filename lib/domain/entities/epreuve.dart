import 'mode_classement_epreuve.dart';
import 'mode_chrono_epreuve.dart';
import 'type_discipline.dart';

class Epreuve {
  const Epreuve({
    required this.id,
    required this.competitionId,
    required this.discipline,
    required this.nom,
    required this.distanceMetres,
    required this.nombreManches,
    required this.ordre,
    required this.dureeLimiteSecondes,
    required this.dateCreation,
    required this.dateModification,
    this.modeChrono = ModeChronoEpreuve.delaiApresPremier,
    this.tempsManchesSecondes = const [],
    this.eliminationHorsTemps = false,
    this.modeClassement = ModeClassementEpreuve.points,
    this.relais = false,
  });

  final String id;
  final String competitionId;
  final TypeDiscipline discipline;
  final String nom;
  final int distanceMetres;
  final int nombreManches;
  final int ordre;

  /// Délai après le premier arrivé, ou temps de la première manche en
  /// contre la montre.
  final int dureeLimiteSecondes;
  final DateTime dateCreation;
  final DateTime dateModification;

  final ModeChronoEpreuve modeChrono;

  /// Contre la montre : temps de chaque manche, dans l'ordre des numéros.
  final List<int> tempsManchesSecondes;

  /// Contre la montre : un participant hors temps ne court plus les
  /// manches suivantes de l'épreuve.
  final bool eliminationHorsTemps;

  /// Classement de l'épreuve : aux points ou au temps cumulé.
  final ModeClassementEpreuve modeClassement;

  /// Compétition par équipes : chaque membre fait un relais à tour de rôle.
  final bool relais;

  bool get estContreLaMontre => modeChrono == ModeChronoEpreuve.contreLaMontre;

  bool get estClasseeAuTemps =>
      modeClassement == ModeClassementEpreuve.tempsCumule;

  /// Temps limite prévu pour la manche [numero] (à partir de 1).
  ///
  /// Au-delà de la liste, le dernier temps saisi s'applique.
  int dureePourManche(int numero) {
    if (!estContreLaMontre || tempsManchesSecondes.isEmpty) {
      return dureeLimiteSecondes;
    }
    final index = (numero - 1).clamp(0, tempsManchesSecondes.length - 1);
    return tempsManchesSecondes[index];
  }

  Epreuve copierAvec({
    String? id,
    String? competitionId,
    TypeDiscipline? discipline,
    String? nom,
    int? distanceMetres,
    int? nombreManches,
    int? ordre,
    int? dureeLimiteSecondes,
    DateTime? dateCreation,
    DateTime? dateModification,
    ModeChronoEpreuve? modeChrono,
    List<int>? tempsManchesSecondes,
    bool? eliminationHorsTemps,
    ModeClassementEpreuve? modeClassement,
    bool? relais,
  }) {
    return Epreuve(
      id: id ?? this.id,
      competitionId: competitionId ?? this.competitionId,
      discipline: discipline ?? this.discipline,
      nom: nom ?? this.nom,
      distanceMetres: distanceMetres ?? this.distanceMetres,
      nombreManches: nombreManches ?? this.nombreManches,
      ordre: ordre ?? this.ordre,
      dureeLimiteSecondes: dureeLimiteSecondes ?? this.dureeLimiteSecondes,
      dateCreation: dateCreation ?? this.dateCreation,
      dateModification: dateModification ?? this.dateModification,
      modeChrono: modeChrono ?? this.modeChrono,
      tempsManchesSecondes: tempsManchesSecondes ?? this.tempsManchesSecondes,
      eliminationHorsTemps: eliminationHorsTemps ?? this.eliminationHorsTemps,
      modeClassement: modeClassement ?? this.modeClassement,
      relais: relais ?? this.relais,
    );
  }
}
