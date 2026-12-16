import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../formatters/temps_resultat.dart';

/// Saisie rapide des arrivées quand beaucoup de participants arrivent :
/// on « tope » chaque passage sur la ligne (l'heure est prise à ce moment),
/// puis on attribue les temps dans l'ordre, au dossard ou en touchant le
/// participant. Sans temps topé, le dossard enregistre l'arrivée maintenant.
class SaisieRapideArrivees extends StatefulWidget {
  const SaisieRapideArrivees({
    super.key,
    required this.tops,
    required this.heureDepart,
    required this.topActif,
    required this.attributionActive,
    required this.dossardDisponible,
    required this.onTop,
    required this.onSupprimerTop,
    required this.onDossard,
  });

  /// Temps topés en attente, du plus ancien au plus récent.
  final List<DateTime> tops;
  final DateTime? heureDepart;
  final bool topActif;
  final bool attributionActive;

  /// Les équipes n'ont pas de dossard : le champ est alors masqué.
  final bool dossardDisponible;
  final VoidCallback onTop;
  final ValueChanged<int> onSupprimerTop;
  final Future<void> Function(int dossard) onDossard;

  @override
  State<SaisieRapideArrivees> createState() => _SaisieRapideArriveesState();
}

class _SaisieRapideArriveesState extends State<SaisieRapideArrivees> {
  final _dossard = TextEditingController();
  final _focusDossard = FocusNode();

  @override
  void dispose() {
    _dossard.dispose();
    _focusDossard.dispose();
    super.dispose();
  }

  Future<void> _validerDossard() async {
    final numero = int.tryParse(_dossard.text.trim());
    if (numero == null) return;
    _dossard.clear();
    await widget.onDossard(numero);
    if (mounted) _focusDossard.requestFocus();
  }

  String _temps(DateTime top) {
    final depart = widget.heureDepart;
    if (depart == null) return '--:--';
    return TempsResultat.formater(top.difference(depart).inMilliseconds);
  }

  @override
  Widget build(BuildContext context) {
    final tops = widget.tops;
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 72,
              child: FilledButton.icon(
                key: const Key('bouton-top-arrivee'),
                onPressed: widget.topActif
                    ? () {
                        HapticFeedback.mediumImpact();
                        widget.onTop();
                      }
                    : null,
                icon: const Icon(Icons.flag, size: 32),
                label: const Text(
                  'TOP ARRIVÉE',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              tops.isEmpty
                  ? 'Tape « TOP » à chaque passage, puis identifie les arrivants dans l’ordre.'
                  : '${tops.length} temps à attribuer : le prochain participant '
                        'identifié reçoit ${_temps(tops.first)}.',
              style: theme.textTheme.bodySmall,
            ),
            if (tops.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var i = 0; i < tops.length; i++)
                    InputChip(
                      key: Key('top-$i'),
                      avatar: CircleAvatar(child: Text('${i + 1}')),
                      label: Text(_temps(tops[i])),
                      selected: i == 0,
                      onDeleted: () => widget.onSupprimerTop(i),
                      deleteButtonTooltipMessage: 'Supprimer ce top',
                    ),
                ],
              ),
            ],
            if (widget.dossardDisponible) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('champ-dossard'),
                      controller: _dossard,
                      focusNode: _focusDossard,
                      enabled: widget.attributionActive,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.done,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'Dossard',
                        hintText: 'Ex. 42',
                        prefixIcon: Icon(Icons.pin_outlined),
                        border: OutlineInputBorder(),
                      ),
                      onSubmitted: (_) => _validerDossard(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.tonal(
                    key: const Key('valider-dossard'),
                    onPressed: widget.attributionActive
                        ? _validerDossard
                        : null,
                    child: const Text('Arrivé'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
