import 'athlete.dart';
import 'equipe.dart';

/// Équipe d'une manche avec ses membres nommés (saisie déléguée, relais).
class EquipeManche {
  EquipeManche({required this.equipe, required Iterable<Athlete> membres})
    : membres = List.unmodifiable(membres);

  final Equipe equipe;
  final List<Athlete> membres;
}
