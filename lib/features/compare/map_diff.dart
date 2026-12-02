// Map-Vergleich (Konzept §1.4): Was ist neu, was fehlt, was hat sich
// geändert oder ist umgezogen?
//
// Abgleich vor allem über den **Text-Pfad** (Hauptzweig › Unterzweig › …),
// nicht nur über IDs: Packlisten sind Kopien voneinander und tragen teils
// gleiche OIds, obwohl die Themen inzwischen etwas anderes bedeuten – und
// umgekehrt bekommen gleiche Dinge in neu angelegten Listen neue IDs.
//
// Reihenfolge des Abgleichs:
//  1. gleicher Pfad (normalisiert: Groß/klein, Leerzeichen egal) → gleich
//     oder „geändert" (Markierungen, Notiz, Link …),
//  2. gleicher Text an anderer Stelle (eindeutig) → „verschoben",
//  3. gleiche ID, aber anderer Text am selben Elternthema → „geändert"
//     (umbenannt),
//  4. Rest: „entfernt" (nur in A) bzw. „neu" (nur in B).

import '../../format/notes_xhtml.dart';
import '../../model/mind_map.dart';
import '../export/outline_model.dart' show describeMarkers;

enum DiffKind {
  added('Neu'),
  removed('Entfernt'),
  changed('Geändert'),
  moved('Verschoben');

  const DiffKind(this.label);
  final String label;
}

class DiffEntry {
  DiffEntry({
    required this.kind,
    this.a,
    this.b,
    this.pathA,
    this.pathB,
    this.details = const [],
  });

  final DiffKind kind;

  /// Thema in der alten Map (A), null bei „neu".
  final Topic? a;

  /// Thema in der neuen Map (B), null bei „entfernt".
  final Topic? b;
  final List<String>? pathA;
  final List<String>? pathB;

  /// Was sich geändert hat (z. B. „Text: Socken → 2 Socken").
  final List<String> details;

  Topic get topic => (b ?? a)!;
  String get text => topic.text;
  List<String> get path => pathB ?? pathA ?? const [];

  /// Elternpfad als Anzeige („Kleidung › Füße").
  String get parentLabel {
    final pth = path;
    return pth.length <= 1 ? '' : pth.sublist(0, pth.length - 1).join(' › ');
  }
}

class CompareOptions {
  const CompareOptions({
    this.ignoreProgress = true,
    this.ignoreFormatting = true,
    this.ignoreCase = true,
  });

  /// Haken/Fortschritt nicht als Änderung zählen (neue Reisen starten bei 0).
  final bool ignoreProgress;

  /// Farben/Schrift nicht vergleichen.
  final bool ignoreFormatting;
  final bool ignoreCase;
}

class MapDiff {
  MapDiff(this.entries, this.unchanged);

  final List<DiffEntry> entries;

  /// Zahl der unveränderten Zweige.
  final int unchanged;

  Iterable<DiffEntry> of(DiffKind k) => entries.where((e) => e.kind == k);
  int count(DiffKind k) => of(k).length;
  bool get isEmpty => entries.isEmpty;

  /// Markierungsfarbe je Thema-ID in Map A bzw. B.
  Map<String, DiffKind> kindsInA() => {
        for (final e in entries)
          if (e.a != null) e.a!.id: e.kind,
      };
  Map<String, DiffKind> kindsInB() => {
        for (final e in entries)
          if (e.b != null) e.b!.id: e.kind,
      };
}

class _Node {
  _Node(this.topic, this.path, this.key, this.parentKey);
  final Topic topic;
  final List<String> path;
  final String key;
  final String parentKey;
  bool matched = false;
}

/// Vergleicht [a] (alt) mit [b] (neu). Hauptthemen werden nicht verglichen
/// (die Jahreszahl im Hauptthema ist gewollt verschieden).
MapDiff compareMaps(MindMap a, MindMap b,
    {CompareOptions options = const CompareOptions()}) {
  String norm(String s) {
    final t = s.replaceAll(RegExp(r'\s+'), ' ').trim();
    return options.ignoreCase ? t.toLowerCase() : t;
  }

  List<_Node> flatten(MindMap m) {
    final out = <_Node>[];
    final seen = <String, int>{};
    void walk(Topic t, List<String> path, String parentKey) {
      final key0 = '$parentKey/${norm(t.text)}';
      // Gleich benannte Geschwister durchzählen („Socken" zweimal).
      final n = seen[key0] = (seen[key0] ?? 0) + 1;
      final key = n == 1 ? key0 : '$key0#$n';
      out.add(_Node(t, path, key, parentKey));
      for (final c in t.children) {
        walk(c, [...path, c.text], key);
      }
    }

    for (final c in m.root.children) {
      walk(c, [c.text], '');
    }
    for (final f in m.floatingTopics) {
      walk(f, ['(frei)', f.text], '~');
    }
    return out;
  }

  final na = flatten(a), nb = flatten(b);
  final byKeyB = {for (final n in nb) n.key: n};
  final entries = <DiffEntry>[];
  var unchanged = 0;

  // 1. Gleicher Pfad.
  for (final x in na) {
    final y = byKeyB[x.key];
    if (y == null || y.matched) continue;
    x.matched = y.matched = true;
    final d = _fieldDiffs(x.topic, y.topic, options);
    if (d.isEmpty) {
      unchanged++;
    } else {
      entries.add(DiffEntry(
          kind: DiffKind.changed,
          a: x.topic,
          b: y.topic,
          pathA: x.path,
          pathB: y.path,
          details: d));
    }
  }

  // Nach einem Zuordnungspaar die Kinder mit gleichem Text mitnehmen: ein
  // verschobener oder umbenannter Zweig zieht seine Unterzweige mit, die
  // zählen dann nicht einzeln als verschoben.
  final nodeA = {for (final n in na) n.topic: n};
  final nodeB = {for (final n in nb) n.topic: n};
  void adoptChildren(Topic x, Topic y) {
    final free = [
      for (final c in y.children)
        if (!nodeB[c]!.matched) nodeB[c]!,
    ];
    for (final c in x.children) {
      final cx = nodeA[c]!;
      if (cx.matched) continue;
      final i = free.indexWhere((cy) => norm(cy.topic.text) == norm(c.text));
      if (i < 0) continue;
      final cy = free.removeAt(i);
      cx.matched = cy.matched = true;
      final d = _fieldDiffs(cx.topic, cy.topic, options);
      if (d.isEmpty) {
        unchanged++;
      } else {
        entries.add(DiffEntry(
            kind: DiffKind.changed,
            a: cx.topic,
            b: cy.topic,
            pathA: cx.path,
            pathB: cy.path,
            details: d));
      }
      adoptChildren(cx.topic, cy.topic);
    }
  }

  // 2. Gleicher Text an anderer Stelle (nur eindeutige Texte), flach zuerst.
  Map<String, List<_Node>> byText(List<_Node> ns) {
    final m = <String, List<_Node>>{};
    for (final n in ns.where((n) => !n.matched)) {
      (m[norm(n.topic.text)] ??= []).add(n);
    }
    return m;
  }

  final ta = byText(na), tb = byText(nb);
  for (final x in na) {
    if (x.matched) continue;
    final key = norm(x.topic.text);
    final xs = ta[key], ys = tb[key];
    if (key.isEmpty || ys == null || xs!.length != 1 || ys.length != 1) {
      continue;
    }
    final y = ys.single;
    if (y.matched) continue;
    x.matched = y.matched = true;
    entries.add(DiffEntry(
      kind: DiffKind.moved,
      a: x.topic,
      b: y.topic,
      pathA: x.path,
      pathB: y.path,
      details: [
        'von ${_parent(x.path)} nach ${_parent(y.path)}',
        ..._fieldDiffs(x.topic, y.topic, options),
      ],
    ));
    adoptChildren(x.topic, y.topic);
  }

  // 3. Gleiche ID, anderer Text (umbenannt) – nur wenn das Elternthema
  //    gleich heißt.
  final byIdB = {for (final n in nb.where((n) => !n.matched)) n.topic.id: n};
  for (final x in na) {
    if (x.matched) continue;
    final y = byIdB[x.topic.id];
    if (y == null || y.matched || x.parentKey != y.parentKey) continue;
    x.matched = y.matched = true;
    entries.add(DiffEntry(
      kind: DiffKind.changed,
      a: x.topic,
      b: y.topic,
      pathA: x.path,
      pathB: y.path,
      details: [
        'Text: „${x.topic.text}" → „${y.topic.text}"',
        ..._fieldDiffs(x.topic, y.topic, options)
            .where((d) => !d.startsWith('Text:')),
      ],
    ));
    adoptChildren(x.topic, y.topic);
  }

  // 4. Rest.
  for (final x in na.where((n) => !n.matched)) {
    entries.add(DiffEntry(kind: DiffKind.removed, a: x.topic, pathA: x.path));
  }
  for (final y in nb.where((n) => !n.matched)) {
    entries.add(DiffEntry(kind: DiffKind.added, b: y.topic, pathB: y.path));
  }

  // Reihenfolge wie in der neuen Map (entfernte an der alten Stelle).
  final orderB = {for (var i = 0; i < nb.length; i++) nb[i].topic: i};
  final orderA = {for (var i = 0; i < na.length; i++) na[i].topic: i};
  int pos(DiffEntry e) => e.b != null
      ? orderB[e.b]! * 2
      : (orderA[e.a] ?? 0) * 2 + 1;
  entries.sort((x, y) => pos(x).compareTo(pos(y)));
  return MapDiff(entries, unchanged);
}

String _parent(List<String> path) =>
    path.length <= 1 ? 'oberste Ebene' : '„${path[path.length - 2]}"';

List<String> _fieldDiffs(Topic x, Topic y, CompareOptions o) {
  final out = <String>[];
  if (x.text != y.text &&
      x.text.replaceAll(RegExp(r'\s+'), ' ').trim().toLowerCase() !=
          y.text.replaceAll(RegExp(r'\s+'), ' ').trim().toLowerCase()) {
    out.add('Text: „${x.text}" → „${y.text}"');
  } else if (x.text.trim() != y.text.trim() && !o.ignoreCase) {
    out.add('Schreibweise: „${x.text}" → „${y.text}"');
  }
  final mx = _markers(x, o), my = _markers(y, o);
  final gone = mx.where((m) => !my.contains(m)).toList();
  final fresh = my.where((m) => !mx.contains(m)).toList();
  if (gone.isNotEmpty || fresh.isNotEmpty) {
    out.add([
      if (fresh.isNotEmpty) '+ ${fresh.join(', ')}',
      if (gone.isNotEmpty) '− ${gone.join(', ')}',
    ].join('  '));
  }
  String notes(Topic t) =>
      t.notesXhtml == null ? '' : notesToPlainText(t.notesXhtml!).trim();
  final nx = notes(x), ny = notes(y);
  if (nx != ny) {
    out.add(nx.isEmpty
        ? 'Notiz hinzugefügt'
        : (ny.isEmpty ? 'Notiz entfernt' : 'Notiz geändert'));
  }
  if ((x.hyperlink?.url ?? '') != (y.hyperlink?.url ?? '')) {
    out.add('Link geändert');
  }
  if (!o.ignoreFormatting &&
      (x.fillColor != y.fillColor || x.font.color != y.font.color)) {
    out.add('Formatierung geändert');
  }
  return out;
}

List<String> _markers(Topic t, CompareOptions o) => describeMarkers(t)
    .where((m) => !o.ignoreProgress || !(m.endsWith('%') || m == 'erledigt'))
    .toList();
