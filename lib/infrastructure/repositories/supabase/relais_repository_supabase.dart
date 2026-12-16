import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../domain/entities/passage_relais.dart';
import '../../../domain/ports/relais_repository.dart';

class RelaisRepositorySupabase implements RelaisRepository {
  RelaisRepositorySupabase(this._client);

  final SupabaseClient _client;

  @override
  Future<List<PassageRelais>> lister(String mancheId) async {
    try {
      final lignes = await _client
          .from('passages_relais')
          .select('manche_id,equipe_id,athlete_id,numero_relais,heure_passage')
          .eq('manche_id', mancheId)
          .order('numero_relais');
      return (lignes as List)
          .map((ligne) => lire(Map<String, dynamic>.from(ligne as Map)))
          .toList(growable: false);
    } on PostgrestException catch (exception) {
      throw StateError(
        'Impossible de charger les relais : ${exception.message}',
      );
    }
  }

  @override
  Future<SaisiePassageRelais> enregistrer({
    required String mancheId,
    required String athleteId,
    required DateTime heurePassage,
  }) async {
    try {
      final reponse = Map<String, dynamic>.from(
        await _client.rpc(
          'enregistrer_passage_relais',
          params: {
            'p_manche_id': mancheId,
            'p_athlete_id': athleteId,
            'p_heure_passage': heurePassage.toUtc().toIso8601String(),
          },
        ) as Map,
      );
      return SaisiePassageRelais(
        passage: lire(Map<String, dynamic>.from(reponse['passage'] as Map)),
        nombreRelayeurs: (reponse['nombre_relayeurs'] as num).toInt(),
        equipeTerminee: reponse['equipe_terminee'] as bool? ?? false,
      );
    } on PostgrestException catch (exception) {
      throw StateError(exception.message);
    }
  }

  @override
  Future<void> annuler({
    required String mancheId,
    required String athleteId,
  }) async {
    try {
      await _client.rpc(
        'annuler_passage_relais',
        params: {'p_manche_id': mancheId, 'p_athlete_id': athleteId},
      );
    } on PostgrestException catch (exception) {
      throw StateError(exception.message);
    }
  }

  static PassageRelais lire(Map<String, dynamic> ligne) => PassageRelais(
    mancheId: ligne['manche_id'] as String,
    equipeId: ligne['equipe_id'] as String,
    athleteId: ligne['athlete_id'] as String,
    numeroRelais: (ligne['numero_relais'] as num).toInt(),
    heurePassage: DateTime.parse(ligne['heure_passage'] as String).toLocal(),
  );
}
