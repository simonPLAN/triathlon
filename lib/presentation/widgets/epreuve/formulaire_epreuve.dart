import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../domain/entities/mode_chrono_epreuve.dart';
import '../../../domain/entities/mode_classement_epreuve.dart';
import '../../../domain/entities/type_discipline.dart';
import '../../controllers/affiches_epreuve_controller.dart';
import '../../formatters/duree_manche.dart';
import '../../models/affiche_epreuve_en_attente.dart';
import 'selection_affiches_epreuve.dart';
import 'temps_manches_contre_la_montre.dart';

class DonneesFormulaireEpreuve {
  const DonneesFormulaireEpreuve({
    required this.discipline,
    required this.nom,
    required this.distanceMetres,
    required this.nombreManches,
    required this.ordre,
    required this.dureeLimiteSecondes,
    this.affiches = const [],
    this.modeChrono = ModeChronoEpreuve.delaiApresPremier,
    this.tempsManchesSecondes = const [],
    this.eliminationHorsTemps = false,
    this.modeClassement = ModeClassementEpreuve.points,
    this.relais = false,
  });

  final TypeDiscipline discipline;
  final String nom;
  final int distanceMetres;
  final int nombreManches;
  final int ordre;
  final int dureeLimiteSecondes;
  final List<AfficheEpreuveEnAttente> affiches;
  final ModeChronoEpreuve modeChrono;
  final List<int> tempsManchesSecondes;
  final bool eliminationHorsTemps;
  final ModeClassementEpreuve modeClassement;
  final bool relais;
}

class FormulaireEpreuve extends StatefulWidget {
  const FormulaireEpreuve({
    super.key,
    required this.onValider,
    this.disciplineInitiale = TypeDiscipline.natation,
    this.nomInitial = '',
    this.distanceInitiale,
    this.nombreManchesInitial = 1,
    this.ordreInitial = 1,
    this.dureeLimiteInitiale = 60,
    this.modeChronoInitial = ModeChronoEpreuve.delaiApresPremier,
    this.tempsManchesInitiaux = const [],
    this.eliminationInitiale = false,
    this.modeClassementInitial = ModeClassementEpreuve.points,
    this.relaisInitial = false,
    this.relaisDisponible = false,
    this.enregistrementEnCours = false,
    this.champsPrincipauxActifs = true,
    this.affichesController,
    this.libelleBouton = 'Créer l’épreuve',
  });

  final TypeDiscipline disciplineInitiale;
  final String nomInitial;
  final int? distanceInitiale;
  final int nombreManchesInitial;
  final int ordreInitial;
  final int dureeLimiteInitiale;
  final ModeChronoEpreuve modeChronoInitial;
  final List<int> tempsManchesInitiaux;
  final bool eliminationInitiale;
  final ModeClassementEpreuve modeClassementInitial;
  final bool relaisInitial;

  /// Le relais n'est proposé qu'en compétition par équipes.
  final bool relaisDisponible;

  final bool enregistrementEnCours;
  final bool champsPrincipauxActifs;
  final AffichesEpreuveController? affichesController;
  final String libelleBouton;

  final Future<void> Function(DonneesFormulaireEpreuve donnees) onValider;

  @override
  State<FormulaireEpreuve> createState() {
    return _FormulaireEpreuveState();
  }
}

class _FormulaireEpreuveState extends State<FormulaireEpreuve> {
  final _cleFormulaire = GlobalKey<FormState>();

  late final TextEditingController _nomController;
  late final TextEditingController _distanceController;
  late final TextEditingController _nombreManchesController;
  late final TextEditingController _ordreController;
  late final TextEditingController _dureeLimiteController;

  late TypeDiscipline _discipline;
  List<AfficheEpreuveEnAttente> _affiches = const [];

  late ModeChronoEpreuve _modeChrono;
  late bool _elimination;
  late ModeClassementEpreuve _modeClassement;
  late bool _relais;

  /// Contre la montre : un champ de temps par manche.
  final List<TextEditingController> _tempsControleurs = [];

  bool get _contreLaMontre => _modeChrono == ModeChronoEpreuve.contreLaMontre;

  @override
  void initState() {
    super.initState();

    _discipline = widget.disciplineInitiale;
    _modeChrono = widget.modeChronoInitial;
    _elimination = widget.eliminationInitiale;
    _modeClassement = widget.modeClassementInitial;
    _relais = widget.relaisInitial;
    for (final secondes in widget.tempsManchesInitiaux) {
      _tempsControleurs.add(
        TextEditingController(text: DureeManche.formater(secondes)),
      );
    }

    _nomController = TextEditingController(text: widget.nomInitial);

    _distanceController = TextEditingController(
      text: widget.distanceInitiale?.toString() ?? '',
    );

    _nombreManchesController = TextEditingController(
      text: widget.nombreManchesInitial.toString(),
    );

    _ordreController = TextEditingController(
      text: widget.ordreInitial.toString(),
    );

    _dureeLimiteController = TextEditingController(
      text: widget.dureeLimiteInitiale.toString(),
    );

    _synchroniserChampsTemps();
    _nombreManchesController.addListener(() {
      if (_synchroniserChampsTemps()) setState(() {});
    });
  }

  /// Garde autant de champs de temps que de manches. Un champ ajouté reprend
  /// le dernier temps saisi (ou le délai actuel). Retourne `true` si la liste
  /// a changé.
  bool _synchroniserChampsTemps() {
    final nombre = int.tryParse(_nombreManchesController.text.trim());
    if (nombre == null || nombre < 1 || nombre > 1000) return false;
    if (nombre == _tempsControleurs.length) return false;
    while (_tempsControleurs.length > nombre) {
      _tempsControleurs.removeLast().dispose();
    }
    while (_tempsControleurs.length < nombre) {
      final modele = _tempsControleurs.isEmpty
          ? DureeManche.formater(
              int.tryParse(_dureeLimiteController.text.trim()) ??
                  widget.dureeLimiteInitiale,
            )
          : _tempsControleurs.last.text;
      _tempsControleurs.add(TextEditingController(text: modele));
    }
    return true;
  }

  @override
  void dispose() {
    _nomController.dispose();
    _distanceController.dispose();
    _nombreManchesController.dispose();
    _ordreController.dispose();
    _dureeLimiteController.dispose();
    for (final controleur in _tempsControleurs) {
      controleur.dispose();
    }

    super.dispose();
  }

  Future<void> _valider() async {
    FocusScope.of(context).unfocus();

    final formulaireValide = _cleFormulaire.currentState?.validate() ?? false;

    if (!formulaireValide) {
      return;
    }

    final temps = _contreLaMontre
        ? List<int>.unmodifiable(
            _tempsControleurs.map((c) => DureeManche.analyser(c.text)!),
          )
        : const <int>[];

    final donnees = DonneesFormulaireEpreuve(
      discipline: _discipline,
      nom: _nomController.text.trim(),
      distanceMetres: int.parse(_distanceController.text),
      nombreManches: int.parse(_nombreManchesController.text),
      ordre: int.parse(_ordreController.text),
      // En contre la montre, le délai de l'épreuve est le temps de la manche 1.
      dureeLimiteSecondes: _contreLaMontre
          ? temps.first
          : int.parse(_dureeLimiteController.text),
      affiches: List.unmodifiable(_affiches),
      modeChrono: _modeChrono,
      tempsManchesSecondes: temps,
      eliminationHorsTemps: _contreLaMontre && _elimination,
      modeClassement: _modeClassement,
      relais: widget.relaisDisponible && _relais,
    );

    await widget.onValider(donnees);
  }

  String? _validerEntierPositif(String? valeur, String nomChamp) {
    final texte = valeur?.trim() ?? '';
    final nombre = int.tryParse(texte);

    if (texte.isEmpty) {
      return '$nomChamp est obligatoire.';
    }

    if (nombre == null) {
      return '$nomChamp doit être un nombre entier.';
    }

    if (nombre <= 0) {
      return '$nomChamp doit être supérieur à zéro.';
    }

    return null;
  }

  @override
  Widget build(BuildContext context) {
    final desactive = widget.enregistrementEnCours;
    final champsActifs = !desactive && widget.champsPrincipauxActifs;

    return Form(
      key: _cleFormulaire,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<TypeDiscipline>(
            initialValue: _discipline,
            decoration: const InputDecoration(
              labelText: 'Discipline',
              prefixIcon: Icon(Icons.sports_outlined),
              border: OutlineInputBorder(),
            ),
            items: TypeDiscipline.values.map((discipline) {
              return DropdownMenuItem<TypeDiscipline>(
                value: discipline,
                child: Text(_libelleDiscipline(discipline)),
              );
            }).toList(),
            onChanged: !champsActifs
                ? null
                : (discipline) {
                    if (discipline == null) {
                      return;
                    }

                    setState(() {
                      _discipline = discipline;
                    });

                    if (_nomController.text.trim().isEmpty) {
                      _nomController.text = _nomParDefaut(discipline);
                    }
                  },
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _nomController,
            enabled: champsActifs,
            textInputAction: TextInputAction.next,
            textCapitalization: TextCapitalization.sentences,
            maxLength: 100,
            decoration: const InputDecoration(
              labelText: 'Nom de l’épreuve',
              hintText: 'Exemple : Natation 100 m',
              prefixIcon: Icon(Icons.badge_outlined),
              border: OutlineInputBorder(),
            ),
            validator: (valeur) {
              final nom = valeur?.trim() ?? '';

              if (nom.isEmpty) {
                return 'Le nom de l’épreuve est obligatoire.';
              }

              if (nom.length < 3) {
                return 'Le nom doit contenir au moins 3 caractères.';
              }

              return null;
            },
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _distanceController,
            enabled: champsActifs,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.next,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
              labelText: 'Distance',
              hintText: 'Exemple : 100',
              suffixText: 'm',
              prefixIcon: Icon(Icons.straighten),
              border: OutlineInputBorder(),
            ),
            validator: (valeur) {
              return _validerEntierPositif(valeur, 'La distance');
            },
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _nombreManchesController,
            enabled: champsActifs,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.next,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
              labelText: 'Nombre de manches',
              hintText: 'Exemple : 4',
              prefixIcon: Icon(Icons.repeat),
              border: OutlineInputBorder(),
            ),
            validator: (valeur) {
              return _validerEntierPositif(valeur, 'Le nombre de manches');
            },
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _ordreController,
            enabled: champsActifs,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.next,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
              labelText: 'Ordre dans la compétition',
              hintText: 'Exemple : 1',
              prefixIcon: Icon(Icons.format_list_numbered),
              border: OutlineInputBorder(),
            ),
            validator: (valeur) {
              return _validerEntierPositif(valeur, 'L’ordre');
            },
          ),
          const SizedBox(height: 24),
          Text('Classement', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          SegmentedButton<ModeClassementEpreuve>(
            segments: [
              for (final mode in ModeClassementEpreuve.values)
                ButtonSegment(
                  value: mode,
                  label: Text(mode.libelle),
                  icon: Icon(
                    mode == ModeClassementEpreuve.tempsCumule
                        ? Icons.more_time
                        : Icons.emoji_events_outlined,
                  ),
                ),
            ],
            selected: {_modeClassement},
            onSelectionChanged: !champsActifs
                ? null
                : (choix) => setState(() => _modeClassement = choix.first),
          ),
          const SizedBox(height: 8),
          Text(
            _modeClassement.description,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (widget.relaisDisponible)
            SwitchListTile(
              key: const Key('interrupteur-relais'),
              contentPadding: EdgeInsets.zero,
              value: _relais,
              onChanged: !champsActifs
                  ? null
                  : (valeur) => setState(() => _relais = valeur),
              title: const Text('Relais'),
              subtitle: Text(
                _relais
                    ? 'Chaque membre de l’équipe fait un relais à tour de rôle ; l’équipe arrive avec son dernier relayeur.'
                    : 'Toute l’équipe court ensemble : une seule arrivée par équipe.',
              ),
            ),
          const SizedBox(height: 24),
          Text('Chronométrage', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          SegmentedButton<ModeChronoEpreuve>(
            segments: [
              for (final mode in ModeChronoEpreuve.values)
                ButtonSegment(
                  value: mode,
                  label: Text(mode.libelle),
                  icon: Icon(
                    mode == ModeChronoEpreuve.contreLaMontre
                        ? Icons.timer_outlined
                        : Icons.flag_outlined,
                  ),
                ),
            ],
            selected: {_modeChrono},
            onSelectionChanged: !champsActifs
                ? null
                : (choix) => setState(() => _modeChrono = choix.first),
          ),
          const SizedBox(height: 8),
          Text(
            _modeChrono.description,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          if (_contreLaMontre) ...[
            TempsManchesContreLaMontre(
              controleurs: _tempsControleurs,
              actif: champsActifs,
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _elimination,
              onChanged: !champsActifs
                  ? null
                  : (valeur) => setState(() => _elimination = valeur),
              title: const Text('Éliminer les participants hors temps'),
              subtitle: Text(
                _elimination
                    ? 'Un participant hors temps, qui abandonne ou est disqualifié ne court plus les manches suivantes.'
                    : 'Un participant hors temps marque 0 point mais court la manche suivante.',
              ),
            ),
          ] else
            TextFormField(
              controller: _dureeLimiteController,
              enabled: champsActifs,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onFieldSubmitted: (_) {
                if (!desactive) {
                  _valider();
                }
              },
              decoration: const InputDecoration(
                labelText: 'Durée limite après le premier',
                hintText: 'Exemple : 60',
                suffixText: 'secondes',
                prefixIcon: Icon(Icons.timer_outlined),
                border: OutlineInputBorder(),
              ),
              validator: (valeur) {
                return _validerEntierPositif(valeur, 'La durée limite');
              },
            ),
          if (widget.affichesController != null) ...[
            const SizedBox(height: 24),
            SelectionAffichesEpreuve(
              controller: widget.affichesController!,
              valeurs: _affiches,
              active: !desactive,
              onChanged: (valeurs) => setState(() => _affiches = valeurs),
            ),
          ],
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: desactive ? null : _valider,
            icon: desactive
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.save_outlined),
            label: Text(desactive ? 'Enregistrement...' : widget.libelleBouton),
          ),
        ],
      ),
    );
  }

  String _libelleDiscipline(TypeDiscipline discipline) {
    switch (discipline) {
      case TypeDiscipline.natation:
        return 'Natation';

      case TypeDiscipline.velo:
        return 'Vélo';

      case TypeDiscipline.courseAPied:
        return 'Course à pied';
    }
  }

  String _nomParDefaut(TypeDiscipline discipline) {
    switch (discipline) {
      case TypeDiscipline.natation:
        return 'Natation';

      case TypeDiscipline.velo:
        return 'Vélo';

      case TypeDiscipline.courseAPied:
        return 'Course à pied';
    }
  }
}
