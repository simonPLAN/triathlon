import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../domain/entities/equipe.dart';
import '../../../domain/ports/equipe_repository.dart';

class EquipeRepositorySupabase implements EquipeRepository {
  EquipeRepositorySupabase(this._client);

  final SupabaseClient _client;

  @override
  Future<List<Equipe>> lister(String competitionId) async {
    try {
      final lignes = await _client
          .from('equipes')
          .select(
            'id,competition_id,nom,'
            'equipe_membres!equipe_membres_equipe_fkey(athlete_id)',
          )
          .eq('competition_id', competitionId)
          .order('nom');
      return (lignes as List)
          .map((element) {
            final ligne = Map<String, dynamic>.from(element as Map);
            final membres = ligne['equipe_membres'] as List? ?? const [];
            return Equipe(
              id: ligne['id'] as String,
              competitionId: ligne['competition_id'] as String,
              nom: ligne['nom'] as String,
              athleteIds: membres.map(
                (membre) => (membre as Map)['athlete_id'] as String,
              ),
            );
          })
          .toList(growable: false);
    } on PostgrestException catch (exception) {
      throw StateError(
        'Impossible de charger les équipes : ${exception.message}',
      );
    }
  }

  @override
  Future<Equipe> enregistrer({
    required String competitionId,
    String? id,
    required String nom,
    required List<String> athleteIds,
  }) async {
    try {
      final resultat = await _client.rpc(
        'enregistrer_equipe',
        params: {
          'p_competition_id': competitionId,
          'p_equipe_id': id,
          'p_nom': nom,
          'p_athlete_ids': athleteIds,
        },
      );
      final ligne = Map<String, dynamic>.from(resultat as Map);
      return Equipe(
        id: ligne['id'] as String,
        competitionId: ligne['competition_id'] as String,
        nom: ligne['nom'] as String,
        athleteIds: (ligne['athlete_ids'] as List).cast<String>(),
      );
    } on PostgrestException catch (exception) {
      if (exception.code == '23505' &&
          exception.message.contains('equipes_competition_nom_unique')) {
        throw StateError('Une équipe porte déjà ce nom dans la compétition.');
      }
      throw StateError(exception.message);
    }
  }

  @override
  Future<void> supprimer(String id) async {
    try {
      await _client.rpc('supprimer_equipe', params: {'p_equipe_id': id});
    } on PostgrestException catch (exception) {
      throw StateError(exception.message);
    }
  }
}
