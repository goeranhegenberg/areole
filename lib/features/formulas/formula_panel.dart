// Register „Rechnen": Formeln und AutoCalc am gewählten Zweig (Referenz:
// Erweitert → AutoCalc / Formeln). Oben die Berechnungen des Zweigs mit
// Ergebnis, darunter „Neue Berechnung" (Summe/Mittelwert/… über einen
// Bereich oder eigene Formel wie `[Preis]*[Menge]`) und „Wert eintragen".

import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../../layout/property_card.dart';
import '../../model/mind_map.dart';
import '../inspector/inspector_kit.dart';
import '../shell/commands.dart';
import 'formula_actions.dart';
import 'formula_engine.dart';

const kFormulaPanelId = 'formulas';

/// Bereiche zur Auswahl im AutoCalc-Teil (Reihenfolge = Anzeige).
const _ranges = [
  FormulaRange.children,
  FormulaRange.descendants,
  FormulaRange.branch,
  FormulaRange.siblings,
  FormulaRange.mapTopics,
];

class FormulaPanel extends StatelessWidget {
  const FormulaPanel({super.key, required this.ctx});
  final CommandContext ctx;

  @override
  Widget build(BuildContext context) {
    return InspectorFrame(
      ctx: ctx,
      emptyIcon: Icons.functions_rounded,
      builder: (context, topic) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _FormulaList(ctx: ctx, topic: topic),
          _NewFormula(
            key: ValueKey('new-formula-${topic.id}'),
            ctx: ctx,
            topic: topic,
          ),
          _InputValue(
            key: ValueKey('input-${topic.id}'),
            ctx: ctx,
            topic: topic,
          ),
        ],
      ),
    );
  }
}

/// Bearbeitungswunsch aus der Liste an das Formular (Formel umschreiben).
final _editRequest = ValueNotifier<(String, String)?>(null);

class _FormulaList extends StatelessWidget {
  const _FormulaList({required this.ctx, required this.topic});
  final CommandContext ctx;
  final Topic topic;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final doc = ctx.doc!;
    final engine = FormulaEngine(doc.map);
    final items = <Widget>[];
    for (final text in topic.formulas) {
      final target = Formula.targetOf(text) ?? '?';
      String shown;
      String? error;
      String result;
      try {
        final f = Formula.parse(text);
        shown = '= ${Formula.exprText(f.expression, german: true)}';
        final v = engine.valueOf(topic, target);
        result = v == null ? '–' : formatGermanNumber(v);
      } on FormulaException catch (e) {
        shown = text;
        error = e.message;
        result = '!';
      }
      items.add(
        Container(
          key: ValueKey('formula-row-$target'),
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
          decoration: BoxDecoration(
            color: p.chromeRaised,
            borderRadius: BorderRadius.circular(AreoleRadius.l),
            border: Border.all(
              color: error != null
                  ? p.warning.withValues(alpha: 0.7)
                  : p.chromeLine,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'ƒ ',
                          style: TextStyle(
                            fontFamily: kAreoleFont,
                            fontStyle: FontStyle.italic,
                            fontWeight: FontWeight.w600,
                            color: p.accent,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            target,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: kAreoleFont,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: p.text,
                            ),
                          ),
                        ),
                        Text(
                          result,
                          style: TextStyle(
                            fontFamily: kAreoleFont,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            fontFeatures: kTabularFigures,
                            color: error != null ? p.warning : p.text,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      error ?? shown,
                      style: TextStyle(
                        fontFamily: kAreoleFont,
                        fontSize: 11.5,
                        color: error != null ? p.warning : p.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              MiniIconButton(
                key: ValueKey('formula-edit-$target'),
                icon: Icons.edit_outlined,
                tooltip: 'Formel bearbeiten',
                onPressed: () => _editRequest.value = (target, text),
              ),
              MiniIconButton(
                key: ValueKey('formula-remove-$target'),
                icon: Icons.close_rounded,
                tooltip: 'Formel entfernen',
                danger: true,
                onPressed: () =>
                    FormulaActions.removeFormula(doc, topic.id, target),
              ),
            ],
          ),
        ),
      );
    }
    return InspectorSection(
      title: 'Berechnungen',
      icon: Icons.functions_rounded,
      count: topic.formulas.length,
      child: items.isEmpty
          ? const EmptyHint(
              icon: Icons.functions_rounded,
              title: 'Keine Berechnung an diesem Zweig',
              text:
                  'Summen, Mittelwerte oder eigene Formeln über Zweig-'
                  'eigenschaften – z. B. Gesamtgewicht einer Packliste. '
                  'Sie bleiben in der .mmap-Datei gespeichert.',
              compact: true,
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: items,
            ),
    );
  }
}

enum _Mode { function, formula }

class _NewFormula extends StatefulWidget {
  const _NewFormula({super.key, required this.ctx, required this.topic});
  final CommandContext ctx;
  final Topic topic;

  @override
  State<_NewFormula> createState() => _NewFormulaState();
}

class _NewFormulaState extends State<_NewFormula> {
  _Mode _mode = _Mode.function;
  FormulaFunction _fn = FormulaFunction.sum;
  FormulaRange _range = FormulaRange.children;
  bool _wholeBranch = true;
  bool _addMissing = false;
  String? _replacing;
  final _input = TextEditingController();
  final _target = TextEditingController();
  final _expr = TextEditingController();

  @override
  void initState() {
    super.initState();
    _editRequest.addListener(_onEdit);
    final known = FormulaActions.numericProperties(widget.ctx.doc!.map);
    if (known.isNotEmpty) _input.text = known.first;
  }

  @override
  void dispose() {
    _editRequest.removeListener(_onEdit);
    _input.dispose();
    _target.dispose();
    _expr.dispose();
    super.dispose();
  }

  void _onEdit() {
    final r = _editRequest.value;
    if (r == null) return;
    _editRequest.value = null;
    final (target, text) = r;
    String expr;
    try {
      expr = Formula.exprText(Formula.parse(text).expression, german: true);
    } on FormulaException {
      expr = text.substring(text.indexOf('=') + 1);
    }
    setState(() {
      _mode = _Mode.formula;
      _replacing = target;
      _target.text = target;
      _expr.text = expr;
    });
  }

  bool get _rollupPossible =>
      _range == FormulaRange.children && _fn != FormulaFunction.average &&
      _fn != FormulaFunction.count;

  /// Formel aus dem Formular, wirft [FormulaException].
  Formula _build() {
    final targetName = _target.text.trim();
    if (_mode == _Mode.formula) {
      if (targetName.isEmpty) {
        throw FormulaException('Bitte einen Namen für das Ergebnis eingeben.');
      }
      return Formula.parse(_expr.text, target: targetName);
    }
    final input = _input.text.trim();
    if (input.isEmpty) {
      throw FormulaException('Bitte die Eigenschaft wählen, die berechnet '
          'werden soll (z. B. Gewicht).');
    }
    final target = targetName.isNotEmpty ? targetName : _defaultTarget(input);
    return Formula(target, CallExpr(_fn, [PropertyExpr(_range, input)]));
  }

  String _defaultTarget(String input) {
    if (_range == FormulaRange.children && _rollupPossible) return input;
    return switch (_fn) {
      FormulaFunction.sum => 'Summe $input',
      FormulaFunction.average => 'Mittelwert $input',
      FormulaFunction.count => 'Anzahl $input',
      FormulaFunction.min => 'Min. $input',
      FormulaFunction.max => 'Max. $input',
    };
  }

  void _apply() {
    final doc = widget.ctx.doc!;
    try {
      if (_mode == _Mode.function &&
          _rollupPossible &&
          _wholeBranch &&
          _target.text.trim().isEmpty) {
        final n = FormulaActions.applyBranchRollup(
          doc,
          widget.topic.id,
          _input.text.trim(),
          function: _fn,
          addMissing: _addMissing,
        );
        widget.ctx.toast(
          n == 1
              ? '${_fn.label} von „${_input.text.trim()}" am Zweig berechnet.'
              : '${_fn.label} von „${_input.text.trim()}" an $n Zweigen '
                    'berechnet (jede Ebene mit Zwischenergebnis).',
        );
      } else {
        final f = _build();
        FormulaActions.setFormula(
          doc,
          doc.selection.isEmpty ? [widget.topic.id] : doc.selection,
          f,
          replacing: _replacing,
        );
      }
      setState(() {
        _replacing = null;
        _target.clear();
        _expr.clear();
      });
    } on FormulaException catch (e) {
      widget.ctx.toast('Formel nicht übernommen: ${e.message}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final doc = widget.ctx.doc!;
    final known = FormulaActions.numericProperties(doc.map);
    String? preview;
    String? error;
    try {
      if (_mode == _Mode.formula && _expr.text.trim().isEmpty) {
        preview = null;
      } else {
        final f = _build();
        final v = FormulaEngine(doc.map).preview(widget.topic, f);
        preview = '${f.target} = ${v == null ? '–' : formatGermanNumber(v)}';
      }
    } on FormulaException catch (e) {
      error = e.message;
    }
    final label = TextStyle(
      fontFamily: kAreoleFont,
      fontSize: 12,
      fontWeight: FontWeight.w500,
      color: p.textMuted,
    );
    Widget chips(TextEditingController c) => Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        for (final k in known.take(8))
          ActionChip(
            label: Text(k),
            visualDensity: VisualDensity.compact,
            labelStyle: TextStyle(
              fontFamily: kAreoleFont,
              fontSize: 12,
              color: p.textBody,
            ),
            onPressed: () => setState(() {
              if (c == _expr) {
                final sel = c.selection;
                final at = sel.isValid ? sel.start : c.text.length;
                c.text = '${c.text.substring(0, at)}[$k]${c.text.substring(at)}';
              } else {
                c.text = k;
              }
            }),
          ),
      ],
    );
    return InspectorSection(
      title: _replacing != null ? 'Formel bearbeiten' : 'Neue Berechnung',
      icon: Icons.calculate_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<_Mode>(
            style: segmentedStyle(p),
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: _Mode.function, label: Text('AutoCalc')),
              ButtonSegment(value: _Mode.formula, label: Text('Formel')),
            ],
            selected: {_mode},
            onSelectionChanged: (s) => setState(() => _mode = s.first),
          ),
          const SizedBox(height: 10),
          if (_mode == _Mode.function) ...[
            Text('Funktion', style: label),
            const SizedBox(height: 4),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final f in FormulaFunction.values)
                  ChoiceChip(
                    key: Key('formula-fn-${f.keyword}'),
                    label: Text(f.label),
                    selected: _fn == f,
                    showCheckmark: false,
                    visualDensity: VisualDensity.compact,
                    labelStyle: TextStyle(
                      fontFamily: kAreoleFont,
                      fontSize: 12,
                      color: _fn == f ? p.accent : p.textBody,
                    ),
                    onSelected: (_) => setState(() => _fn = f),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text('von Eigenschaft', style: label),
            const SizedBox(height: 4),
            TextField(
              key: const Key('formula-input'),
              controller: _input,
              decoration: const InputDecoration(hintText: 'z. B. Gewicht'),
              onChanged: (_) => setState(() {}),
            ),
            if (known.isNotEmpty) ...[const SizedBox(height: 6), chips(_input)],
            const SizedBox(height: 10),
            Text('über', style: label),
            const SizedBox(height: 4),
            DropdownButtonFormField<FormulaRange>(
              key: const Key('formula-range'),
              initialValue: _range,
              isDense: true,
              items: [
                for (final r in _ranges)
                  DropdownMenuItem(value: r, child: Text(_rangeLabel(r))),
              ],
              onChanged: (r) => setState(() => _range = r ?? _range),
            ),
            if (_rollupPossible) ...[
              const SizedBox(height: 6),
              _Check(
                key: const Key('formula-whole-branch'),
                value: _wholeBranch,
                label: 'Jede Ebene mit Zwischenergebnis (ganzer Zweig)',
                onChanged: (v) => setState(() => _wholeBranch = v),
              ),
              _Check(
                value: _addMissing,
                label: 'Leeres Feld an Zweigen ohne Wert anlegen',
                onChanged: (v) => setState(() => _addMissing = v),
              ),
            ],
          ] else ...[
            Text('Formel', style: label),
            const SizedBox(height: 4),
            TextField(
              key: const Key('formula-expr'),
              controller: _expr,
              style: const TextStyle(fontFamily: kAreoleFont, fontSize: 13),
              decoration: const InputDecoration(
                prefixText: '= ',
                hintText: '[Preis] * [Menge]',
              ),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _apply(),
            ),
            if (known.isNotEmpty) ...[const SizedBox(height: 6), chips(_expr)],
            const SizedBox(height: 4),
            Text(
              'SUMME(Nachfolger[Wert]), MITTELWERT, ANZAHL, MIN, MAX · '
              'Bereiche: Untergeordnet, Nachfolger, Übergeordnet, '
              'Gleichgeordnet, Mapzweige',
              style: TextStyle(
                fontFamily: kAreoleFont,
                fontSize: 11,
                color: p.textMuted,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Text('Ergebnis als Eigenschaft', style: label),
          const SizedBox(height: 4),
          TextField(
            key: const Key('formula-target'),
            controller: _target,
            decoration: InputDecoration(
              hintText: _mode == _Mode.function
                  ? (_input.text.trim().isEmpty
                        ? 'Name des Ergebnisses'
                        : _defaultTarget(_input.text.trim()))
                  : 'z. B. Gesamtpreis',
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          if (preview != null || error != null)
            Text(
              error ?? preview!,
              key: const Key('formula-preview'),
              style: TextStyle(
                fontFamily: kAreoleFont,
                fontSize: 12,
                fontWeight: error == null ? FontWeight.w600 : FontWeight.w400,
                color: error == null ? p.accent : p.warning,
              ),
            ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (_replacing != null)
                TextButton(
                  onPressed: () => setState(() {
                    _replacing = null;
                    _target.clear();
                    _expr.clear();
                  }),
                  child: const Text('Abbrechen'),
                ),
              const SizedBox(width: 6),
              FilledButton.icon(
                key: const Key('formula-apply'),
                onPressed: error == null ? _apply : null,
                icon: const Icon(Icons.check_rounded, size: 16),
                label: Text(_replacing != null ? 'Übernehmen' : 'Berechnen'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

String _rangeLabel(FormulaRange r) => switch (r) {
  FormulaRange.children => 'Unterzweige (eine Ebene)',
  FormulaRange.descendants => 'alle Unterzweige (Nachfolger)',
  FormulaRange.branch => 'Zweig samt Unterzweigen',
  FormulaRange.siblings => 'Nebenzweige',
  FormulaRange.mapTopics => 'ganze Map',
  _ => r.label,
};

class _Check extends StatelessWidget {
  const _Check({
    super.key,
    required this.value,
    required this.label,
    required this.onChanged,
  });
  final bool value;
  final String label;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return InkWell(
      onTap: () => onChanged(!value),
      borderRadius: BorderRadius.circular(AreoleRadius.m),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            SizedBox(
              width: 22,
              height: 22,
              child: Checkbox(
                value: value,
                visualDensity: VisualDensity.compact,
                onChanged: (v) => onChanged(v ?? false),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontFamily: kAreoleFont,
                  fontSize: 12.5,
                  color: p.textBody,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Zahlenwert am Zweig eintragen (Eingabe-Eigenschaft für Berechnungen).
class _InputValue extends StatefulWidget {
  const _InputValue({super.key, required this.ctx, required this.topic});
  final CommandContext ctx;
  final Topic topic;

  @override
  State<_InputValue> createState() => _InputValueState();
}

class _InputValueState extends State<_InputValue> {
  final _name = TextEditingController();
  final _value = TextEditingController();

  @override
  void initState() {
    super.initState();
    final known = FormulaActions.numericProperties(widget.ctx.doc!.map);
    if (known.isNotEmpty) _name.text = known.first;
    _sync();
  }

  void _sync() {
    final p = widget.topic.properties
        .where((x) => x.name == _name.text.trim())
        .firstOrNull;
    _value.text = p == null || p.value.isEmpty
        ? ''
        : formatPropertyValue(p).replaceAll(' €', '');
  }

  @override
  void dispose() {
    _name.dispose();
    _value.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    final raw = _value.text.trim();
    final v = raw.isEmpty
        ? null
        : FormulaEngine.numericValue(
            Topic(id: '')
              ..properties = [CustomProperty(name: 'x', value: raw, type: 'number')],
            'x',
          );
    if (raw.isNotEmpty && v == null) {
      widget.ctx.toast('„$raw" ist keine Zahl – z. B. 0,25 eingeben.');
      return;
    }
    final doc = widget.ctx.doc!;
    FormulaActions.setInputValue(
      doc,
      doc.selection.isEmpty ? [widget.topic.id] : doc.selection,
      name,
      v == null ? '' : formatFormulaNumber(v),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final computed = widget.topic.formulas.any(
      (f) => Formula.targetOf(f) == _name.text.trim(),
    );
    return InspectorSection(
      title: 'Wert eintragen',
      icon: Icons.edit_note_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                flex: 3,
                child: TextField(
                  key: const Key('formula-value-name'),
                  controller: _name,
                  decoration: const InputDecoration(hintText: 'Eigenschaft'),
                  onChanged: (_) => setState(_sync),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                flex: 2,
                child: TextField(
                  key: const Key('formula-value'),
                  controller: _value,
                  enabled: !computed,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  textAlign: TextAlign.end,
                  style: const TextStyle(fontFeatures: kTabularFigures),
                  decoration: InputDecoration(
                    hintText: computed ? 'berechnet' : '0,0',
                  ),
                  onSubmitted: (_) => _save(),
                ),
              ),
              const SizedBox(width: 4),
              MiniIconButton(
                key: const Key('formula-value-save'),
                icon: Icons.check_rounded,
                tooltip: 'Wert übernehmen (Enter)',
                onPressed: computed ? null : _save,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            computed
                ? 'Dieser Wert wird berechnet.'
                : 'Gilt für alle ausgewählten Zweige.',
            style: TextStyle(
              fontFamily: kAreoleFont,
              fontSize: 11.5,
              color: p.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}
