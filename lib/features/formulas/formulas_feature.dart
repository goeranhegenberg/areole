// Anmeldung „Map-Berechnungen": Register „Rechnen", Befehle (AutoCalc,
// Summe über den Zweig, Neu berechnen) und je Map ein Wächter, der nach
// jeder Änderung alle Formeln neu rechnet (Referenz: „dynamisch
// aktualisiert").

import 'package:flutter/material.dart';

import '../../canvas/canvas_controller.dart';
import '../shell/commands.dart';
import '../shell/sidebar_panels.dart';
import '../shell/workspace.dart';
import 'formula_actions.dart';
import 'formula_engine.dart';
import 'formula_panel.dart';

void registerFormulasFeature(Workspace ws) {
  ws.panels.register(
    SidebarPanel(
      id: kFormulaPanelId,
      label: 'Rechnen',
      icon: Icons.functions_rounded,
      order: 47,
      builder: (context, ctx) => FormulaPanel(ctx: ctx),
    ),
  );
  ws.commands.registerAll([
    AreoleCommand(
      id: 'formulas.autocalc',
      label: 'Berechnung (AutoCalc) …',
      menu: CommandMenu.insert,
      group: 'Zweigdaten',
      icon: Icons.functions_rounded,
      order: 260,
      inContextMenu: true,
      keywords: 'formel autocalc summe mittelwert eigenschaft rechnen',
      description: 'Summe, Mittelwert, Anzahl, Min/Max oder eigene Formel '
          'über Zweigeigenschaften.',
      isEnabled: (c) => c.hasSelection,
      run: (c) => c.workspace.sidebarPanel = kFormulaPanelId,
    ),
    AreoleCommand(
      id: 'formulas.sumBranch',
      label: 'Summe über den Zweig …',
      menu: CommandMenu.insert,
      group: 'Zweigdaten',
      order: 261,
      keywords: 'gesamtgewicht zwischensumme packliste rollup',
      description: 'Jede Ebene des Zweigs bekommt die Summe ihrer Unterzweige '
          '(z. B. Gewicht je Ast).',
      isEnabled: (c) => c.hasSelection,
      run: (c) async {
        final doc = c.doc!;
        final known = FormulaActions.numericProperties(doc.map);
        final name = await _askProperty(c, known);
        if (name == null || name.isEmpty) return;
        final n = FormulaActions.applyBranchRollup(doc, doc.primaryId!, name);
        c.toast(
          n == 0
              ? 'Der Zweig hat keine Unterzweige – nichts zu summieren.'
              : 'Summe von „$name" an $n '
                    '${n == 1 ? 'Zweig' : 'Zweigen'} berechnet.',
        );
      },
    ),
    AreoleCommand(
      id: 'formulas.recalc',
      label: 'Formeln neu berechnen',
      menu: CommandMenu.insert,
      group: 'Zweigdaten',
      order: 262,
      keywords: 'formel aktualisieren berechnen',
      isEnabled: (c) => c.hasDoc,
      run: (c) {
        final r = FormulaEngine.recalculate(c.doc!.map);
        c.canvas?.invalidateLayout();
        c.toast(
          r.errors.isEmpty
              ? 'Alle Formeln sind aktuell.'
              : '${r.errors.length} Formel(n) mit Fehler: '
                    '${r.errors.values.first}',
        );
      },
    ),
  ]);

  final attached = Expando<bool>('formulasAttached');
  void attach() {
    for (final tab in ws.tabs) {
      if (attached[tab] == true) continue;
      attached[tab] = true;
      FormulaWatcher(tab);
    }
  }

  ws.addListener(attach);
  attach();
}

/// Rechnet die Formeln einer Map nach jeder inhaltlichen Änderung neu und
/// lässt die Fläche neu layouten, wenn sich Ergebnisse geändert haben.
class FormulaWatcher {
  FormulaWatcher(this.tab) {
    tab.document.addListener(_onChange);
    _onChange();
  }

  final OpenMap tab;
  int _revision = -1;
  MindMapIdentity? _map;

  void _onChange() {
    final doc = tab.document;
    final id = MindMapIdentity(doc.map);
    if (doc.revision == _revision && id == _map) return;
    _revision = doc.revision;
    _map = id;
    if (!FormulaEngine.hasFormulas(doc.map)) return;
    final r = FormulaEngine.recalculate(doc.map);
    if (r.changed) tab.canvas.invalidateLayout();
  }
}

Future<String?> _askProperty(CommandContext c, List<String> known) {
  final ctrl = TextEditingController(text: known.isEmpty ? '' : known.first);
  return showDialog<String>(
    context: c.context,
    builder: (context) => AlertDialog(
      title: const Text('Summe über den Zweig'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Welche Zahl-Eigenschaft soll je Ebene summiert werden? '
              'Blätter behalten ihren eingetragenen Wert.',
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('sum-branch-name'),
              controller: ctrl,
              autofocus: true,
              decoration: const InputDecoration(hintText: 'z. B. Gewicht'),
              onSubmitted: (v) => Navigator.pop(context, v.trim()),
            ),
            if (known.length > 1) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 4,
                children: [
                  for (final k in known.take(8))
                    ActionChip(
                      label: Text(k),
                      onPressed: () => Navigator.pop(context, k),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          key: const Key('sum-branch-ok'),
          onPressed: () => Navigator.pop(context, ctrl.text.trim()),
          child: const Text('Berechnen'),
        ),
      ],
    ),
  );
}
