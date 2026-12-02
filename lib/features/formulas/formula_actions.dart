// Änderungen an Formeln und berechneten Eigenschaften – jede Aktion ist ein
// Undo-Schritt (`MapDocument.mutate`) und rechnet danach die Map neu.

import '../../document/map_document.dart';
import '../../model/mind_map.dart';
import 'formula_engine.dart';

abstract final class FormulaActions {
  /// Fügt [formula] an allen [topicIds] hinzu bzw. ersetzt die Formel mit
  /// derselben Ziel-Eigenschaft (oder [replacing]).
  static void setFormula(
    MapDocument doc,
    Iterable<String> topicIds,
    Formula formula, {
    String? replacing,
  }) {
    final topics = topicIds.map(doc.findById).whereType<Topic>().toList();
    if (topics.isEmpty) return;
    doc.mutate('Formel festlegen', () {
      for (final t in topics) {
        _put(t, formula, replacing: replacing);
      }
      FormulaEngine.recalculate(doc.map);
    });
  }

  static void _put(Topic t, Formula formula, {String? replacing}) {
    final text = formula.toText();
    final old = replacing ?? formula.target;
    final list = [...t.formulas];
    final i = list.indexWhere((f) => Formula.targetOf(f) == old);
    if (i >= 0) {
      list[i] = text;
    } else {
      list.removeWhere((f) => Formula.targetOf(f) == formula.target);
      list.add(text);
    }
    t.formulas = list;
    // Umbenannte Ziel-Eigenschaft mitnehmen.
    if (replacing != null && replacing != formula.target) {
      t.properties = [
        for (final p in t.properties)
          if (p.name != replacing) p,
      ];
    }
    if (!t.properties.any((p) => p.name == formula.target)) {
      t.properties = [
        ...t.properties,
        CustomProperty(name: formula.target, value: '', type: 'number'),
      ];
    }
  }

  /// Entfernt die Formel für [target] an [topicId] samt ihrer berechneten
  /// Eigenschaft (wie in der Referenz: Eigenschaft löschen = Formel weg).
  static void removeFormula(MapDocument doc, String topicId, String target) {
    final t = doc.findById(topicId);
    if (t == null) return;
    doc.mutate('Formel entfernen', () {
      t.formulas = [
        for (final f in t.formulas)
          if (Formula.targetOf(f) != target) f,
      ];
      t.properties = [
        for (final p in t.properties)
          if (p.name != target) p,
      ];
      FormulaEngine.recalculate(doc.map);
    });
  }

  /// „Für den ganzen Zweig": [topicId] und jeder Unterzweig mit eigenen
  /// Unterzweigen bekommt `[input]=FN(Children[input])` – jede Ebene zeigt
  /// so ihre Zwischensumme (Packliste: Gewicht je Ast). Blätter behalten
  /// ihren eingetragenen Wert. [addMissing] legt an Blättern ohne Wert ein
  /// leeres Zahlenfeld an (Referenz-AutoCalc „Eingabeeigenschaft
  /// hinzufügen").
  static int applyBranchRollup(
    MapDocument doc,
    String topicId,
    String input, {
    FormulaFunction function = FormulaFunction.sum,
    bool addMissing = false,
    String type = 'number',
  }) {
    final top = doc.findById(topicId);
    if (top == null) return 0;
    final formula = Formula(
      input,
      CallExpr(function, [PropertyExpr(FormulaRange.children, input)]),
    );
    return doc.mutate('Zweig berechnen', () {
      var n = 0;
      void walk(Topic t) {
        if (t.children.isEmpty) {
          if (addMissing && !t.properties.any((p) => p.name == input)) {
            t.properties = [
              ...t.properties,
              CustomProperty(name: input, value: '', type: type),
            ];
          }
          return;
        }
        _put(t, formula);
        n++;
        t.children.forEach(walk);
      }

      walk(top);
      FormulaEngine.recalculate(doc.map);
      return n;
    });
  }

  /// Setzt den eingetragenen Wert [value] der Eigenschaft [name] an allen
  /// [topicIds] (legt sie als Zahl an).
  static void setInputValue(
    MapDocument doc,
    Iterable<String> topicIds,
    String name,
    String value,
  ) {
    final topics = topicIds.map(doc.findById).whereType<Topic>().toList();
    if (topics.isEmpty) return;
    doc.mutate('Wert eintragen', () {
      for (final t in topics) {
        final i = t.properties.indexWhere((p) => p.name == name);
        final list = [...t.properties];
        if (i < 0) {
          list.add(CustomProperty(name: name, value: value, type: 'number'));
        } else {
          list[i] = CustomProperty(
            name: name,
            value: value,
            type: list[i].type == 'text' ? 'number' : list[i].type,
          );
        }
        t.properties = list;
      }
      FormulaEngine.recalculate(doc.map);
    });
  }

  /// Alle Zahl-Eigenschaften der Map (Name → Typ), alphabetisch.
  static List<String> numericProperties(MindMap map) {
    final names = <String>{};
    for (final t in map.allTopics) {
      for (final p in t.properties) {
        if (p.type == 'number' || p.type == 'currency' || p.type == 'boolean') {
          names.add(p.name);
        }
      }
    }
    return names.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }
}
