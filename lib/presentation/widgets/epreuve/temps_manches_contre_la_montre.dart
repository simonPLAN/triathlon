import 'package:flutter/material.dart';

import '../../formatters/duree_manche.dart';

/// Saisie des temps d'une épreuve contre la montre : un champ par manche,
/// avec un remplissage rapide « temps de départ − écart par manche ».
///
/// Les champs font partie du `Form` parent et sont validés avec lui.
class TempsManchesContreLaMontre extends StatefulWidget {
  const TempsManchesContreLaMontre({
    super.key,
    required this.controleurs,
    required this.actif,
  });

  /// Un contrôleur par manche, dans l'ordre des numéros (géré par le parent).
  final List<TextEditingController> controleurs;
  final bool actif;

  /// Validation commune d'un temps saisi.
  static String? valider(String? valeur) {
    final secondes = DureeManche.analyser(valeur ?? '');
    if (secondes == null) return 'Format attendu : 2:00 ou 120';
    if (secondes < 1 || secondes > 86400) return 'Entre 0:01 et 24 h';
    return null;
  }

  @override
  State<TempsManchesContreLaMontre> createState() =>
      _TempsManchesContreLaMontreState();
}

class _TempsManchesContreLaMontreState
    extends State<TempsManchesContreLaMontre> {
  final _depart = TextEditingController(text: '2:00');
  final _ecart = TextEditingController(text: '5');
  final _minimum = TextEditingController(text: '0:30');
  String? _erreurRemplissage;

  @override
  void dispose() {
    _depart.dispose();
    _ecart.dispose();
    _minimum.dispose();
    super.dispose();
  }

  void _remplir() {
    final depart = DureeManche.analyser(_depart.text);
    final ecart = int.tryParse(_ecart.text.trim());
    final minimum = DureeManche.analyser(_minimum.text) ?? 1;
    if (depart == null || depart < 1 || ecart == null || ecart < 0) {
      setState(() {
        _erreurRemplissage =
            'Indique un temps de départ (ex. 2:00) et un écart en secondes.';
      });
      return;
    }
    setState(() => _erreurRemplissage = null);
    for (var index = 0; index < widget.controleurs.length; index++) {
      final secondes = (depart - ecart * index).clamp(
        minimum.clamp(1, depart),
        depart,
      );
      widget.controleurs[index].text = DureeManche.formater(secondes);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Remplissage rapide', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _ChampCourt(
              controleur: _depart,
              libelle: 'Départ',
              actif: widget.actif,
            ),
            _ChampCourt(
              controleur: _ecart,
              libelle: '− par manche (s)',
              actif: widget.actif,
            ),
            _ChampCourt(
              controleur: _minimum,
              libelle: 'Minimum',
              actif: widget.actif,
            ),
            FilledButton.tonalIcon(
              onPressed: widget.actif ? _remplir : null,
              icon: const Icon(Icons.auto_fix_high),
              label: const Text('Remplir'),
            ),
          ],
        ),
        if (_erreurRemplissage != null) ...[
          const SizedBox(height: 4),
          Text(
            _erreurRemplissage!,
            style: TextStyle(color: theme.colorScheme.error),
          ),
        ],
        const SizedBox(height: 16),
        Text('Temps par manche', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var index = 0; index < widget.controleurs.length; index++)
              SizedBox(
                width: 120,
                child: TextFormField(
                  controller: widget.controleurs[index],
                  enabled: widget.actif,
                  keyboardType: TextInputType.datetime,
                  decoration: InputDecoration(
                    labelText: 'Manche ${index + 1}',
                    hintText: '2:00',
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  validator: TempsManchesContreLaMontre.valider,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _ChampCourt extends StatelessWidget {
  const _ChampCourt({
    required this.controleur,
    required this.libelle,
    required this.actif,
  });

  final TextEditingController controleur;
  final String libelle;
  final bool actif;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 130,
      child: TextField(
        controller: controleur,
        enabled: actif,
        keyboardType: TextInputType.datetime,
        decoration: InputDecoration(
          labelText: libelle,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
      ),
    );
  }
}
