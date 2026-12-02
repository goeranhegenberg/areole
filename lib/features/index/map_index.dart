// Map-Index (Referenz: „Map-Index" + alphabetisches Verzeichnis):
// alle Zweige, Tags, Ressourcen, Markierungen und Zweigelemente einer Map,
// alphabetisch mit Fundstellen. Reine Berechnung ohne Flutter-Widgets.

import '../../design/icons/stock_icons.dart';
import '../../format/mmap/format_ids.dart';
import '../../model/mind_map.dart';

enum IndexKind {
  topic('Zweige'),
  tag('Tags'),
  resource('Ressourcen'),
  marker('Markierungen'),
  element('Elemente');

  const IndexKind(this.label);
  final String label;
}

class IndexEntry {
  IndexEntry(this.kind, this.label, {this.iconUrn, this.priority, this.progress});

  final IndexKind kind;
  final String label;

  /// Fundstellen (Themen-IDs) in Map-Reihenfolge.
  final List<String> topicIds = [];

  /// Stock-Icon / Priorität / Fortschritt (für das Symbol in der Liste).
  final String? iconUrn;
  final int? priority;
  final int? progress;

  /// Sortierschlüssel (deutsch: Umlaute wie Grundbuchstaben).
  late final String sortKey = indexSortKey(label);

  /// Buchstabe der Gruppe (A–Z, sonst „#").
  String get letter {
    final c = sortKey.isEmpty ? '#' : sortKey[0].toUpperCase();
    return RegExp(r'[A-Z]').hasMatch(c) ? c : '#';
  }
}

/// `Äpfel` → `apfel`, `Größe` → `grosse` (DIN 5007-1).
String indexSortKey(String s) {
  var k = s.trim().toLowerCase();
  const map = {'ä': 'a', 'ö': 'o', 'ü': 'u', 'ß': 'ss', 'é': 'e', 'è': 'e'};
  map.forEach((a, b) => k = k.replaceAll(a, b));
  // Führende Zahlen/Satzzeichen (z. B. „3 T-Shirts") zählen nicht.
  return k.replaceFirst(RegExp(r'^[^a-z]+(?=[a-z])'), '');
}

const _progressNames = {
  0: 'Nicht fertig',
  25: 'Zu einem Viertel fertig',
  50: 'Zur Hälfte fertig',
  75: 'Zu drei Vierteln fertig',
  100: 'Fertig',
};

abstract final class MapIndex {
  /// Alle Einträge der Map, je Art alphabetisch sortiert.
  static List<IndexEntry> build(MindMap map) {
    final byKey = <String, IndexEntry>{};
    IndexEntry entry(
      IndexKind kind,
      String label, {
      String? icon,
      int? priority,
      int? progress,
      String? key,
    }) {
      final k = '${kind.index}|${key ?? label.trim().toLowerCase()}';
      return byKey[k] ??= IndexEntry(
        kind,
        label.trim(),
        iconUrn: icon,
        priority: priority,
        progress: progress,
      );
    }

    final names = {for (final i in StockIcons.catalog) i.urn: i.label};
    void visit(Topic t) {
      if (t.text.trim().isNotEmpty) {
        entry(IndexKind.topic, t.text.replaceAll('\n', ' ')).topicIds.add(t.id);
      }
      for (final tag in t.tags) {
        entry(IndexKind.tag, tag).topicIds.add(t.id);
      }
      for (final r in t.task.resources) {
        entry(IndexKind.resource, r).topicIds.add(t.id);
      }
      for (final u in t.icons) {
        entry(IndexKind.marker, names[u] ?? u.replaceFirst(kUrn, ''),
                icon: u, key: u)
            .topicIds
            .add(t.id);
      }
      final prio = t.task.priority;
      if (prio != null) {
        entry(IndexKind.marker, 'Priorität $prio', priority: prio)
            .topicIds
            .add(t.id);
      }
      final pct = t.task.percentage;
      if (pct != null) {
        entry(IndexKind.marker, _progressNames[pct] ?? 'Fortschritt $pct %',
                progress: pct)
            .topicIds
            .add(t.id);
      }
      void element(String label, bool has) {
        if (has) entry(IndexKind.element, label).topicIds.add(t.id);
      }

      element('Notizen', (t.notesXhtml ?? '').isNotEmpty);
      element('Links', t.hyperlink != null);
      element('Anhänge', t.attachments.isNotEmpty);
      element('Bilder', t.image != null);
      element('Formeln', t.formulas.isNotEmpty);
      // Wie der Map-Index der Referenz 17: Zweige mit Folien und solche,
      // die Filter ignorieren.
      element(
        'Folien',
        map.views.slides.any((s) => (s.topicId ?? map.root.id) == t.id),
      );
      element('Von Filtern ignoriert', t.ignoreFilters);
      for (final p in t.properties) {
        entry(IndexKind.element, 'Eigenschaft „${p.name}"').topicIds.add(t.id);
      }
      for (final c in t.callouts) {
        visit(c);
      }
      for (final c in t.children) {
        visit(c);
      }
    }

    visit(map.root);
    map.floatingTopics.forEach(visit);
    final out = byKey.values.toList()
      ..sort((a, b) {
        final k = a.kind.index.compareTo(b.kind.index);
        if (k != 0) return k;
        final s = a.sortKey.compareTo(b.sortKey);
        return s != 0 ? s : a.label.compareTo(b.label);
      });
    return out;
  }

  /// Pfad eines Themas „Hauptzweig › Unterzweig" (ohne Hauptthema und ohne
  /// das Thema selbst), leer bei Hauptzweigen.
  static String pathOf(MindMap map, String id) {
    final path = <String>[];
    bool walk(Topic t) {
      if (t.id == id) return true;
      for (final c in [...t.children, ...t.callouts]) {
        path.add(t.text);
        if (walk(c)) return true;
        path.removeLast();
      }
      return false;
    }

    if (!walk(map.root)) {
      for (final f in map.floatingTopics) {
        path.clear();
        if (walk(f)) {
          return ['Freie Anmerkung', ...path].join(' › ');
        }
      }
      return '';
    }
    return path.skip(1).join(' › ');
  }
}
