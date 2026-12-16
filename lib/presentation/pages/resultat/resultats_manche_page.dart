import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../application/use_cases/epreuve/gerer_partage_epreuve.dart';

import '../../../domain/entities/athlete.dart';
import '../../../domain/entities/equipe.dart';
import '../../../domain/entities/passage_relais.dart';
import '../../../domain/entities/competition.dart';
import '../../../domain/entities/epreuve.dart';
import '../../../domain/entities/groupe_athletes.dart';
import '../../../domain/entities/inscription.dart';
import '../../../domain/entities/manche.dart';
import '../../../domain/entities/resultat.dart';
import '../../../domain/entities/saisie_locale_manche.dart';
import '../../controllers/inscription_controller.dart';
import '../../controllers/manche_controller.dart';
import '../../controllers/resultat_controller.dart';
import '../../formatters/duree_manche.dart';
import '../../widgets/manche/carte_pilotage_manche.dart';
import '../../widgets/manche/configurer_equipes_dialog.dart';
import '../../widgets/manche/saisie_relais.dart';
import '../../widgets/manche/saisie_rapide_arrivees.dart';
import '../../widgets/manche/configurer_participants_dialog.dart';
import '../../widgets/resultat/compte_a_rebours_resultat.dart';
import '../../widgets/resultat/cartes_resultat.dart';
import '../../widgets/resultat/dialogue_correction_resultat.dart';
import '../../widgets/resultat/etats_resultats.dart';
import '../../widgets/resultat/declarer_statut_dialog.dart';
import '../../widgets/resultat/ajuster_temps_dialog.dart';

/// Écran unique d'une manche : pilotage (participants, départ, fin,
/// annulation), saisie des arrivées, corrections, validation et publication.
class ResultatsManchePage extends StatefulWidget {
  const ResultatsManchePage({
    super.key,
    required this.competition,
    required this.epreuve,
    required this.manche,
    required this.mancheController,
    required this.resultatController,
    required this.inscriptionController,
    this.saisieDeleguee = false,
    this.partages,
  });

  final Competition competition;
  final Epreuve epreuve;
  final Manche manche;

  final MancheController mancheController;
  final ResultatController resultatController;
  final InscriptionController inscriptionController;
  final bool saisieDeleguee;
  final GererPartageEpreuve? partages;

  @override
  State<ResultatsManchePage> createState() {
    return _ResultatsManchePageState();
  }
}

class _ResultatsManchePageState extends State<ResultatsManchePage>
    with WidgetsBindingObserver {
  late Manche _manche;
  bool _clotureEnCours = false;
  bool _chargementDonnees = true;
  bool _clotureDemandee = false;
  bool _configurationEnCours = false;
  List<Inscription> _inscriptionsDeleguees = const [];
  String? _erreurPartage;

  ResultatController get _resultatController {
    return widget.resultatController;
  }

  InscriptionController get _inscriptionController {
    return widget.inscriptionController;
  }

  /// Mode équipe : chaque équipe est un participant, présenté comme une
  /// inscription dont « l'athlète » est l'équipe.
  List<Equipe> _equipes = const [];

  bool get _parEquipes => widget.competition.estParEquipes;

  /// Relais : chaque membre d'équipe termine son relais à tour de rôle.
  bool get _relais =>
      _parEquipes &&
      widget.epreuve.relais &&
      _resultatController.relais != null;
  List<PassageRelais> _passages = const [];
  bool _saisieRelaisEnCours = false;

  List<Inscription> get _inscriptions {
    if (_parEquipes) {
      return [
        for (final equipe in _equipes)
          Inscription(
            id: equipe.id,
            competitionId: equipe.competitionId,
            athlete: Athlete.equipe(id: equipe.id, nomEquipe: equipe.nom),
            dateInscription: DateTime.fromMillisecondsSinceEpoch(0),
          ),
      ];
    }
    return widget.saisieDeleguee
        ? _inscriptionsDeleguees
        : _inscriptionController.inscriptions;
  }

  MancheController get _mancheController {
    return widget.mancheController;
  }

  @override
  void initState() {
    super.initState();

    _manche = widget.manche;
    WidgetsBinding.instance.addObserver(this);

    _resultatController.addListener(_actualiser);
    _inscriptionController.addListener(_actualiser);
    _mancheController.addListener(_actualiser);

    _chargerDonnees();
  }

  Future<void> _cloturerDelai() async {
    if (_operationEnCours || !_manche.estEnCours) {
      return;
    }

    final heureFinDelai = _manche.heureFinDelai;

    if (heureFinDelai == null) {
      _afficherErreur('Le compte à rebours n’a pas encore démarré.');
      return;
    }

    if (DateTime.now().isBefore(heureFinDelai)) {
      _afficherErreur('Le délai n’est pas encore écoulé.');
      return;
    }

    setState(() {
      _clotureEnCours = true;
      _clotureDemandee = false;
    });
    try {
      if (_inscriptionController.erreur != null ||
          _resultatController.erreur != null) {
        _afficherErreur(
          'Recharge les participants avant de réessayer la clôture.',
        );
        return;
      }

      if (_mancheController.cycleAtomiqueDisponible &&
          _manche.participantsDefinis) {
        final cloturee = await _mancheController.cloturerDelaiAtomique(_manche);
        if (!mounted) return;
        if (cloturee == null) {
          _afficherErreur(
            _mancheController.erreur ??
                'Clôture non confirmée : actualise avant de réessayer.',
          );
          return;
        }
        setState(() {
          _manche = cloturee;
          _delaiSignaleCommeEcoule = false;
        });
        await _mancheController.charger(widget.epreuve.id);
        _resultatController.reinitialiser();
        await _resultatController.charger(cloturee.id);
        if (mounted) {
          _afficherMessage(
            cloturee.estEnCours
                ? 'La manche ${cloturee.numero} a démarré.'
                : 'Manche clôturée. Participants restants hors délai.',
          );
        }
        return;
      }

      final athletes = _inscriptions
          .map((inscription) => inscription.athlete)
          .toList(growable: false);

      final nouveauxResultats = await _resultatController.marquerHorsDelai(
        manche: _manche,
        athletes: athletes,
      );

      if (!mounted) {
        return;
      }

      if (nouveauxResultats == null) {
        _afficherErreur(
          _resultatController.erreur ??
              'Les athlètes hors délai '
                  'n’ont pas pu être enregistrés.',
        );
        return;
      }

      final mancheTerminee = await _mancheController.terminer(_manche);

      if (!mounted) {
        return;
      }

      if (mancheTerminee == null) {
        _afficherErreur(
          _mancheController.erreur ?? 'La manche n’a pas pu être terminée.',
        );
        return;
      }

      setState(() {
        _manche = mancheTerminee;
      });

      var message =
          '${nouveauxResultats.length} athlète(s) marqué(s) hors délai. '
          'La manche est maintenant terminée.';

      if (widget.competition.demarrageAutomatiqueMancheSuivante) {
        final existeUneSuivante = _mancheController.manches.any(
          (manche) =>
              manche.epreuveId == mancheTerminee.epreuveId &&
              manche.numero > mancheTerminee.numero &&
              manche.estAVenir,
        );
        final mancheDemarree = await _mancheController
            .demarrerSuivanteAutomatiquement(mancheTerminee);

        if (!mounted) {
          return;
        }

        if (mancheDemarree != null) {
          setState(() {
            _manche = mancheDemarree;
            _delaiSignaleCommeEcoule = false;
          });
          _resultatController.reinitialiser();
          await _resultatController.charger(mancheDemarree.id);
          if (!mounted) return;
          message += ' La manche ${mancheDemarree.numero} a démarré.';
        } else if (existeUneSuivante) {
          _afficherErreur(
            _mancheController.erreur ??
                'La manche suivante n’a pas pu démarrer automatiquement.',
          );
          return;
        }
      }

      _afficherMessage(message);
    } finally {
      if (mounted) {
        setState(() => _clotureEnCours = false);
      }
    }
  }

  @override
  void dispose() {
    _relanceEnvoi?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _finGraceTops?.cancel();
    _resultatController.removeListener(_actualiser);
    _inscriptionController.removeListener(_actualiser);
    _mancheController.removeListener(_actualiser);

    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      unawaited(_envoyerFile());
      if (!_operationEnCours) _recharger();
    }
  }

  void _actualiser() {
    if (mounted) {
      setState(() {});
      if (_clotureDemandee && !_operationEnCours) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _clotureDemandee) _cloturerDelai();
        });
      }
    }
  }

  Future<void> _chargerDonnees() async {
    setState(() {
      _chargementDonnees = true;
      _erreurPartage = null;
    });
    final operations = <Future<void>>[
      _resultatController.charger(_manche.id),
      _mancheController.charger(widget.epreuve.id),
    ];
    if (_parEquipes) {
      final gestion = _inscriptionController.equipes;
      if (widget.saisieDeleguee) {
        operations.add(_chargerEquipesDeleguees());
        if (_relais) operations.add(_chargerPassages());
      } else if (gestion == null) {
        _erreurPartage = 'La gestion des équipes n’est pas disponible.';
      } else {
        operations.add(
          gestion
              .lister(widget.competition.id)
              .then((equipes) {
                _equipes = equipes;
              })
              .catchError((Object _) {
                _erreurPartage = 'Impossible de charger les équipes.';
              }),
        );
        if (_relais) {
          // Les noms des relayeurs viennent des inscriptions.
          operations.add(
            _inscriptionController.charger(
              competitionId: widget.competition.id,
            ),
          );
          operations.add(_chargerPassages());
        }
      }
    } else if (widget.saisieDeleguee) {
      final partages = widget.partages;
      if (partages == null) {
        _erreurPartage = 'Accès délégué indisponible.';
      } else {
        operations.add(
          partages
              .listerParticipants(_manche.id)
              .then((inscriptions) {
                _inscriptionsDeleguees = inscriptions;
              })
              .catchError((Object erreur) {
                _erreurPartage = erreur.toString().replaceFirst(
                  'StateError: ',
                  '',
                );
              }),
        );
      }
    } else {
      operations.add(
        _inscriptionController.charger(competitionId: widget.competition.id),
      );
    }
    await Future.wait(operations);
    if (!mounted) return;
    final idAvant = _manche.id;
    setState(() {
      _chargementDonnees = false;
      for (final manche in _mancheController.manches) {
        if (manche.id == _manche.id) _manche = manche;
      }
      if (_manche.estTerminee &&
          widget.competition.demarrageAutomatiqueMancheSuivante) {
        final actives =
            _mancheController.manches
                .where((m) => m.estEnCours && m.numero > _manche.numero)
                .toList()
              ..sort((a, b) => a.numero.compareTo(b.numero));
        if (actives.isNotEmpty) {
          _manche = actives.first;
          _delaiSignaleCommeEcoule = false;
        }
      }
    });
    if (_manche.id != idAvant) {
      _resultatController.reinitialiser();
      await _resultatController.charger(_manche.id);
      if (_relais) await _chargerPassages();
      if (widget.saisieDeleguee && widget.partages != null) {
        if (_parEquipes) await _chargerEquipesDeleguees();
        try {
          _inscriptionsDeleguees = await widget.partages!.listerParticipants(
            _manche.id,
          );
        } catch (erreur) {
          _erreurPartage = erreur.toString().replaceFirst('StateError: ', '');
        }
      }
      if (!mounted) return;
    }
    await _restaurerSaisieLocale();
    if (!mounted) return;
    if (_manche.estEnCours && _delaiEcoule) {
      _gererDelaiEcoule();
    }
  }

  Future<void> _chargerPassages() async {
    final relais = _resultatController.relais;
    if (relais == null) return;
    try {
      final passages = await relais.lister(_manche.id);
      if (mounted) setState(() => _passages = passages);
    } catch (_) {
      _erreurPartage = 'Impossible de charger les relais.';
    }
  }

  /// Saisie déléguée en mode équipe : noms des membres, lus avec les équipes.
  Map<String, String> _nomsMembresDelegues = const {};

  Map<String, String> get _nomsRelayeurs => widget.saisieDeleguee
      ? _nomsMembresDelegues
      : {
          for (final inscription in _inscriptionController.inscriptions)
            inscription.athlete.id: inscription.athlete.nomComplet,
        };

  Future<void> _chargerEquipesDeleguees() async {
    final partages = widget.partages;
    if (partages == null) {
      _erreurPartage = 'Accès délégué indisponible.';
      return;
    }
    try {
      final equipes = await partages.listerEquipes(_manche.id);
      _equipes = [for (final e in equipes) e.equipe];
      _nomsMembresDelegues = {
        for (final e in equipes)
          for (final membre in e.membres) membre.id: membre.nomComplet,
      };
    } catch (erreur) {
      _erreurPartage = erreur.toString().replaceFirst('StateError: ', '');
    }
  }

  Future<void> _enregistrerPassage(String athleteId) async {
    final relais = _resultatController.relais;
    if (relais == null || _operationEnCours) return;
    if (!_manche.estEnCours) {
      _afficherErreur('Les relais se saisissent pendant une manche en cours.');
      return;
    }
    if (_delaiEcoule) {
      _gererDelaiEcoule();
      return;
    }
    setState(() => _saisieRelaisEnCours = true);
    try {
      final saisie = await relais.enregistrer(
        mancheId: _manche.id,
        athleteId: athleteId,
      );
      await _chargerPassages();
      final nom = _nomsRelayeurs[athleteId] ?? 'Le relayeur';
      if (saisie.equipeTerminee) {
        await _resultatController.charger(_manche.id);
        await _mancheController.charger(widget.epreuve.id);
        if (!mounted) return;
        for (final manche in _mancheController.manches) {
          if (manche.id == _manche.id) setState(() => _manche = manche);
        }
        _afficherMessage(
          '$nom termine le dernier relais : l’équipe est arrivée.',
        );
      } else if (mounted) {
        _afficherMessage(
          '$nom a terminé le relais ${saisie.passage.numeroRelais}'
          '/${saisie.nombreRelayeurs}.',
        );
      }
    } catch (erreur) {
      _afficherErreur(erreur.toString().replaceFirst('Bad state: ', ''));
    } finally {
      if (mounted) setState(() => _saisieRelaisEnCours = false);
    }
  }

  Future<void> _annulerPassage(String athleteId) async {
    final relais = _resultatController.relais;
    if (relais == null || _operationEnCours) return;
    setState(() => _saisieRelaisEnCours = true);
    try {
      await relais.annuler(mancheId: _manche.id, athleteId: athleteId);
      await _chargerPassages();
    } catch (erreur) {
      _afficherErreur(erreur.toString().replaceFirst('Bad state: ', ''));
    } finally {
      if (mounted) setState(() => _saisieRelaisEnCours = false);
    }
  }

  Future<void> _recharger() async {
    await _chargerDonnees();
  }

  /// Temps topés sur la ligne, en attente d'attribution (le plus ancien
  /// d'abord), et arrivées saisies pas encore confirmées par le serveur.
  /// Les deux sont gardés sur l'appareil : rien n'est perdu si l'écran se
  /// ferme ou si le réseau coupe.
  final List<DateTime> _tops = [];
  final List<ArriveeEnAttente> _enAttente = [];
  bool _envoiEnCours = false;
  bool _horsLigne = false;
  Timer? _relanceEnvoi;
  Timer? _finGraceTops;
  String? _mancheSaisieRestauree;

  /// Après la fin du délai, un temps pris avant celle-ci reste attribuable
  /// pendant ce délai de grâce (même valeur côté base).
  static const _graceTops = Duration(minutes: 5);

  /// Un temps topé avant la fin du délai peut encore être attribué.
  bool get _topsAttribuables {
    if (_tops.isEmpty) return false;
    final fin = _manche.heureFinDelai;
    if (fin == null) return true;
    return _tops.first.isBefore(fin) &&
        DateTime.now().isBefore(fin.add(_graceTops));
  }

  /// Saisies faites avant la fin du délai et encore à traiter : la clôture
  /// les attend, au plus pendant le délai de grâce.
  bool get _saisieEnSuspens {
    final heures = [..._tops, for (final a in _enAttente) a.heureArrivee];
    if (heures.isEmpty) return false;
    final fin = _manche.heureFinDelai;
    if (fin == null) return true;
    return heures.any((h) => h.isBefore(fin)) &&
        DateTime.now().isBefore(fin.add(_graceTops));
  }

  Future<void> _sauvegarderSaisieLocale() async {
    final stockage = _resultatController.saisieLocale;
    if (stockage == null) return;
    try {
      await stockage.ecrire(
        _manche.id,
        SaisieLocaleManche(tops: _tops, enAttente: _enAttente),
      );
    } catch (_) {
      // Stockage local indisponible : la saisie continue en mémoire.
    }
  }

  /// Reprend la saisie gardée sur l'appareil pour la manche affichée.
  Future<void> _restaurerSaisieLocale() async {
    final stockage = _resultatController.saisieLocale;
    if (stockage == null || _mancheSaisieRestauree == _manche.id) return;
    _mancheSaisieRestauree = _manche.id;
    try {
      final saisie = await stockage.lire(_manche.id);
      if (!mounted || saisie.estVide) return;
      setState(() {
        _tops
          ..clear()
          ..addAll(saisie.tops);
        _enAttente
          ..clear()
          ..addAll(saisie.enAttente);
      });
      unawaited(_envoyerFile());
    } catch (_) {
      // Rien à reprendre.
    }
  }

  void _toper() {
    if (!_manche.estEnCours || _delaiEcoule) return;
    setState(() => _tops.add(DateTime.now()));
    unawaited(_sauvegarderSaisieLocale());
  }

  void _supprimerTop(int index) {
    setState(() => _tops.removeAt(index));
    unawaited(_sauvegarderSaisieLocale());
    _cloturerSiTopsAttribues();
  }

  /// Délai écoulé et plus rien à attribuer ni à envoyer : la clôture reprend.
  void _cloturerSiTopsAttribues() {
    if (_tops.isEmpty &&
        _enAttente.isEmpty &&
        _manche.estEnCours &&
        _delaiEcoule) {
      _gererDelaiEcoule();
    }
  }

  Future<void> _attribuerDossard(int numero) async {
    final inscription = _inscriptionsDisponibles
        .where((i) => i.numeroDossard == numero)
        .firstOrNull;
    if (inscription == null) {
      final dejaArrive = _inscriptions.any(
        (i) =>
            i.numeroDossard == numero &&
            (_resultatController.possedeResultatPour(i.athlete.id) ||
                _enAttente.any((a) => a.participantId == i.athlete.id)),
      );
      _afficherErreur(
        dejaArrive
            ? 'Le dossard $numero est déjà arrivé.'
            : 'Aucun participant de la manche avec le dossard $numero.',
      );
      return;
    }
    await _enregistrerArrivee(inscription.athlete);
  }

  /// Enregistre l'arrivée sur l'appareil (avec le plus ancien temps topé, ou
  /// maintenant), puis l'envoie. Les envois partent dans l'ordre de saisie,
  /// ce qui garde les places justes même après une coupure réseau.
  Future<void> _enregistrerArrivee(Athlete athlete) async {
    if (_clotureEnCours || _configurationEnCours || _chargementDonnees) {
      return;
    }

    if (!_manche.estEnCours) {
      _afficherErreur(
        'Les arrivées ne peuvent être enregistrées '
        'que pendant une manche en cours.',
      );
      return;
    }

    if (_delaiEcoule && !_topsAttribuables) {
      _gererDelaiEcoule();
      return;
    }

    if (_enAttente.any((a) => a.participantId == athlete.id)) return;

    setState(() {
      final heure = _tops.isEmpty ? DateTime.now() : _tops.removeAt(0);
      _enAttente.add(
        ArriveeEnAttente(
          participantId: athlete.id,
          nom: athlete.nomComplet,
          estEquipe: athlete.estEquipe,
          heureArrivee: heure,
        ),
      );
    });
    HapticFeedback.selectionClick();
    await _sauvegarderSaisieLocale();
    await _envoyerFile();
  }

  /// Envoie les arrivées en attente, une à une et dans l'ordre. Sans réseau,
  /// un nouvel essai part toutes les 5 secondes et au retour dans l'app.
  Future<void> _envoyerFile() async {
    if (_envoiEnCours) return;
    _envoiEnCours = true;
    _relanceEnvoi?.cancel();
    try {
      while (mounted && _enAttente.isNotEmpty) {
        if (!_manche.estEnCours) {
          final noms = _enAttente.map((a) => a.nom).join(', ');
          setState(_enAttente.clear);
          await _sauvegarderSaisieLocale();
          _afficherErreur(
            'Manche terminée avant l’envoi de : $noms. '
            'Saisis ces arrivées en correction manuelle.',
          );
          break;
        }
        final arrivee = _enAttente.first;
        final resultat = await _envoyerArrivee(arrivee);
        if (!mounted) return;
        if (resultat == null && _resultatController.derniereErreurConnexion) {
          setState(() => _horsLigne = true);
          _relanceEnvoi = Timer(const Duration(seconds: 5), () {
            if (mounted) _envoyerFile();
          });
          break;
        }
        setState(() {
          _horsLigne = false;
          _enAttente.remove(arrivee);
        });
        await _sauvegarderSaisieLocale();
        if (!mounted) return;
        if (resultat == null) {
          _afficherErreur(
            '${arrivee.nom} : '
            '${_resultatController.erreur ?? 'arrivée refusée.'}',
          );
        } else {
          _signalerArrivee(arrivee.nom, resultat);
        }
      }
    } finally {
      _envoiEnCours = false;
    }
    if (mounted) _cloturerSiTopsAttribues();
  }

  Future<Resultat?> _envoyerArrivee(ArriveeEnAttente arrivee) async {
    final athlete = arrivee.estEquipe
        ? Athlete.equipe(id: arrivee.participantId, nomEquipe: arrivee.nom)
        : _inscriptions
                  .where((i) => i.athlete.id == arrivee.participantId)
                  .firstOrNull
                  ?.athlete ??
              Athlete(id: arrivee.participantId, pseudo: arrivee.nom);
    var manchePourResultat = _manche;

    // Anciennes manches sans participants définis : la première arrivée
    // déclenche le délai configuré sur l'épreuve.
    if (!_manche.participantsDefinis &&
        _resultatController.resultats.isEmpty &&
        !_manche.premierArrive) {
      final mancheActualisee = await _mancheController
          .enregistrerPremiereArrivee(
            manche: _manche,
            dureeLimiteSecondes:
                _manche.dureeLimiteSecondes ??
                widget.epreuve.dureeLimiteSecondes,
            heureArrivee: arrivee.heureArrivee,
          );
      if (!mounted || mancheActualisee == null) return null;
      setState(() => _manche = mancheActualisee);
      manchePourResultat = mancheActualisee;
    }

    final resultat = await _resultatController.enregistrerArrivee(
      manche: manchePourResultat,
      athlete: athlete,
      heureArrivee: arrivee.heureArrivee,
    );
    if (resultat != null && _manche.participantsDefinis && mounted) {
      // La première arrivée fixe la fin du délai côté serveur.
      await _mancheController.charger(widget.epreuve.id);
      if (mounted) {
        for (final manche in _mancheController.manches) {
          if (manche.id == _manche.id) setState(() => _manche = manche);
        }
      }
    }
    return resultat;
  }

  void _signalerArrivee(String nom, Resultat resultat) {
    final annulable = _resultatController.annulation != null;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            '$nom est classé ${_libellePosition(resultat.position)} '
            'avec ${resultat.points} point(s).',
          ),
          action: annulable
              ? SnackBarAction(
                  label: 'Annuler',
                  onPressed: () => _annulerArrivee(resultat),
                )
              : null,
        ),
      );
  }

  /// Annule la dernière arrivée (mauvais participant) : son temps revient en
  /// tête des temps topés, pour être attribué au bon participant.
  Future<void> _annulerArrivee(Resultat resultat) async {
    final heure = await _resultatController.annulerDerniereArrivee(
      manche: _manche,
      resultat: resultat,
    );
    if (!mounted) return;
    if (heure == null) {
      _afficherErreur(
        _resultatController.erreur ?? 'L’arrivée n’a pas pu être annulée.',
      );
      return;
    }
    setState(
      () => _tops
        ..add(heure)
        ..sort(),
    );
    await _sauvegarderSaisieLocale();
    await _mancheController.charger(widget.epreuve.id);
    if (!mounted) return;
    for (final manche in _mancheController.manches) {
      if (manche.id == _manche.id) setState(() => _manche = manche);
    }
    _afficherMessage(
      'Arrivée annulée : son temps est à attribuer au bon participant.',
    );
  }

  Future<void> _declarerStatut() async {
    if (_operationEnCours || !_manche.estEnCours) return;
    final choix = await showDialog<DeclarationStatutParticipant>(
      context: context,
      builder: (_) =>
          DeclarerStatutDialog(participants: _inscriptionsDisponibles),
    );
    if (choix == null || !mounted) return;
    final confirmation = await _mancheController.declarerStatut(
      manche: _manche,
      athleteId: choix.athleteId,
      participantEstEquipe: _parEquipes,
      statut: choix.statut,
      motif: choix.motif,
    );
    if (!mounted) return;
    if (confirmation == null) {
      _afficherErreur(_mancheController.erreur ?? 'Statut non confirmé.');
      return;
    }
    await _resultatController.charger(_manche.id);
    if (mounted) _afficherMessage('Statut enregistré sans place ni point.');
  }

  Future<void> _saisirManuellement() async {
    if (_operationEnCours || !_manche.estTerminee) return;
    final athlete = await showDialog<Athlete>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Choisir un participant'),
        children: _inscriptions
            .where((i) => _manche.contientParticipant(i.athlete.id))
            .map(
              (i) => SimpleDialogOption(
                onPressed: () => Navigator.of(context).pop(i.athlete),
                child: Text(
                  '${i.numeroDossard == null ? '' : 'N°${i.numeroDossard} · '}${i.athlete.nomComplet}',
                ),
              ),
            )
            .toList(),
      ),
    );
    if (athlete == null || !mounted) return;
    await _editerResultat(
      athlete,
      resultat: _resultatController.resultatPour(athlete.id),
    );
  }

  Future<void> _editerResultat(Athlete athlete, {Resultat? resultat}) async {
    if (_operationEnCours || !_manche.estTerminee) return;
    final mancheId = _manche.id;
    final correction = await showDialog<CorrectionResultat>(
      context: context,
      builder: (_) => DialogueCorrectionResultat(
        manche: _manche,
        athlete: athlete,
        resultat: resultat,
        nombreArrives: _resultatController.resultats
            .where((r) => r.estArrive)
            .length,
      ),
    );
    if (correction == null || !mounted || _manche.id != mancheId) return;
    final edition = await _resultatController.corrigerResultat(
      manche: _manche,
      athlete: athlete,
      resultat: resultat,
      statut: correction.statut,
      mode: correction.mode,
      position: correction.position,
      tempsMillisecondes: correction.tempsMillisecondes,
      commentaire: correction.commentaire,
      accepterDepublication: correction.accepterDepublication,
    );
    if (!mounted) return;
    if (edition == null) {
      _afficherErreur(
        _resultatController.erreur ?? 'La correction n’a pas été confirmée.',
      );
      return;
    }
    setState(
      () => _manche = _manche.copierAvec(
        revisionResultats: edition.revision,
        resultatsPublies: false,
      ),
    );
    _mancheController.remplacerLocalement(_manche);
    _afficherMessage(
      edition.depublies
          ? 'Classement corrigé et retiré de la publication. Vérifie-le puis publie-le à nouveau.'
          : 'Résultat enregistré. Places, points et écarts recalculés.',
    );
  }

  Future<void> _ajusterTemps() async {
    if (_operationEnCours) return;
    final applique = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AjusterTempsDialog(
        manche: _manche,
        resultats: _resultatController.resultats,
        appliquer: (choix) async {
          final edition = await _resultatController.ajusterTemps(
            manche: _manche,
            resultat: choix.resultat,
            deltaMillisecondes: choix.deltaMs,
            motif: choix.motif,
            accepterDepublication: choix.accord,
          );
          if (!mounted) return 'L’écran a été fermé.';
          if (edition == null) {
            return _resultatController.erreur ?? 'Ajustement non confirmé.';
          }
          setState(
            () => _manche = _manche.copierAvec(
              revisionResultats: edition.revision,
              resultatsPublies: false,
            ),
          );
          _mancheController.remplacerLocalement(_manche);
          return null;
        },
      ),
    );
    if (applique == true && mounted) {
      _afficherMessage(
        'Ajustement appliqué. Classement recalculé et à valider.',
      );
    }
  }

  Future<void> _valider() async {
    if (_operationEnCours) return;
    final confirmation = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Valider le classement ?'),
        content: const Text(
          'Confirme que les résultats de chaque participant sont vérifiés. Toute correction imposera une nouvelle validation.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Retour'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Valider'),
          ),
        ],
      ),
    );
    if (confirmation != true || !mounted) return;
    final validee = await _mancheController.validerResultats(_manche);
    if (!mounted) return;
    if (validee == null) {
      _afficherErreur(_mancheController.erreur ?? 'Validation non confirmée.');
      return;
    }
    setState(() => _manche = validee);
    _afficherMessage('Classement validé. Publication disponible.');
  }

  Future<void> _publier() async {
    if (_operationEnCours) return;
    final publiee = await _mancheController.publierResultats(_manche);
    if (!mounted) return;
    if (publiee == null) {
      _afficherErreur(
        _mancheController.erreur ??
            'Publication impossible. Actualise la manche.',
      );
    } else {
      setState(() => _manche = publiee);
      _afficherMessage('Classement publié.');
    }
  }

  // --- Pilotage de la manche (coach responsable) ---

  Future<void> _configurer() async {
    if (_configurationEnCours || _operationEnCours) return;
    setState(() => _configurationEnCours = true);
    try {
      if (_parEquipes) {
        await _configurerEquipes();
        return;
      }
      await _inscriptionController.charger(
        competitionId: widget.competition.id,
      );
      if (!mounted) return;
      if (_inscriptionController.erreur != null) {
        _afficherErreur(_inscriptionController.erreur!);
        return;
      }
      List<GroupeAthletes> groupes = const [];
      final gestionGroupes = _inscriptionController.groupes;
      if (gestionGroupes != null) {
        try {
          groupes = await gestionGroupes.lister();
        } catch (_) {
          if (!mounted) return;
          _afficherErreur('Impossible de charger les groupes d’athlètes.');
          return;
        }
      }
      final elimines = await _chargerElimines();
      if (elimines == null || !mounted) return;
      final choix = await showDialog<ConfigurationParticipants>(
        context: context,
        builder: (_) => ConfigurerParticipantsDialog(
          manche: _manche,
          inscriptions: _inscriptionController.inscriptions
              .where((i) => !elimines.contains(i.athlete.id))
              .toList(),
          groupes: groupes,
          dureeParDefaut: widget.epreuve.dureePourManche(_manche.numero),
        ),
      );
      if (choix == null || !mounted) return;
      final modifiee = await _mancheController.configurer(
        manche: _manche,
        athleteIds: choix.athleteIds,
        dureeLimiteSecondes: choix.dureeLimiteSecondes,
      );
      _traiterResultatAction(
        modifiee,
        'Participants, départs et délai enregistrés.',
      );
    } finally {
      if (mounted) setState(() => _configurationEnCours = false);
    }
  }

  /// Mode équipe : les participants de la manche sont des équipes.
  Future<void> _configurerEquipes() async {
    final gestion = _inscriptionController.equipes;
    if (gestion == null) {
      _afficherErreur('La gestion des équipes n’est pas disponible.');
      return;
    }
    final equipes = await gestion
        .lister(widget.competition.id)
        .then<List<Equipe>?>((valeur) => valeur)
        .catchError((Object _) => null);
    if (!mounted) return;
    if (equipes == null) {
      _afficherErreur('Impossible de charger les équipes.');
      return;
    }
    final elimines = await _chargerElimines();
    if (elimines == null || !mounted) return;
    final choix = await showDialog<ConfigurationParticipants>(
      context: context,
      builder: (_) => ConfigurerEquipesDialog(
        manche: _manche,
        equipes: equipes.where((e) => !elimines.contains(e.id)).toList(),
        dureeParDefaut: widget.epreuve.dureePourManche(_manche.numero),
      ),
    );
    if (choix == null || !mounted) return;
    final modifiee = await _mancheController.configurer(
      manche: _manche,
      athleteIds: choix.athleteIds,
      dureeLimiteSecondes: choix.dureeLimiteSecondes,
      parEquipes: true,
    );
    _traiterResultatAction(modifiee, 'Équipes, départs et délai enregistrés.');
  }

  /// Contre la montre avec élimination : participants à retirer de cette
  /// manche. Ensemble vide sinon ; `null` si le chargement a échoué.
  Future<Set<String>?> _chargerElimines() async {
    if (!widget.epreuve.estContreLaMontre ||
        !widget.epreuve.eliminationHorsTemps) {
      return const {};
    }
    final precedentes = _mancheController.manches.where(
      (m) => m.epreuveId == widget.epreuve.id && m.numero < _manche.numero,
    );
    try {
      return await _resultatController.participantsElimines(precedentes);
    } catch (_) {
      if (mounted) {
        _afficherErreur('Impossible de vérifier les participants éliminés.');
      }
      return null;
    }
  }

  Future<void> _demarrer() async {
    if (_operationEnCours) return;
    final demarree = await _mancheController.demarrer(
      _manche,
      dureeContreLaMontreSecondes: widget.epreuve.estContreLaMontre
          ? _manche.dureeLimiteSecondes ??
                widget.epreuve.dureePourManche(_manche.numero)
          : null,
    );
    _traiterResultatAction(demarree, 'La manche a démarré.');
  }

  Future<void> _terminer() async {
    if (_operationEnCours) return;
    if (!_manche.premierArrive) {
      _afficherErreur(
        'La manche ne peut pas être terminée '
        'avant l’enregistrement d’une arrivée.',
      );
      return;
    }

    final confirmation = await _confirmerAction(
      titre: 'Terminer la manche ?',
      message:
          'Les arrivées restantes devront être traitées '
          'comme hors délai si nécessaire.',
      libelleConfirmation: 'Terminer',
    );
    if (!confirmation) return;

    final terminee = await _mancheController.terminer(_manche);
    if (terminee == null || !mounted) {
      _traiterResultatAction(terminee, 'La manche est terminée.');
      return;
    }

    _traiterResultatAction(terminee, 'La manche est terminée.');

    if (!widget.competition.demarrageAutomatiqueMancheSuivante) return;

    final existeUneSuivante = _mancheController.manches.any(
      (manche) =>
          manche.epreuveId == terminee.epreuveId &&
          manche.numero > terminee.numero &&
          manche.estAVenir,
    );
    final suivante = await _mancheController.demarrerSuivanteAutomatiquement(
      terminee,
    );
    if (!mounted) return;

    if (suivante != null) {
      // Comme pour la clôture du délai : on enchaîne sur la manche suivante.
      setState(() {
        _manche = suivante;
        _delaiSignaleCommeEcoule = false;
      });
      _resultatController.reinitialiser();
      await _resultatController.charger(suivante.id);
      if (mounted) _afficherMessage('La manche ${suivante.numero} a démarré.');
    } else if (existeUneSuivante) {
      _afficherErreur(
        _mancheController.erreur ??
            'La manche suivante n’a pas pu démarrer automatiquement.',
      );
    }
  }

  Future<void> _annuler() async {
    if (_operationEnCours) return;
    final confirmation = await _confirmerAction(
      titre: 'Annuler la manche ?',
      message: 'La manche ${_manche.numero} sera marquée comme annulée.',
      libelleConfirmation: 'Annuler la manche',
      actionDangereuse: true,
    );
    if (!confirmation) return;

    final annulee = await _mancheController.annuler(_manche);
    _traiterResultatAction(annulee, 'La manche a été annulée.');
  }

  void _traiterResultatAction(Manche? mancheActualisee, String messageSucces) {
    if (!mounted) return;
    if (mancheActualisee == null) {
      _afficherErreur(
        _mancheController.erreur ?? 'L’action n’a pas pu être effectuée.',
      );
      return;
    }
    setState(() => _manche = mancheActualisee);
    _mancheController.remplacerLocalement(mancheActualisee);
    _afficherMessage(messageSucces);
  }

  Future<bool> _confirmerAction({
    required String titre,
    required String message,
    required String libelleConfirmation,
    bool actionDangereuse = false,
  }) async {
    final couleurs = Theme.of(context).colorScheme;
    final resultat = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(titre),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Retour'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: actionDangereuse
                ? FilledButton.styleFrom(
                    backgroundColor: couleurs.error,
                    foregroundColor: couleurs.onError,
                  )
                : null,
            child: Text(libelleConfirmation),
          ),
        ],
      ),
    );
    return resultat ?? false;
  }

  String get _resumeParticipants {
    final duree =
        _manche.dureeLimiteSecondes ??
        widget.epreuve.dureePourManche(_manche.numero);
    final temps = widget.epreuve.estContreLaMontre
        ? 'contre la montre ${DureeManche.formater(duree)}'
        : 'délai $duree s';
    if (!_manche.participantsDefinis) {
      final nonConfigures = _parEquipes
          ? 'Équipes non configurées'
          : 'Participants non configurés';
      return '$nonConfigures · $temps';
    }
    final nombre = _manche.participantsAthleteIds.length;
    final libelle = _manche.participantsParEquipes
        ? 'équipes affectées'
        : 'participants affectés';
    return '$nombre $libelle · $temps';
  }

  Widget _construirePilotage() {
    return CartePilotageManche(
      manche: _manche,
      resumeParticipants: _resumeParticipants,
      actionEnCours: _operationEnCours,
      configurationEnCours: _configurationEnCours,
      saisieDeleguee: widget.saisieDeleguee,
      onConfigurer: _configurer,
      onDemarrer: _demarrer,
      onTerminer: _terminer,
      onAnnuler: _annuler,
    );
  }

  void _afficherMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _afficherErreur(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Theme.of(context).colorScheme.error,
      ),
    );
  }

  /// Saisie des arrivées impossible (les envois réseau ne la bloquent pas).
  bool get _saisieBloquee =>
      _clotureEnCours || _configurationEnCours || _chargementDonnees;

  bool get _operationEnCours {
    return _clotureEnCours ||
        _saisieRelaisEnCours ||
        _configurationEnCours ||
        _chargementDonnees ||
        _resultatController.operationEnCours ||
        _inscriptionController.operationEnCours ||
        _mancheController.actionEnCours;
  }

  List<Inscription> get _inscriptionsDisponibles {
    final inscriptions = _inscriptions.where((inscription) {
      return _manche.contientParticipant(inscription.athlete.id) &&
          !_resultatController.possedeResultatPour(inscription.athlete.id) &&
          !_enAttente.any((a) => a.participantId == inscription.athlete.id);
    }).toList();

    inscriptions.sort((a, b) {
      final dossardA = a.numeroDossard ?? 1 << 30;
      final dossardB = b.numeroDossard ?? 1 << 30;
      final comparaison = dossardA.compareTo(dossardB);
      return comparaison != 0
          ? comparaison
          : a.athlete.nomComplet.compareTo(b.athlete.nomComplet);
    });

    return inscriptions;
  }

  String _libellePosition(int? position) {
    if (position == null) {
      return 'sans position';
    }

    if (position == 1) {
      return '1er';
    }

    return '${position}e';
  }

  @override
  Widget build(BuildContext context) {
    final nombreInscrits = _inscriptions
        .where((i) => _manche.contientParticipant(i.athlete.id))
        .length;

    final nombreResultats = _resultatController.resultats.length;

    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.epreuve.nom} · manche ${_manche.numero}'),
        actions: [
          IconButton(
            tooltip: 'Actualiser',
            onPressed: _operationEnCours ? null : _recharger,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            EnteteResultats(
              manche: _manche,
              nombreInscrits: nombreInscrits,
              nombreResultats: nombreResultats,
            ),
            if (_manche.heureFinDelai != null && _manche.estEnCours)
              CompteAReboursResultat(
                key: ValueKey(_manche.id),
                heureFinDelai: _manche.heureFinDelai!,
                onDelaiEcoule: _gererDelaiEcoule,
              ),
            if (_delaiEcoule && _manche.estEnCours)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _operationEnCours ? null : _cloturerDelai,
                    icon: const Icon(Icons.timer_off_outlined),
                    label: Text(
                      _clotureEnCours
                          ? 'Clôture en cours…'
                          : 'Réessayer la clôture',
                    ),
                  ),
                ),
              ),
            Expanded(child: _construireContenu()),
          ],
        ),
      ),
    );
  }

  bool _delaiSignaleCommeEcoule = false;

  void _gererDelaiEcoule() {
    if (!mounted || !_manche.estEnCours || _clotureEnCours) {
      return;
    }

    // Des temps pris avant la fin du délai restent à attribuer ou à envoyer :
    // la clôture les attend, au plus jusqu'à la fin du délai de grâce.
    final fin = _manche.heureFinDelai;
    if (_saisieEnSuspens && fin != null) {
      _finGraceTops?.cancel();
      _finGraceTops = Timer(fin.add(_graceTops).difference(DateTime.now()), () {
        if (mounted) _gererDelaiEcoule();
      });
      setState(() {});
      return;
    }
    _finGraceTops?.cancel();
    if (_tops.isNotEmpty || _enAttente.isNotEmpty) {
      final perdues = _enAttente.map((a) => a.nom).join(', ');
      setState(() {
        _tops.clear();
        _enAttente.clear();
      });
      unawaited(_sauvegarderSaisieLocale());
      if (perdues.isNotEmpty) {
        _afficherErreur(
          'Délai de grâce écoulé sans envoi pour : $perdues. '
          'Saisis ces arrivées en correction manuelle.',
        );
      }
    }

    setState(() {
      _delaiSignaleCommeEcoule = true;
    });

    _clotureDemandee = true;
    if (!_operationEnCours) {
      _cloturerDelai();
    }
  }

  bool get _delaiEcoule {
    if (_delaiSignaleCommeEcoule) {
      return true;
    }

    final heureFinDelai = _manche.heureFinDelai;

    if (heureFinDelai == null) {
      return false;
    }

    return !DateTime.now().isBefore(heureFinDelai);
  }

  /// État bloquant (chargement, erreur, aucun participant) à afficher sous la
  /// carte de pilotage, ou `null` si la saisie peut s'afficher.
  Widget? _etatBloquant() {
    if ((_resultatController.chargement ||
            _chargementDonnees ||
            (!widget.saisieDeleguee && _inscriptionController.chargement)) &&
        _resultatController.resultats.isEmpty) {
      return const ChargementResultats();
    }

    if (_resultatController.erreur != null &&
        _resultatController.resultats.isEmpty) {
      return ErreurResultats(
        message: _resultatController.erreur!,
        onReessayer: _recharger,
      );
    }

    if (_erreurPartage != null && _inscriptions.isEmpty) {
      return ErreurResultats(message: _erreurPartage!, onReessayer: _recharger);
    }

    if (!widget.saisieDeleguee &&
        _inscriptionController.erreur != null &&
        _inscriptions.isEmpty) {
      return ErreurResultats(
        message: _inscriptionController.erreur!,
        onReessayer: _recharger,
      );
    }

    if (_inscriptions.isEmpty) {
      return const AucunAthleteInscrit();
    }

    return null;
  }

  Widget _construireContenu() {
    final etatBloquant = _etatBloquant();
    if (etatBloquant != null) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _construirePilotage(),
          SizedBox(height: 320, child: etatBloquant),
        ],
      );
    }

    final disponibles = _inscriptionsDisponibles;
    final resultats = _resultatController.resultats;

    return RefreshIndicator(
      onRefresh: _recharger,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          _construirePilotage(),
          const SizedBox(height: 16),
          Text(
            'Participants à enregistrer',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 4),
          Text(
            _manche.estEnCours && _relais
                ? 'Relais : touche chaque relayeur à la fin de son relais.'
                : _manche.estEnCours
                ? 'Appuie directement sur un participant à son arrivée.'
                : 'La manche doit être en cours pour saisir une arrivée.',
          ),
          const SizedBox(height: 12),
          if (_enAttente.isNotEmpty) ...[
            Card(
              key: const Key('arrivees-en-attente'),
              color: _horsLigne
                  ? Theme.of(context).colorScheme.errorContainer
                  : Theme.of(context).colorScheme.secondaryContainer,
              child: ListTile(
                leading: Icon(
                  _horsLigne ? Icons.cloud_off : Icons.cloud_upload_outlined,
                ),
                title: Text(
                  '${_enAttente.length} arrivée(s) en attente d’envoi',
                ),
                subtitle: Text(
                  [
                    _enAttente.map((a) => a.nom).join(', '),
                    if (_horsLigne) 'Réseau indisponible : gardées sur l’appareil, nouvel essai automatique.',
                  ].join('\n'),
                ),
                trailing: IconButton(
                  tooltip: 'Réessayer maintenant',
                  onPressed: _envoyerFile,
                  icon: const Icon(Icons.refresh),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (!_relais && _manche.estEnCours && disponibles.isNotEmpty) ...[
            SaisieRapideArrivees(
              tops: List.unmodifiable(_tops),
              heureDepart: _manche.heureDepart,
              topActif: !_delaiEcoule,
              attributionActive:
                  (!_delaiEcoule || _topsAttribuables) && !_saisieBloquee,
              dossardDisponible: !_parEquipes,
              onTop: _toper,
              onSupprimerTop: _supprimerTop,
              onDossard: _attribuerDossard,
            ),
            const SizedBox(height: 12),
          ],
          if (_relais)
            SaisieRelais(
              equipes: [
                for (final equipe in _equipes)
                  if (disponibles.any((i) => i.athlete.id == equipe.id)) equipe,
              ],
              passages: _passages,
              nomsAthletes: _nomsRelayeurs,
              heureDepart: _manche.heureDepart,
              active: _manche.estEnCours && !_delaiEcoule && !_operationEnCours,
              onPassage: _enregistrerPassage,
              onAnnuler: _annulerPassage,
            )
          else if (disponibles.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Text(
                  'Tous les participants possèdent déjà un résultat.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          else
            LayoutBuilder(
              builder: (context, contraintes) {
                final largeur = contraintes.maxWidth;
                final colonnes = largeur >= 800
                    ? 4
                    : largeur >= 520
                    ? 3
                    : 2;
                const espacement = 10.0;
                final largeurCarte =
                    (largeur - espacement * (colonnes - 1)) / colonnes;

                return Wrap(
                  spacing: espacement,
                  runSpacing: espacement,
                  children: disponibles.map((inscription) {
                    return SizedBox(
                      width: largeurCarte,
                      child: CarteParticipantArrivee(
                        inscription: inscription,
                        active:
                            _manche.estEnCours &&
                            (!_delaiEcoule || _topsAttribuables) &&
                            !_saisieBloquee,
                        onTap: () => _enregistrerArrivee(inscription.athlete),
                      ),
                    );
                  }).toList(),
                );
              },
            ),
          if (_manche.estEnCours && _mancheController.cycleAtomiqueDisponible)
            OutlinedButton.icon(
              onPressed: _operationEnCours || disponibles.isEmpty
                  ? null
                  : _declarerStatut,
              icon: const Icon(Icons.person_off_outlined),
              label: const Text('Abandon ou disqualification'),
            ),
          const SizedBox(height: 24),
          if (_manche.estTerminee) ...[
            OutlinedButton.icon(
              onPressed:
                  _operationEnCours ||
                      (widget.saisieDeleguee && _manche.resultatsPublies)
                  ? null
                  : _saisirManuellement,
              icon: const Icon(Icons.edit_note),
              label: const Text('Saisir un résultat manuel'),
            ),
            OutlinedButton.icon(
              onPressed:
                  _operationEnCours ||
                      !resultats.any((r) => r.estArrive) ||
                      (widget.saisieDeleguee && _manche.resultatsPublies)
                  ? null
                  : _ajusterTemps,
              icon: const Icon(Icons.tune),
              label: const Text('Pénalité ou bonus de temps'),
            ),
            Text(
              _manche.resultatsPublies
                  ? 'Classement publié.'
                  : _manche.resultatsValides
                  ? 'Classement validé, non publié.'
                  : 'Classement provisoire : vérifie puis valide les résultats.',
            ),
            if (!widget.saisieDeleguee &&
                _manche.validationRequise &&
                !_manche.resultatsValides)
              FilledButton.icon(
                onPressed: _operationEnCours ? null : _valider,
                icon: const Icon(Icons.fact_check_outlined),
                label: const Text('Valider le classement'),
              ),
            if (!widget.saisieDeleguee && _manche.peutPublierResultats)
              FilledButton.icon(
                onPressed: _operationEnCours ? null : _publier,
                icon: const Icon(Icons.publish),
                label: const Text('Publier le classement'),
              ),
          ] else
            const Text(
              'La saisie manuelle et les corrections sont disponibles une fois la manche terminée.',
            ),
          Text('Classement', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          if (resultats.isEmpty)
            const Text('Aucune arrivée enregistrée pour le moment.')
          else
            ...resultats.map(
              (resultat) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: CarteResultat(
                  resultat: resultat,
                  onCorriger:
                      _manche.estTerminee &&
                          !_operationEnCours &&
                          (!widget.saisieDeleguee || !_manche.resultatsPublies)
                      ? () => _editerResultat(
                          resultat.athlete,
                          resultat: resultat,
                        )
                      : null,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
