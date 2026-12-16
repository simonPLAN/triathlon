import 'package:flutter/foundation.dart';

import '../../domain/entities/edition_resultat.dart';

import '../../application/use_cases/resultat/enregistrer_arrivee.dart';
import '../../application/use_cases/relais/gerer_relais.dart';
import '../../application/use_cases/resultat/annuler_derniere_arrivee.dart';
import '../../application/use_cases/saisie/gerer_saisie_locale.dart';
import '../../domain/erreurs/connexion_indisponible.dart';
import '../../application/use_cases/resultat/corriger_resultat.dart';
import '../../application/use_cases/resultat/ajuster_temps_resultat.dart';
import '../../domain/entities/statut_resultat.dart';
import '../../application/use_cases/resultat/lister_resultats_manche.dart';
import '../../application/use_cases/resultat/marquer_athletes_hors_delai.dart';
import '../../domain/entities/athlete.dart';
import '../../domain/entities/manche.dart';
import '../../domain/entities/resultat.dart';
import '../../domain/services/elimination_contre_la_montre.dart';

class ResultatController extends ChangeNotifier {
  ResultatController(
    this._listerResultatsManche,
    this._enregistrerArrivee,
    this._corrigerResultat,
    this._marquerAthletesHorsDelai, {
    this.relais,
    this.annulation,
    this.saisieLocale,
  });

  /// Annulation de la dernière arrivée d'une manche en cours.
  final AnnulerDerniereArrivee? annulation;

  /// Saisie gardée sur l'appareil (temps topés, arrivées à envoyer).
  final GererSaisieLocale? saisieLocale;

  /// Le dernier échec d'arrivée vient du réseau : la saisie peut être
  /// renvoyée telle quelle.
  bool _derniereErreurConnexion = false;
  bool get derniereErreurConnexion => _derniereErreurConnexion;

  /// Saisie des passages de relais (épreuves en relais).
  final GererRelais? relais;

  final ListerResultatsManche _listerResultatsManche;
  final EnregistrerArrivee _enregistrerArrivee;
  final CorrigerResultat _corrigerResultat;
  final MarquerAthletesHorsDelai _marquerAthletesHorsDelai;
  bool _marquageHorsDelaiEnCours = false;
  List<Resultat> _resultats = const [];

  bool get marquageHorsDelaiEnCours {
    return _marquageHorsDelaiEnCours;
  }

  bool get operationEnCours {
    return _chargement || _enregistrementEnCours || _marquageHorsDelaiEnCours;
  }

  String? _mancheChargeeId;
  String? _erreur;

  bool _chargement = false;
  bool _enregistrementEnCours = false;

  List<Resultat> get resultats {
    return List.unmodifiable(_resultats);
  }

  bool get chargement => _chargement;

  bool get enregistrementEnCours {
    return _enregistrementEnCours;
  }

  bool get estVide => _resultats.isEmpty;

  String? get erreur => _erreur;

  /// Contre la montre avec élimination : identifiants des participants
  /// éliminés lors des [manchesPrecedentes]. Ne modifie pas l'état affiché.
  Future<Set<String>> participantsElimines(
    Iterable<Manche> manchesPrecedentes,
  ) async {
    final resultats = await Future.wait(
      manchesPrecedentes.map((m) => _listerResultatsManche.executer(m.id)),
    );
    return EliminationContreLaMontre.participantsElimines(
      resultats.expand((liste) => liste),
    );
  }

  Future<void> charger(String mancheId) async {
    if (_chargement) {
      return;
    }

    final idNettoye = mancheId.trim();

    if (idNettoye.isEmpty) {
      _erreur = 'L’identifiant de la manche est obligatoire.';
      notifyListeners();
      return;
    }

    if (_mancheChargeeId != null && _mancheChargeeId != idNettoye) {
      _resultats = const [];
    }

    _chargement = true;
    _erreur = null;
    notifyListeners();

    try {
      _resultats = await _listerResultatsManche.executer(idNettoye);

      _mancheChargeeId = idNettoye;
    } catch (exception) {
      _erreur = _extraireMessageErreur(exception);
    } finally {
      _chargement = false;
      notifyListeners();
    }
  }

  Future<List<Resultat>?> marquerHorsDelai({
    required Manche manche,
    required List<Athlete> athletes,
  }) async {
    if (_marquageHorsDelaiEnCours) {
      return null;
    }

    _marquageHorsDelaiEnCours = true;
    _erreur = null;
    notifyListeners();

    try {
      final nouveauxResultats = await _marquerAthletesHorsDelai.executer(
        manche: manche,
        athletes: athletes,
      );

      if (nouveauxResultats.isNotEmpty) {
        final idsExistants = _resultats.map((resultat) => resultat.id).toSet();

        _resultats = [
          ..._resultats,
          ...nouveauxResultats.where((resultat) {
            return !idsExistants.contains(resultat.id);
          }),
        ];

        _trierResultats();
      }

      return List.unmodifiable(nouveauxResultats);
    } catch (exception) {
      _erreur = _extraireMessageErreur(exception);
      return null;
    } finally {
      _marquageHorsDelaiEnCours = false;
      notifyListeners();
    }
  }

  Future<Resultat?> enregistrerArrivee({
    required Manche manche,
    required Athlete athlete,
    DateTime? heureArrivee,
  }) async {
    if (_enregistrementEnCours) {
      // Occupé : l'arrivée sera renvoyée telle quelle.
      _derniereErreurConnexion = true;
      return null;
    }

    final resultatDejaPresent = _resultats.any(
      (resultat) => resultat.athlete.id == athlete.id,
    );

    if (resultatDejaPresent) {
      _erreur = 'Un résultat existe déjà pour cet athlète.';
      notifyListeners();
      return null;
    }

    _enregistrementEnCours = true;
    _erreur = null;
    _derniereErreurConnexion = false;
    notifyListeners();

    try {
      final resultat = await _enregistrerArrivee.executer(
        manche: manche,
        athlete: athlete,
        heureArrivee: heureArrivee,
      );

      _resultats = [..._resultats, resultat];

      _trierResultats();

      return resultat;
    } on ConnexionIndisponible catch (exception) {
      _derniereErreurConnexion = true;
      _erreur = exception.toString();
      return null;
    } catch (exception) {
      _derniereErreurConnexion = false;
      _erreur = _extraireMessageErreur(exception);
      return null;
    } finally {
      _enregistrementEnCours = false;
      notifyListeners();
    }
  }

  /// Annule la dernière arrivée et renvoie son heure, à réattribuer.
  Future<DateTime?> annulerDerniereArrivee({
    required Manche manche,
    required Resultat resultat,
  }) async {
    final annulation = this.annulation;
    if (annulation == null || operationEnCours) return null;
    _enregistrementEnCours = true;
    _erreur = null;
    notifyListeners();
    try {
      final heure = await annulation.executer(
        manche: manche,
        resultat: resultat,
      );
      _resultats = _resultats.where((r) => r.id != resultat.id).toList();
      return heure;
    } catch (exception) {
      _erreur = _extraireMessageErreur(exception);
      return null;
    } finally {
      _enregistrementEnCours = false;
      notifyListeners();
    }
  }

  Future<EditionResultats?> corrigerResultat({
    required Manche manche,
    required Athlete athlete,
    Resultat? resultat,
    required StatutResultat statut,
    required ModeReclassement mode,
    int? position,
    int? tempsMillisecondes,
    String? commentaire,
    bool accepterDepublication = false,
  }) async {
    if (operationEnCours) return null;
    _enregistrementEnCours = true;
    _erreur = null;
    notifyListeners();
    try {
      final edition = await _corrigerResultat.executer(
        manche: manche,
        athlete: athlete,
        resultat: resultat,
        statut: statut,
        mode: mode,
        position: position,
        tempsMillisecondes: tempsMillisecondes,
        commentaire: commentaire,
        accepterDepublication: accepterDepublication,
      );
      _resultats = edition.resultats;
      _mancheChargeeId = manche.id;
      _trierResultats();
      return edition;
    } catch (exception) {
      _erreur = _extraireMessageErreur(exception);
      return null;
    } finally {
      _enregistrementEnCours = false;
      notifyListeners();
    }
  }

  Future<EditionResultats?> ajusterTemps({
    required Manche manche,
    required Resultat resultat,
    required int deltaMillisecondes,
    required String motif,
    bool accepterDepublication = false,
  }) async {
    if (operationEnCours) return null;
    _enregistrementEnCours = true;
    _erreur = null;
    notifyListeners();
    try {
      final edition = await AjusterTempsResultat(_corrigerResultat).executer(
        manche: manche,
        resultat: resultat,
        deltaMillisecondes: deltaMillisecondes,
        motif: motif,
        accepterDepublication: accepterDepublication,
      );
      _resultats = edition.resultats;
      _mancheChargeeId = manche.id;
      _trierResultats();
      return edition;
    } catch (e) {
      _erreur = _extraireMessageErreur(e);
      return null;
    } finally {
      _enregistrementEnCours = false;
      notifyListeners();
    }
  }

  bool possedeResultatPour(String athleteId) {
    return _resultats.any((resultat) => resultat.athlete.id == athleteId);
  }

  Resultat? resultatPour(String athleteId) {
    for (final resultat in _resultats) {
      if (resultat.athlete.id == athleteId) {
        return resultat;
      }
    }

    return null;
  }

  Future<void> recharger() async {
    final mancheId = _mancheChargeeId;

    if (mancheId == null) {
      return;
    }

    await charger(mancheId);
  }

  void remplacerLocalement(Resultat resultat) {
    final index = _resultats.indexWhere((element) => element.id == resultat.id);

    if (index < 0) {
      _resultats = [..._resultats, resultat];
    } else {
      final nouvelleListe = [..._resultats];

      nouvelleListe[index] = resultat;
      _resultats = nouvelleListe;
    }

    _trierResultats();
    notifyListeners();
  }

  void supprimerLocalement(String resultatId) {
    _resultats = _resultats
        .where((resultat) => resultat.id != resultatId)
        .toList(growable: false);

    notifyListeners();
  }

  void effacerErreur() {
    if (_erreur == null) {
      return;
    }

    _erreur = null;
    notifyListeners();
  }

  void reinitialiser() {
    _resultats = const [];
    _mancheChargeeId = null;
    _erreur = null;
    _chargement = false;
    _enregistrementEnCours = false;
    _marquageHorsDelaiEnCours = false;

    notifyListeners();
  }

  void _trierResultats() {
    final listeTriee = [..._resultats];

    listeTriee.sort((resultatA, resultatB) {
      final positionA = resultatA.position;
      final positionB = resultatB.position;

      if (positionA != null && positionB == null) {
        return -1;
      }

      if (positionA == null && positionB != null) {
        return 1;
      }

      if (positionA != null && positionB != null) {
        final comparaison = positionA.compareTo(positionB);

        if (comparaison != 0) {
          return comparaison;
        }
      }

      return resultatA.athlete.nomComplet.toLowerCase().compareTo(
        resultatB.athlete.nomComplet.toLowerCase(),
      );
    });

    _resultats = listeTriee;
  }

  String _extraireMessageErreur(Object exception) {
    return exception
        .toString()
        .replaceFirst('Exception: ', '')
        .replaceFirst('Bad state: ', '')
        .replaceFirst('StateError: ', '')
        .replaceFirst('Invalid argument(s): ', '');
  }
}
