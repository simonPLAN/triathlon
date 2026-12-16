class Athlete {
  const Athlete({
    required this.id,
    String? pseudo,
    this.prenom = '',
    this.nom = '',
    this.estEquipe = false,
    // Le paramètre public reste `pseudo`, le stockage privé permet la compatibilité.
    // ignore: prefer_initializing_formals
  }) : _pseudo = pseudo;

  /// Une équipe participante (mode équipe) : le coach la traite comme un
  /// participant unique, avec l'identifiant et le nom de l'équipe.
  const Athlete.equipe({required String id, required String nomEquipe})
    : this(id: id, pseudo: nomEquipe, estEquipe: true);

  final String id;
  final String? _pseudo;

  /// Vrai quand ce « participant » est une équipe et non un athlète.
  final bool estEquipe;

  @Deprecated('Utiliser pseudo')
  final String prenom;

  @Deprecated('Utiliser pseudo')
  final String nom;

  String get pseudo {
    final valeur = _pseudo?.trim();
    return valeur == null || valeur.isEmpty ? '$prenom $nom'.trim() : valeur;
  }

  String get nomComplet => pseudo;
}
