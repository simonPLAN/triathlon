/// Le serveur n'a pas pu être joint : l'opération peut être retentée telle
/// quelle, contrairement à un refus (délai écoulé, résultat déjà saisi…).
class ConnexionIndisponible implements Exception {
  const ConnexionIndisponible();

  @override
  String toString() =>
      'Connexion indisponible : la saisie est gardée sur l’appareil '
      'et sera envoyée dès le retour du réseau.';
}
