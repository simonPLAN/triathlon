import 'package:flutter/material.dart';

import '../../../domain/entities/equipe.dart';
import '../../../domain/entities/manche.dart';
import 'configurer_participants_dialog.dart';

/// Choix des équipes qui prennent le départ d'une manche, dans l'ordre.
///
/// Renvoie une [ConfigurationParticipants] dont `athleteIds` contient les
/// identifiants des équipes (le nom est conservé pour la compatibilité).
class ConfigurerEquipesDialog extends StatefulWidget {
  const ConfigurerEquipesDialog({
    super.key,
    required this.manche,
    required this.equipes,
    required this.dureeParDefaut,
  });

  final Manche manche;
  final List<Equipe> equipes;
  final int dureeParDefaut;

  @override
  State<ConfigurerEquipesDialog> createState() =>
      _ConfigurerEquipesDialogState();
}

class _ConfigurerEquipesDialogState extends State<ConfigurerEquipesDialog> {
  late final TextEditingController _delai;
  late List<String> _selection;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    final ids = widget.equipes.map((e) => e.id).toSet();
    _selection = widget.manche.participantsParEquipes
        ? widget.manche.participantsAthleteIds.where(ids.contains).toList()
        : <String>[];
    _delai = TextEditingController(
      text: '${widget.manche.dureeLimiteSecondes ?? widget.dureeParDefaut}',
    );
  }

  @override
  void dispose() {
    _delai.dispose();
    super.dispose();
  }

  void _deplacer(int origine, int destination) {
    if (destination < 0 || destination >= _selection.length) return;
    setState(() {
      final id = _selection.removeAt(origine);
      _selection.insert(destination, id);
    });
  }

  void _enregistrer() {
    final duree = int.tryParse(_delai.text);
    if (_selection.isEmpty || duree == null || duree < 1 || duree > 86400) {
      setState(
        () => _erreur = 'Sélectionne au moins une équipe et un délai de 1 à 86400 secondes.',
      );
      return;
    }
    Navigator.of(context)
        .pop(ConfigurationParticipants(List.unmodifiable(_selection), duree));
  }

  @override
  Widget build(BuildContext context) {
    final parId = {for (final equipe in widget.equipes) equipe.id: equipe};
    final ids = [
      ..._selection,
      ...parId.keys.where((id) => !_selection.contains(id)),
    ];

    return AlertDialog(
      title: const Text('Équipes et ordre de départ'),
      content: SizedBox(
        width: 560,
        child: ListView(
          shrinkWrap: true,
          children: [
            Text(
              '${_selection.length} équipe(s) sélectionnée(s) '
              'sur ${parId.length}',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _delai,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Délai après la première arrivée (secondes)',
              ),
            ),
            Wrap(
              children: [
                TextButton(
                  onPressed: () =>
                      setState(() => _selection = parId.keys.toList()),
                  child: const Text('Tout sélectionner'),
                ),
                TextButton(
                  onPressed: () => setState(() => _selection = []),
                  child: const Text('Tout désélectionner'),
                ),
              ],
            ),
            const Text(
              'Chaque équipe arrive une seule fois : son arrivée, '
              'sa place et ses points sont ceux de toute l’équipe.',
            ),
            if (_erreur != null)
              Text(
                _erreur!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (parId.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  'Aucune équipe. Crée des équipes depuis la compétition '
                  'avant de configurer la manche.',
                ),
              ),
            for (final id in ids) _ligneEquipe(parId[id]!),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Retour'),
        ),
        FilledButton(
          onPressed: parId.isEmpty ? null : _enregistrer,
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }

  Widget _ligneEquipe(Equipe equipe) {
    final position = _selection.indexOf(equipe.id);
    return CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      value: position >= 0,
      title: Text(equipe.nom),
      subtitle: position < 0
          ? Text('${equipe.nombreMembres} membre(s) · non sélectionnée')
          : Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '${equipe.nombreMembres} membre(s) · '
                  'Départ ${position + 1}',
                ),
                IconButton(
                  tooltip: 'Avancer dans l’ordre de départ',
                  onPressed: position > 0
                      ? () => _deplacer(position, position - 1)
                      : null,
                  icon: const Icon(Icons.arrow_upward),
                ),
                IconButton(
                  tooltip: 'Reculer dans l’ordre de départ',
                  onPressed: position < _selection.length - 1
                      ? () => _deplacer(position, position + 1)
                      : null,
                  icon: const Icon(Icons.arrow_downward),
                ),
              ],
            ),
      onChanged: (value) => setState(() {
        _erreur = null;
        if (value == true) {
          _selection.add(equipe.id);
        } else {
          _selection.remove(equipe.id);
        }
      }),
    );
  }
}
