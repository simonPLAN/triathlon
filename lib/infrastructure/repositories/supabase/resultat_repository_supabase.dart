import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../domain/erreurs/connexion_indisponible.dart';

import '../../mappers/resultat_supabase_mapper.dart';
import '../../../domain/entities/resultat.dart';
import '../../../domain/entities/statut_resultat.dart';
import '../../../domain/ports/resultat_repository.dart';

class ResultatRepositorySupabase implements ResultatRepository {
  ResultatRepositorySupabase(this._client);

  final SupabaseClient _client;

  static const String _nomTable = 'resultats';

  static const String _selectionComplete = '''
    id,
    manche_id,
    athlete_id,
    equipe_id,
    position,
    points,
    heure_arrivee,
    temps_total_millisecondes,
    ecart_premier_millisecondes,
    statut,
    commentaire,
    date_publication,
    date_creation,
    date_modification,
    profils!resultats_athlete_id_fkey (
      id,
      pseudo
    ),
    equipes!resultats_equipe_id_fkey (
      id,
      nom
    )
  ''';

  @override
  Future<List<Resultat>> obtenirParManche(String mancheId) async {
    final idNettoye = mancheId.trim();

    if (idNettoye.isEmpty) {
      throw ArgumentError('L’identifiant de la manche est obligatoire.');
    }

    try {
      final donnees = await _client
          .from(_nomTable)
          .select(_selectionComplete)
          .eq('manche_id', idNettoye)
          .order('position', ascending: true, nullsFirst: false);

      return donnees
          .map<Resultat>(ResultatSupabaseMapper.lire)
          .toList(growable: false);
    } on PostgrestException catch (exception) {
      throw Exception(
        'Impossible de charger les résultats : '
        '${exception.message}',
      );
    } on FormatException {
      rethrow;
    } on Exception {
      throw const ConnexionIndisponible();
    }
  }

  @override
  Future<Resultat?> obtenirParAthleteEtManche({
    required String mancheId,
    required String athleteId,
  }) async {
    final mancheIdNettoye = mancheId.trim();
    final athleteIdNettoye = athleteId.trim();

    if (mancheIdNettoye.isEmpty) {
      throw ArgumentError('L’identifiant de la manche est obligatoire.');
    }

    if (athleteIdNettoye.isEmpty) {
      throw ArgumentError('L’identifiant de l’athlète est obligatoire.');
    }

    try {
      final donnees = await _client
          .from(_nomTable)
          .select(_selectionComplete)
          .eq('manche_id', mancheIdNettoye)
          // L'identifiant peut être celui d'un athlète ou d'une équipe.
          .or('athlete_id.eq.$athleteIdNettoye,equipe_id.eq.$athleteIdNettoye')
          .maybeSingle();

      if (donnees == null) {
        return null;
      }

      return ResultatSupabaseMapper.lire(donnees);
    } on PostgrestException catch (exception) {
      throw Exception(
        'Impossible de vérifier le résultat : '
        '${exception.message}',
      );
    } on FormatException {
      rethrow;
    } on Exception {
      throw const ConnexionIndisponible();
    }
  }

  @override
  Future<Resultat> enregistrer(Resultat resultat) async {
    try {
      final Map<String, dynamic> donnees;
      if (resultat.estArrive) {
        final parEquipe = resultat.athlete.estEquipe;
        final reponse = await _client.rpc(
          parEquipe
              ? 'enregistrer_arrivee_equipe_atomique'
              : 'enregistrer_arrivee_atomique',
          params: {
            'p_manche_id': resultat.mancheId,
            parEquipe ? 'p_equipe_id' : 'p_athlete_id': resultat.athlete.id,
            'p_heure_arrivee': resultat.heureArrivee?.toUtc().toIso8601String(),
          },
        );
        donnees = Map<String, dynamic>.from(reponse as Map);
      } else {
        donnees = await _client
            .from(_nomTable)
            .insert(_convertirPourCreation(resultat))
            .select(_selectionComplete)
            .single();
      }

      return ResultatSupabaseMapper.lire(donnees);
    } on PostgrestException catch (exception) {
      throw Exception(_traduireErreurSupabase(exception));
    } on FormatException {
      rethrow;
    } on Exception {
      throw const ConnexionIndisponible();
    }
  }

  @override
  Future<Resultat> modifier(Resultat resultat) async {
    final idNettoye = resultat.id.trim();

    if (idNettoye.isEmpty) {
      throw ArgumentError('L’identifiant du résultat est obligatoire.');
    }

    try {
      final donnees = await _client
          .from(_nomTable)
          .update(_convertirPourModification(resultat))
          .eq('id', idNettoye)
          .select(_selectionComplete)
          .single();

      return ResultatSupabaseMapper.lire(donnees);
    } on PostgrestException catch (exception) {
      throw Exception(_traduireErreurSupabase(exception));
    }
  }

  @override
  Future<List<Resultat>> enregistrerPlusieurs(List<Resultat> resultats) async {
    if (resultats.isEmpty) {
      return const [];
    }

    final mancheId = resultats.first.mancheId;

    final memeManche = resultats.every(
      (resultat) => resultat.mancheId == mancheId,
    );

    if (!memeManche) {
      throw ArgumentError(
        'Tous les résultats doivent appartenir '
        'à la même manche.',
      );
    }

    try {
      final valeurs = resultats
          .map(_convertirPourCreation)
          .toList(growable: false);

      final donnees = await _client
          .from(_nomTable)
          .insert(valeurs)
          .select(_selectionComplete);

      final resultatsCrees = donnees
          .map<Resultat>(ResultatSupabaseMapper.lire)
          .toList(growable: false);

      resultatsCrees.sort(_comparerResultats);

      return List.unmodifiable(resultatsCrees);
    } on PostgrestException catch (exception) {
      throw Exception(_traduireErreurSupabase(exception));
    }
  }

  @override
  Future<void> supprimer(String resultatId) async {
    final idNettoye = resultatId.trim();

    if (idNettoye.isEmpty) {
      throw ArgumentError('L’identifiant du résultat est obligatoire.');
    }

    try {
      await _client.from(_nomTable).delete().eq('id', idNettoye);
    } on PostgrestException catch (exception) {
      throw Exception(
        'Impossible de supprimer le résultat : '
        '${exception.message}',
      );
    }
  }

  Map<String, dynamic> _convertirPourCreation(Resultat resultat) {
    return {
      'manche_id': resultat.mancheId,
      'athlete_id': resultat.athlete.estEquipe ? null : resultat.athlete.id,
      'equipe_id': resultat.athlete.estEquipe ? resultat.athlete.id : null,
      'position': resultat.position,
      'points': resultat.points,
      'heure_arrivee': resultat.heureArrivee?.toUtc().toIso8601String(),
      'temps_total_millisecondes': resultat.tempsTotalMillisecondes,
      'ecart_premier_millisecondes': resultat.ecartPremierMillisecondes,
      'statut': _convertirStatutPourSupabase(resultat.statut),
      'commentaire': resultat.commentaire,
      'date_publication': resultat.datePublication?.toUtc().toIso8601String(),
    };
  }

  Map<String, dynamic> _convertirPourModification(Resultat resultat) {
    return {
      'position': resultat.position,
      'points': resultat.points,
      'heure_arrivee': resultat.heureArrivee?.toUtc().toIso8601String(),
      'temps_total_millisecondes': resultat.tempsTotalMillisecondes,
      'ecart_premier_millisecondes': resultat.ecartPremierMillisecondes,
      'statut': _convertirStatutPourSupabase(resultat.statut),
      'commentaire': resultat.commentaire,
      'date_publication': resultat.datePublication?.toUtc().toIso8601String(),
    };
  }

  String _convertirStatutPourSupabase(StatutResultat statut) {
    switch (statut) {
      case StatutResultat.arrive:
        return 'arrive';

      case StatutResultat.horsDelai:
        return 'hors_delai';

      case StatutResultat.abandon:
        return 'abandon';

      case StatutResultat.disqualifie:
        return 'disqualifie';
    }
  }

  int _comparerResultats(Resultat resultatA, Resultat resultatB) {
    final positionA = resultatA.position;
    final positionB = resultatB.position;

    if (positionA != null && positionB == null) {
      return -1;
    }

    if (positionA == null && positionB != null) {
      return 1;
    }

    if (positionA != null && positionB != null) {
      return positionA.compareTo(positionB);
    }

    return resultatA.athlete.nomComplet.toLowerCase().compareTo(
      resultatB.athlete.nomComplet.toLowerCase(),
    );
  }

  String _traduireErreurSupabase(PostgrestException exception) {
    final details = '${exception.message} ${exception.details}'.toLowerCase();

    if (exception.code == '23505') {
      if (details.contains('equipe_id')) {
        return 'Un résultat existe déjà pour cette équipe '
            'dans cette manche.';
      }

      if (details.contains('athlete_id')) {
        return 'Un résultat existe déjà pour cet athlète '
            'dans cette manche.';
      }

      if (details.contains('position')) {
        return 'Cette position est déjà attribuée '
            'dans la manche.';
      }

      return 'Ce résultat existe déjà.';
    }

    if (exception.code == '23503') {
      return 'La manche ou l’athlète est introuvable.';
    }

    if (exception.code == '23514') {
      return 'Les données du résultat sont invalides.';
    }

    if (exception.code == '42501') {
      return 'Tu n’as pas l’autorisation '
          'de modifier ces résultats.';
    }

    return 'Opération impossible sur le résultat : '
        '${exception.message}';
  }
}
