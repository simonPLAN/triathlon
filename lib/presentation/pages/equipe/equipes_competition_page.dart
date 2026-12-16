import 'package:flutter/material.dart';

import '../../../application/use_cases/equipe/gerer_equipes.dart';
import '../../../domain/entities/athlete.dart';
import '../../../domain/entities/competition.dart';
import '../../../domain/entities/equipe.dart';
import '../../widgets/commun/etat_vide.dart';
import '../../widgets/commun/message_erreur.dart';

/// Équipes d'une compétition en mode équipe : le coach les crée, les nomme,
/// choisit leurs membres parmi les athlètes inscrits, puis les modifie.
class EquipesCompetitionPage extends StatefulWidget {
  const EquipesCompetitionPage({
    super.key,
    required this.competition,
    required this.gererEquipes,
    required this.chargerAthletes,
  });

  final Competition competition;
  final GererEquipes gererEquipes;

  /// Athlètes inscrits à la compétition (candidats aux équipes).
  final Future<List<Athlete>> Function() chargerAthletes;

  @override
  State<EquipesCompetitionPage> createState() => _EquipesCompetitionPageState();
}

class _EquipesCompetitionPageState extends State<EquipesCompetitionPage> {
  List<Equipe> _equipes = const [];
  List<Athlete> _athletes = const [];
  bool _chargement = true;
  String? _erreur;

  bool get _modifiable =>
      widget.competition.estBrouillon || widget.competition.estOuverte;

  Set<String> get _athleteIdsEnEquipe => {
    for (final equipe in _equipes) ...equipe.athleteIds,
  };

  List<Athlete> get _athletesSansEquipe {
    final pris = _athleteIdsEnEquipe;
    return _athletes
        .where((athlete) => !pris.contains(athlete.id))
        .toList(growable: false);
  }

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    setState(() {
      _chargement = true;
      _erreur = null;
    });
    try {
      final equipes = await widget.gererEquipes.lister(widget.competition.id);
      final athletes = await widget.chargerAthletes();
      if (!mounted) return;
      setState(() {
        _equipes = [...equipes]
          ..sort((a, b) => a.nom.toLowerCase().compareTo(b.nom.toLowerCase()));
        _athletes = athletes;
      });
    } catch (exception) {
      if (mounted) setState(() => _erreur = _message(exception));
    } finally {
      if (mounted) setState(() => _chargement = false);
    }
  }

  String _message(Object exception) {
    return exception
        .toString()
        .replaceFirst('Bad state: ', '')
        .replaceFirst('Invalid argument(s): ', '')
        .replaceFirst('Exception: ', '');
  }

  String _pseudo(String athleteId) {
    for (final athlete in _athletes) {
      if (athlete.id == athleteId) return athlete.pseudo;
    }
    return 'Athlète';
  }

  Future<void> _editer([Equipe? equipe]) async {
    final candidats = [
      ..._athletesSansEquipe,
      ..._athletes.where((athlete) => equipe?.contient(athlete.id) ?? false),
    ];
    final saisie = await showDialog<_SaisieEquipe>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _EquipeDialog(
        equipe: equipe,
        athletes: candidats,
        tailleMax: widget.competition.tailleEquipeMax,
      ),
    );
    if (saisie == null || !mounted) return;
    try {
      await widget.gererEquipes.enregistrer(
        competition: widget.competition,
        id: equipe?.id,
        nom: saisie.nom,
        athleteIds: saisie.athleteIds,
      );
      await _charger();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(equipe == null ? 'Équipe créée.' : 'Équipe modifiée.'),
        ),
      );
    } catch (exception) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(_message(exception))));
    }
  }

  Future<void> _supprimer(Equipe equipe) async {
    final confirme = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Supprimer cette équipe ?'),
        content: Text(
          'L’équipe « ${equipe.nom} » sera supprimée. Les athlètes restent '
          'inscrits à la compétition.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirme != true || !mounted) return;
    try {
      await widget.gererEquipes.supprimer(
        competition: widget.competition,
        equipeId: equipe.id,
      );
      await _charger();
    } catch (exception) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(_message(exception))));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Équipes'),
      actions: [
        IconButton(
          tooltip: 'Actualiser',
          onPressed: _chargement ? null : _charger,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    floatingActionButton: _modifiable && _athletesSansEquipe.isNotEmpty
        ? FloatingActionButton.extended(
            onPressed: () => _editer(),
            icon: const Icon(Icons.group_add_outlined),
            label: const Text('Créer une équipe'),
          )
        : null,
    body: SafeArea(child: _contenu()),
  );

  Widget _contenu() {
    if (_chargement && _equipes.isEmpty && _athletes.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_erreur != null && _equipes.isEmpty && _athletes.isEmpty) {
      return MessageErreur(
        titre: 'Équipes indisponibles',
        message: _erreur!,
        onReessayer: _charger,
      );
    }
    if (_athletes.isEmpty) {
      return const EtatVide(
        titre: 'Aucun athlète inscrit',
        description:
            'Inscris d’abord des athlètes à la compétition pour pouvoir '
            'former des équipes.',
        icone: Icons.groups_outlined,
      );
    }
    if (_equipes.isEmpty) {
      return EtatVide(
        titre: 'Aucune équipe',
        description:
            'Crée une équipe, donne-lui un nom et choisis ses membres parmi '
            'les athlètes inscrits.',
        icone: Icons.group_work_outlined,
        libelleAction: _modifiable ? 'Créer une équipe' : null,
        onAction: _modifiable ? () => _editer() : null,
      );
    }

    final sansEquipe = _athletesSansEquipe;
    final tailleMax = widget.competition.tailleEquipeMax;
    return RefreshIndicator(
      onRefresh: _charger,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.info_outline),
              title: Text(
                '${_equipes.length} équipe(s) · '
                '${_athletes.length - sansEquipe.length}/${_athletes.length} '
                'athlète(s) répartis',
              ),
              subtitle: tailleMax == null
                  ? null
                  : Text('Taille maximale d’une équipe : $tailleMax'),
            ),
          ),
          const SizedBox(height: 12),
          for (final equipe in _equipes)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _CarteEquipe(
                equipe: equipe,
                noms: (equipe.athleteIds.map(_pseudo).toList()
                  ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()))),
                modifiable: _modifiable,
                onModifier: () => _editer(equipe),
                onSupprimer: () => _supprimer(equipe),
              ),
            ),
          if (sansEquipe.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Sans équipe (${sansEquipe.length})',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final athlete in sansEquipe)
                  Chip(label: Text(athlete.pseudo)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _CarteEquipe extends StatelessWidget {
  const _CarteEquipe({
    required this.equipe,
    required this.noms,
    required this.modifiable,
    required this.onModifier,
    required this.onSupprimer,
  });

  final Equipe equipe;
  final List<String> noms;
  final bool modifiable;
  final VoidCallback onModifier;
  final VoidCallback onSupprimer;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.groups_outlined)),
        title: Text(equipe.nom),
        subtitle: Text(
          '${equipe.nombreMembres} membre(s) : ${noms.join(', ')}',
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
        ),
        onTap: modifiable ? onModifier : null,
        trailing: modifiable
            ? PopupMenuButton<String>(
                onSelected: (action) {
                  if (action == 'modifier') onModifier();
                  if (action == 'supprimer') onSupprimer();
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'modifier', child: Text('Modifier')),
                  PopupMenuItem(value: 'supprimer', child: Text('Supprimer')),
                ],
              )
            : null,
      ),
    );
  }
}

class _SaisieEquipe {
  const _SaisieEquipe(this.nom, this.athleteIds);

  final String nom;
  final List<String> athleteIds;
}

class _EquipeDialog extends StatefulWidget {
  const _EquipeDialog({
    required this.equipe,
    required this.athletes,
    required this.tailleMax,
  });

  final Equipe? equipe;
  final List<Athlete> athletes;
  final int? tailleMax;

  @override
  State<_EquipeDialog> createState() => _EquipeDialogState();
}

class _EquipeDialogState extends State<_EquipeDialog> {
  late final TextEditingController _nom;
  late final Set<String> _selection;

  @override
  void initState() {
    super.initState();
    _nom = TextEditingController(text: widget.equipe?.nom);
    _selection = {...?widget.equipe?.athleteIds};
  }

  @override
  void dispose() {
    _nom.dispose();
    super.dispose();
  }

  bool get _complete {
    final max = widget.tailleMax;
    return max != null && _selection.length >= max;
  }

  bool get _valide =>
      _nom.text.trim().length >= GererEquipes.longueurNomMinimale &&
      _nom.text.trim().length <= GererEquipes.longueurNomMaximale &&
      _selection.isNotEmpty;

  void _valider() {
    if (!_valide) return;
    Navigator.pop(
      context,
      _SaisieEquipe(_nom.text.trim(), _selection.toList(growable: false)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final athletes = [
      ...widget.athletes,
    ]..sort((a, b) => a.pseudo.toLowerCase().compareTo(b.pseudo.toLowerCase()));
    final max = widget.tailleMax;
    return AlertDialog(
      title: Text(
        widget.equipe == null ? 'Créer une équipe' : 'Modifier l’équipe',
      ),
      content: SizedBox(
        width: 520,
        child: ListView(
          shrinkWrap: true,
          children: [
            TextField(
              controller: _nom,
              maxLength: GererEquipes.longueurNomMaximale,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Nom de l’équipe'),
              onChanged: (_) => setState(() {}),
            ),
            Text(
              max == null
                  ? '${_selection.length} athlète(s) sélectionné(s)'
                  : '${_selection.length} / $max athlète(s) sélectionné(s)',
            ),
            const SizedBox(height: 8),
            for (final athlete in athletes)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _selection.contains(athlete.id),
                title: Text(athlete.pseudo),
                onChanged: !_selection.contains(athlete.id) && _complete
                    ? null
                    : (selectionne) => setState(() {
                        if (selectionne == true) {
                          _selection.add(athlete.id);
                        } else {
                          _selection.remove(athlete.id);
                        }
                      }),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: _valide ? _valider : null,
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}
