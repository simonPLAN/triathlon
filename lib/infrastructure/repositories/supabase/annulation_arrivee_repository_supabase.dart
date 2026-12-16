import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../domain/erreurs/connexion_indisponible.dart';
import '../../../domain/ports/annulation_arrivee_repository.dart';

class AnnulationArriveeRepositorySupabase
    implements AnnulationArriveeRepository {
  AnnulationArriveeRepositorySupabase(this._client);

  final SupabaseClient _client;

  @override
  Future<DateTime> annulerDerniere({
    required String mancheId,
    required String resultatId,
  }) async {
    try {
      final heure = await _client.rpc(
        'annuler_derniere_arrivee',
        params: {'p_manche_id': mancheId, 'p_resultat_id': resultatId},
      );
      return DateTime.parse(heure as String).toLocal();
    } on PostgrestException catch (exception) {
      throw StateError(exception.message);
    } on Exception {
      throw const ConnexionIndisponible();
    }
  }
}
