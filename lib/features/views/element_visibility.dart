// „Ein-/Ausblenden" wie Referenz 17 (Ansicht → Detail): ganze Klassen von
// Map-Elementen in der Map-Ansicht aus- und einblenden – Zweigelemente
// (Symbole, Tags, Bilder, Aufgabeninfo, Notizen-/Link-/Folien-/Formel-
// Symbole, Anhänge …) und Map-Objekte (Anmerkungen, Verbindungen, freie
// Anmerkungen). Gilt für die ganze Map und wird mit ihr gespeichert
// (`MindMap.views.visibility`, Datei: `ap:DocumentGroup/ap:VisibilityStyle`).
// Die Fläche blendet über die Projektion aus (`projectMap(elements:)`).

import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../../document/map_document.dart';
import '../../model/mind_map.dart';
import '../filter/criteria_editor.dart' show CriteriaCheck, criteriaLabelStyle;

/// Schaltet [c] (ein Undo-Schritt, Map wird geändert).
void setElementHidden(MapDocument doc, MapElementClass c, bool hidden) {
  if (doc.map.views.visibility.isHidden(c) == hidden) return;
  doc.mutate(hidden ? '${c.label} ausblenden' : '${c.label} einblenden', () {
    final v = doc.map.views.visibility;
    hidden ? v.hidden.add(c) : v.hidden.remove(c);
  });
}

/// „Einblenden/Ausblenden auf Vorgabe zurücksetzen".
void resetElementVisibility(MapDocument doc) {
  if (!doc.map.views.visibility.isCustomized) return;
  doc.mutate('Ein-/Ausblenden zurücksetzen', () {
    doc.map.views.visibility.hidden
      ..clear()
      ..addAll(ElementVisibility.defaults());
  });
}

/// Elementklassen, die Areole nicht kennt (Schalter bleibt in der Datei).
const _notInAreole = {
  MapElementClass.tagGroupNames,
  MapElementClass.revision,
  MapElementClass.topicPins,
};

/// Dialog „Ein-/Ausblenden" mit beiden Gruppen und „Auf Vorgabe
/// zurücksetzen".
Future<void> showElementVisibility(BuildContext context, MapDocument doc) =>
    showDialog<void>(
      context: context,
      builder: (dc) => AlertDialog(
        title: const Text('Ein-/Ausblenden'),
        content: SizedBox(
          width: 420,
          child: ListenableBuilder(
            listenable: doc,
            builder: (context, _) => _ElementList(doc: doc),
          ),
        ),
        actions: [
          TextButton(
            key: const Key('elements-reset'),
            onPressed: () => resetElementVisibility(doc),
            child: const Text('Auf Vorgabe zurücksetzen'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dc),
            child: const Text('Schließen'),
          ),
        ],
      ),
    );

class _ElementList extends StatelessWidget {
  const _ElementList({required this.doc});
  final MapDocument doc;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final v = doc.map.views.visibility;
    Widget item(MapElementClass c) => CriteriaCheck(
      key: Key('element-${c.name}'),
      label: _notInAreole.contains(c) ? '${c.label} ¹' : c.label,
      on: v.isVisible(c),
      onTap: () => setElementHidden(doc, c, v.isVisible(c)),
    );
    final branch = [
      for (final c in MapElementClass.values)
        if (!c.isMapObject) c,
    ];
    final objects = [
      for (final c in MapElementClass.values)
        if (c.isMapObject) c,
    ];
    final half = (branch.length / 2).ceil();
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('ZWEIGELEMENTE', style: _head(p)),
          const SizedBox(height: 4),
          LayoutBuilder(
            builder: (context, c) => c.maxWidth < 340
                ? Column(children: [for (final e in branch) item(e)])
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          children: [for (final e in branch.take(half)) item(e)],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          children: [for (final e in branch.skip(half)) item(e)],
                        ),
                      ),
                    ],
                  ),
          ),
          const SizedBox(height: 12),
          Text('MAP-OBJEKTE', style: _head(p)),
          const SizedBox(height: 4),
          for (final e in objects) item(e),
          const SizedBox(height: 10),
          Text(
            '¹ Kennt Areole nicht – der Schalter wird mit der Map gespeichert.',
            style: TextStyle(
              fontFamily: kAreoleFont,
              fontSize: 11,
              color: p.textMuted,
            ),
          ),
        ],
      ),
    );
  }

  TextStyle _head(AreolePalette p) =>
      criteriaLabelStyle(p).copyWith(letterSpacing: 0.8);
}
