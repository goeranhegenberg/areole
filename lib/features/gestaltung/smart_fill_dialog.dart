// Dialog „Smart Fill" wie die Referenz 17 (Erweitert → Smart Fill): bis zu
// drei Bedingungen über eine Zahl-Eigenschaft des Zweigs → Füllfarbe.
// Leere Eigenschaft = Bedingung entfällt; alle leer = Regel entfernen.

import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../../document/map_document.dart';
import '../../model/mind_map.dart';
import '../export/dialog_frame.dart';
import '../../design/color_swatches.dart';

/// Zahl-Eigenschaften, die für Smart Fill taugen (am Zweig und in der Map).
List<String> smartFillProperties(MindMap map, Topic? at) {
  final names = <String>{};
  bool numeric(CustomProperty p) =>
      p.type == 'number' ||
      p.type == 'currency' ||
      double.tryParse(p.value.replaceAll(',', '.')) != null;
  for (final p in at?.properties ?? const <CustomProperty>[]) {
    if (numeric(p)) names.add(p.name);
  }
  for (final t in map.allTopics) {
    for (final p in t.properties) {
      if (numeric(p)) names.add(p.name);
    }
  }
  return names.toList();
}

/// Setzt die Regeln an allen gewählten Zweigen (ein Undo-Schritt). Fehlt
/// eine benutzte Eigenschaft am Zweig, wird sie als Zahl angelegt (wie die
/// Referenz: „sie wird automatisch im Zweig erstellt").
void applySmartFill(MapDocument doc, List<SmartFillRule> rules) {
  final ids = doc.selectedTopics.map((t) => t.id).toList();
  if (ids.isEmpty) return;
  doc.mutate(rules.isEmpty ? 'Smart Fill entfernen' : 'Smart Fill', () {
    for (final id in ids) {
      final t = doc.map.findById(id);
      if (t == null) continue;
      t.smartFill = [for (final r in rules) r.copy()];
      for (final r in rules) {
        if (t.properties.any((p) => p.name == r.property)) continue;
        t.properties.add(
            CustomProperty(name: r.property, value: '', type: 'number'));
      }
    }
  });
}

Future<void> showSmartFillDialog(BuildContext context, MapDocument doc) async {
  final t = doc.primary;
  if (t == null) return;
  final result = await showDialog<List<SmartFillRule>>(
    context: context,
    useSafeArea: !isCompact(context),
    builder: (_) => SmartFillDialog(
      initial: t.smartFill,
      properties: smartFillProperties(doc.map, t),
    ),
  );
  if (result != null) applySmartFill(doc, result);
}

class SmartFillDialog extends StatefulWidget {
  const SmartFillDialog({
    super.key,
    required this.initial,
    required this.properties,
  });

  final List<SmartFillRule> initial;
  final List<String> properties;

  @override
  State<SmartFillDialog> createState() => _SmartFillDialogState();
}

class _Row {
  _Row(SmartFillRule? r)
      : property = TextEditingController(text: r?.property ?? ''),
        value = TextEditingController(
            text: r == null ? '' : _fmt(r.value)),
        op = r?.op ?? SmartFillOp.greater,
        color = r?.color ?? kStrongColors.first;

  final TextEditingController property;
  final TextEditingController value;
  SmartFillOp op;
  int color;

  static String _fmt(double v) => v == v.roundToDouble()
      ? v.toInt().toString()
      : v.toString().replaceAll('.', ',');
}

class _SmartFillDialogState extends State<SmartFillDialog> {
  late final List<_Row> _rows = [
    for (var i = 0; i < kMaxSmartFillRules; i++)
      _Row(i < widget.initial.length && widget.initial[i].understood
          ? widget.initial[i]
          : null),
  ];
  String? _error;

  @override
  void dispose() {
    for (final r in _rows) {
      r.property.dispose();
      r.value.dispose();
    }
    super.dispose();
  }

  void _ok() {
    final rules = <SmartFillRule>[];
    for (var i = 0; i < _rows.length; i++) {
      final r = _rows[i];
      final name = r.property.text.trim();
      if (name.isEmpty) continue;
      final v = double.tryParse(r.value.text.trim().replaceAll(',', '.'));
      if (v == null) {
        setState(() => _error =
            'Bedingung ${i + 1}: „${r.value.text}" ist keine Zahl – bitte einen '
            'Wert wie 2 oder 1,5 eintragen.');
        return;
      }
      rules.add(SmartFillRule(
          property: name, op: r.op, value: v, color: r.color));
    }
    Navigator.pop(context, rules);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    return AreoleDialogFrame(
        title: 'Smart Fill',
        subtitle: 'Füllfarbe des Zweigs nach dem Wert einer Eigenschaft',
        icon: Icons.format_color_fill_rounded,
        maxWidth: 620,
        maxHeight: 760,
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(AreoleSpace.l),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Die letzte erfüllte Bedingung hat Vorrang. Ist keine erfüllt, '
                'gilt die gewöhnliche Füllfarbe. Leere Eigenschaft = Bedingung '
                'entfällt.',
                style: t.bodySmall?.copyWith(color: p.textMuted),
              ),
              for (var i = 0; i < _rows.length; i++) ...[
                const SizedBox(height: AreoleSpace.l),
                _RuleEditor(
                  index: i,
                  row: _rows[i],
                  properties: widget.properties,
                  onChanged: () => setState(() => _error = null),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: AreoleSpace.m),
                Text(_error!, style: t.bodySmall?.copyWith(color: p.warning)),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            key: const Key('smartfill-remove'),
            onPressed: () => Navigator.pop(context, <SmartFillRule>[]),
            child: const Text('Entfernen'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            key: const Key('smartfill-ok'),
            onPressed: _ok,
            child: const Text('OK'),
          ),
        ],
      );
  }
}

class _RuleEditor extends StatelessWidget {
  const _RuleEditor({
    required this.index,
    required this.row,
    required this.properties,
    required this.onChanged,
  });

  final int index;
  final _Row row;
  final List<String> properties;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    final property = Autocomplete<String>(
      initialValue: row.property.value,
      optionsBuilder: (v) => properties.where((n) =>
          n.toLowerCase().contains(v.text.toLowerCase())),
      fieldViewBuilder: (context, ctrl, focus, submit) {
        ctrl.addListener(() {
          if (row.property.text != ctrl.text) row.property.text = ctrl.text;
        });
        return TextField(
          key: Key('smartfill-property-$index'),
          controller: ctrl,
          focusNode: focus,
          decoration: const InputDecoration(
            labelText: 'Eigenschaft',
            hintText: 'z. B. Gewicht',
            isDense: true,
          ),
        );
      },
    );
    return Container(
      padding: const EdgeInsets.all(AreoleSpace.m),
      decoration: BoxDecoration(
        color: p.chromeRaised,
        borderRadius: BorderRadius.circular(AreoleRadius.l),
        border: Border.all(color: p.chromeLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Bedingung ${index + 1}', style: t.titleSmall),
          const SizedBox(height: AreoleSpace.s),
          LayoutBuilder(builder: (context, c) {
            final narrow = c.maxWidth < 420;
            final op = DropdownButtonFormField<SmartFillOp>(
              key: Key('smartfill-op-$index'),
              initialValue: row.op,
              isDense: true,
              decoration: const InputDecoration(
                  labelText: 'Bedingung', isDense: true),
              items: [
                for (final o in SmartFillOp.values)
                  DropdownMenuItem(value: o, child: Text(o.label)),
              ],
              onChanged: (o) {
                if (o != null) row.op = o;
                onChanged();
              },
            );
            final value = TextField(
              key: Key('smartfill-value-$index'),
              controller: row.value,
              keyboardType: const TextInputType.numberWithOptions(
                  decimal: true, signed: true),
              decoration:
                  const InputDecoration(labelText: 'Wert', isDense: true),
              onChanged: (_) => onChanged(),
            );
            if (narrow) {
              return Column(children: [
                property,
                const SizedBox(height: AreoleSpace.s),
                op,
                const SizedBox(height: AreoleSpace.s),
                value,
              ]);
            }
            return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(flex: 4, child: property),
              const SizedBox(width: AreoleSpace.s),
              Expanded(flex: 5, child: op),
              const SizedBox(width: AreoleSpace.s),
              Expanded(flex: 2, child: value),
            ]);
          }),
          const SizedBox(height: AreoleSpace.s),
          StatefulBuilder(
            builder: (context, set) => ColorSwatches(
              keyPrefix: 'smartfill-color-$index',
              colors: [...kStrongColors.take(10), ...kPaleColors.take(5)],
              selected: row.color,
              onPick: (c) {
                if (c != null) set(() => row.color = c);
              },
            ),
          ),
        ],
      ),
    );
  }
}
