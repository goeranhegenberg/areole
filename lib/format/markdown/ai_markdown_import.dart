// Liest „Markdown für KI" (`ai_markdown.dart`) zurück in eine Map – auch
// von einer KI bearbeitete Fassungen: Überschriften und Listen werden
// Zweige, `<!-- id:… -->` behält die Zweig-ID, Eigenschaftszeilen
// (`Priorität: 2`, `Fällig: 2026-11-20` …) setzen die Felder, Zitate und
// freie Absätze werden Notizen, die Abschnitte „Freie Zweige",
// „Beziehungen" und „Abhängigkeiten" am Ende ergeben freie Zweige und
// Verbindungen. Unbekanntes bleibt als Notiztext erhalten.
//
// Nicht wiederherstellbar sind Bild- und Anhangsdaten (nur der Name steht
// im Text) – sie werden beim Einlesen nicht angelegt.

import '../../model/mind_map.dart';
import '../mmap/mmap_ids.dart';
import '../notes_xhtml.dart';
import '../stock_icons.dart';
import 'ai_markdown.dart';
import 'icon_names.dart';

/// Ergebnis mit Frontmatter-Werten.
class AiMarkdownDocument {
  AiMarkdownDocument(this.map, this.frontmatter);
  final MindMap map;
  final Map<String, String> frontmatter;
}

class AiMarkdownImport {
  AiMarkdownImport._();

  /// Sieht [text] nach dem KI-Format aus (Frontmatter-Kennung, Zweig-IDs
  /// oder Abschnitts-Marken)?
  static bool looksLike(String text) =>
      text.contains('format: areole-markdown') ||
      text.contains('<!-- id:') ||
      text.contains('<!-- areole:');

  static MindMap import(String text, {String fallbackTitle = 'Map'}) =>
      read(text, fallbackTitle: fallbackTitle).map;

  static AiMarkdownDocument read(String text, {String fallbackTitle = 'Map'}) =>
      _Reader(fallbackTitle).read(text);

  /// Hebt die Maskierung von [AiMarkdownExport.escapeText] auf.
  static String unescapeText(String s) {
    if (s == aiEmptyText) return '';
    final withBreaks = s.replaceAll(RegExp(r'(?<!\\)<br\s*/?>'), '\n');
    return _unescape(withBreaks);
  }
}

String _unescape(String s) =>
    s.replaceAllMapped(RegExp(r'\\([\\`*_\[\]<>#.)])'), (m) => m.group(1)!);

final _heading = RegExp(r'^(#{1,6})(?:\s+(.*?))?\s*$');
final _item = RegExp(r'^(\s*)(?:[-*+]|\d+[.)])\s+(.*)$');
final _checkbox = RegExp(r'^\[( |x|X)\]\s*(?:\((\d{1,3})\s*%\)\s*)?');
final _quote = RegExp(r'^\s*>\s?(.*)$');
final _idComment = RegExp(r'\s*<!--\s*id:(\S+?)(?:\s+from:(\S+)\s+to:(\S+))?\s*-->\s*$');
final _marker = RegExp(r'<!--\s*areole:(\w+)\s*-->');
final _attr = RegExp(
  r'^\s*(Priorität|Start|Fällig|Dauer|Aufwand|Meilenstein|Ressourcen|Symbole|'
  r'Tags|Link|Anhang|Bild|Eigenschaft|Formel|Umrandung|Anmerkung|Fortschritt|'
  r'Erledigt)(?:\s+([^:]+?))?:\s*(.*)$',
);
final _oid = RegExp(r'^[A-Za-z0-9+/]{22}==$');

enum _Section { tree, floating, relations, dependencies }

class _PendingRelation {
  _PendingRelation(this.fromText, this.toText, this.suffix, this.id, this.fromId,
      this.toId, this.dependency);
  final String fromText;
  final String toText;
  final String? suffix;
  final String? id;
  final String? fromId;
  final String? toId;
  final bool dependency;
}

class _Reader {
  _Reader(this.fallbackTitle);
  final String fallbackTitle;

  late final Topic root = Topic(id: newMmapId(), text: fallbackTitle);
  final floating = <Topic>[];
  final usedIds = <String>{};
  final notes = <Topic, List<String>>{};
  final boundaries = <String>{};
  final relations = <_PendingRelation>[];
  var section = _Section.tree;
  var rootSeen = false;

  /// Offene Überschriften (Ebene, Zweig) und Listeneinträge (Einrückung, Zweig).
  late List<(int, Topic)> headings = [(1, root)];
  var items = <(int, Topic)>[];
  Topic? last;

  AiMarkdownDocument read(String text) {
    usedIds.add(root.id);
    var lines = text.replaceAll('\r\n', '\n').split('\n');
    final fm = <String, String>{};
    if (lines.isNotEmpty && lines.first.trim() == '---') {
      final end = lines.indexWhere((l) => l.trim() == '---', 1);
      if (end > 0) {
        for (final l in lines.sublist(1, end)) {
          final m = RegExp(r'^([\w-]+):\s*(.*)$').firstMatch(l.trim());
          if (m != null) fm[m.group(1)!] = _yamlValue(m.group(2)!);
        }
        lines = lines.sublist(end + 1);
      }
    }
    final h1 = lines.where((l) => RegExp(r'^#(\s|$)').hasMatch(l)).length;
    // Mehrere H1 (KI hat neu gegliedert): Titel wird Hauptthema, H1 = Hauptzweige.
    if (h1 != 1) {
      root.text = fm['title'] ?? fallbackTitle;
      rootSeen = true;
      headings = [(0, root)];
    }
    for (final raw in lines) {
      _line(raw.replaceAll('\t', '    '));
    }
    for (final e in notes.entries) {
      final t = e.value.join('\n').trim();
      if (t.isNotEmpty) e.key.notesXhtml = notesFromPlainText(t);
    }
    final map = MindMap(root: root)..floatingTopics = floating;
    map.metadata
      ..title = fm['title']
      ..author = fm['author']
      // `date` = Stand der Map (Export schreibt das Änderungsdatum).
      ..modified = fm['date'] == null ? null : parseAiDate(fm['date']!);
    map.boundaries = [for (final id in boundaries) Boundary(topicId: id)];
    _resolveRelations(map);
    return AiMarkdownDocument(map, fm);
  }

  String _yamlValue(String v) {
    final s = v.trim();
    if (s.length >= 2 && s.startsWith('"') && s.endsWith('"')) {
      return s
          .substring(1, s.length - 1)
          .replaceAll(r'\n', '\n')
          .replaceAll(r'\"', '"')
          .replaceAll(r'\\', r'\');
    }
    if (s.length >= 2 && s.startsWith("'") && s.endsWith("'")) {
      return s.substring(1, s.length - 1).replaceAll("''", "'");
    }
    return s;
  }

  String _takeId(String? id) {
    if (id != null && _oid.hasMatch(id) && usedIds.add(id)) return id;
    final n = newMmapId();
    usedIds.add(n);
    return n;
  }

  Topic _parentForHeading(int level) {
    while (headings.length > 1 && headings.last.$1 >= level) {
      headings.removeLast();
    }
    return headings.last.$2;
  }

  void _line(String line) {
    if (line.trim().isEmpty) return;
    final h = _heading.firstMatch(line);
    if (h != null) {
      final level = h.group(1)!.length;
      final content = h.group(2) ?? '';
      final mark = _marker.firstMatch(content);
      items = [];
      if (mark != null) {
        section = switch (mark.group(1)) {
          'floating' => _Section.floating,
          'relations' => _Section.relations,
          'dependencies' => _Section.dependencies,
          _ => section,
        };
        headings = [(level, root)];
        last = null;
        return;
      }
      if (section == _Section.relations || section == _Section.dependencies) {
        section = _Section.tree;
      }
      if (section == _Section.tree && !rootSeen && level == 1) {
        rootSeen = true;
        _apply(root, content, keepRootId: true);
        last = root;
        return;
      }
      final t = Topic(id: '');
      _apply(t, content);
      if (section == _Section.floating) {
        while (headings.length > 1 && headings.last.$1 >= level) {
          headings.removeLast();
        }
        if (headings.length == 1) {
          floating.add(t);
        } else {
          headings.last.$2.children.add(t);
        }
      } else {
        _parentForHeading(level).children.add(t);
      }
      headings.add((level, t));
      last = t;
      return;
    }
    final m = _item.firstMatch(line);
    if (m != null) {
      final indent = m.group(1)!.length;
      final content = m.group(2)!;
      if (section == _Section.relations || section == _Section.dependencies) {
        _relation(content, section == _Section.dependencies);
        return;
      }
      while (items.isNotEmpty && items.last.$1 >= indent) {
        items.removeLast();
      }
      final t = Topic(id: '');
      _apply(t, content);
      if (items.isNotEmpty) {
        items.last.$2.children.add(t);
      } else if (section == _Section.floating && headings.length == 1) {
        floating.add(t);
      } else {
        headings.last.$2.children.add(t);
      }
      items.add((indent, t));
      last = t;
      return;
    }
    final target = last;
    if (target == null) return;
    final q = _quote.firstMatch(line);
    if (q != null) {
      (notes[target] ??= []).add(_unescape(q.group(1)!));
      return;
    }
    final a = _attr.firstMatch(line);
    if (a != null && _attribute(target, a.group(1)!, a.group(2), a.group(3)!.trim())) {
      return;
    }
    (notes[target] ??= []).add(_unescape(line.trim()));
  }

  void _apply(Topic t, String content, {bool keepRootId = false}) {
    var s = content.trim();
    final idm = _idComment.firstMatch(s);
    String? id;
    if (idm != null) {
      id = idm.group(1);
      s = s.substring(0, idm.start).trim();
    }
    // Übrige Kommentare entfernen.
    s = s.replaceAll(RegExp(r'\s*<!--.*?-->'), '').trim();
    if (keepRootId) {
      if (id != null && _oid.hasMatch(id)) {
        usedIds.remove(t.id);
        t.id = _takeId(id);
      } else {
        usedIds.add(t.id);
      }
    } else {
      t.id = _takeId(id);
    }
    final cb = _checkbox.firstMatch(s);
    if (cb != null) {
      final done = cb.group(1)!.toLowerCase() == 'x';
      final pct = cb.group(2) == null ? null : int.tryParse(cb.group(2)!);
      t.task.percentage = done ? 100 : (pct?.clamp(0, 100) ?? 0);
      s = s.substring(cb.end).trim();
    } else if (s.startsWith('✅')) {
      t.task.percentage = 100;
      s = s.substring('✅'.length).trim();
    } else if (s.startsWith('⬜')) {
      t.task.percentage = 0;
      s = s.substring('⬜'.length).trim();
    }
    t.text = _plain(s);
  }

  /// Entfernt Inline-Auszeichnung (**fett**, *kursiv*, `code`, [Text](url))
  /// außer an maskierten Zeichen.
  String _plain(String s) {
    if (s == aiEmptyText) return '';
    final escaped = <String>[];
    var p = s.replaceAllMapped(RegExp(r'\\([\\`*_\[\]<>#.)])'), (m) {
      escaped.add(m.group(1)!);
      return String.fromCharCode(0xE000 + escaped.length - 1);
    });
    p = p
        .replaceAll(RegExp(r'<br\s*/?>'), '\n')
        .replaceAllMapped(RegExp(r'(\*\*|__)(.+?)\1'), (m) => m.group(2)!)
        .replaceAllMapped(RegExp(r'(?<![\w*])\*(?!\s)(.+?)(?<!\s)\*'), (m) => m.group(1)!)
        .replaceAllMapped(RegExp(r'`([^`]*)`'), (m) => m.group(1)!)
        .replaceAllMapped(RegExp(r'\[([^\]]*)\]\(([^)\s]+)\)'), (m) => m.group(1)!);
    return p.replaceAllMapped(RegExp('[-]'),
        (m) {
      final i = m.group(0)!.codeUnitAt(0) - 0xE000;
      return i < escaped.length ? escaped[i] : m.group(0)!;
    });
  }

  /// Wendet eine Eigenschaftszeile an; false = nicht verstanden (→ Notiz).
  bool _attribute(Topic t, String key, String? sub, String value) {
    final task = t.task;
    switch (key) {
      case 'Priorität':
        final p = int.tryParse(value.replaceAll(RegExp(r'[^0-9]'), ''));
        if (p == null || p < 1 || p > 9) return false;
        task.priority = p;
      case 'Start' || 'Fällig':
        final d = parseAiDate(value);
        if (d == null) return false;
        if (key == 'Start') {
          task.startDate = d;
        } else {
          task.dueDate = d;
        }
      case 'Dauer' || 'Aufwand':
        final m = parseAiDuration(value);
        if (m == null) return false;
        if (key == 'Dauer') {
          task.durationMinutes = m;
        } else {
          task.effortMinutes = m;
        }
      case 'Meilenstein':
        task.milestone = _yes(value);
      case 'Ressourcen':
        task.resources = _list(value);
      case 'Symbole':
        final urns = <String>[];
        for (final part in _list(value)) {
          final urn = _icon(part);
          if (urn == null) return false;
          urns.add(urn);
        }
        t.icons = urns;
      case 'Tags':
        t.tags = _list(value);
      case 'Link':
        if (value.isEmpty) return false;
        final m = RegExp(r'^\[.*\]\((.+)\)$').firstMatch(value);
        var url = m?.group(1) ?? value;
        if (url.startsWith('<') && url.endsWith('>')) url = url.substring(1, url.length - 1);
        t.hyperlink = Hyperlink(url: url);
      case 'Anhang' || 'Bild':
        // Daten nicht im Text – nur zur Information gelesen.
        return true;
      case 'Eigenschaft':
        if (sub == null) return false;
        final pm = RegExp(r'^(.+?)(?:\s+\(([^)]*)\))?$').firstMatch(sub.trim())!;
        final name = pm.group(1)!.trim();
        final flags = (pm.group(2) ?? '').split(',').map((s) => s.trim());
        var type = 'text';
        for (final e in aiPropertyTypes.entries) {
          if (flags.contains(e.value)) type = e.key;
        }
        t.properties.removeWhere((p) => p.name == name);
        t.properties.add(CustomProperty(name: name, value: value, type: type));
      case 'Formel':
        if (!value.contains('=')) return false;
        t.formulas.add(value);
      case 'Umrandung':
        if (_yes(value)) boundaries.add(t.id);
      case 'Anmerkung':
        final c = Topic(id: '');
        _apply(c, value);
        t.callouts.add(c);
      case 'Fortschritt':
        final p = int.tryParse(value.replaceAll(RegExp(r'[^0-9]'), ''));
        if (p == null) return false;
        task.percentage = p.clamp(0, 100);
      case 'Erledigt':
        task.percentage = _yes(value) ? 100 : 0;
      default:
        return false;
    }
    return true;
  }

  bool _yes(String v) =>
      RegExp(r'^(ja|yes|true|wahr|x|1)$', caseSensitive: false).hasMatch(v.trim());

  List<String> _list(String v) =>
      v.split(RegExp(r'\s*[,;]\s*')).map((s) => s.trim()).where((s) => s.isNotEmpty).toList();

  String? _icon(String part) {
    final direct = stockIconFromName(part, mmapStockIconEmoji);
    if (direct != null) return direct;
    // „🚩 Flagge rot": Name nach dem Emoji, sonst das Emoji allein.
    final sp = part.indexOf(' ');
    if (sp > 0) {
      return stockIconFromName(part.substring(sp + 1), mmapStockIconEmoji) ??
          stockIconFromName(part.substring(0, sp), mmapStockIconEmoji);
    }
    return null;
  }

  void _relation(String content, bool dependency) {
    var s = content.trim();
    final idm = _idComment.firstMatch(s);
    if (idm != null) s = s.substring(0, idm.start).trim();
    final arrow = RegExp(r'\s+(?:→|->)\s+').firstMatch(s);
    if (arrow == null) return;
    final from = s.substring(0, arrow.start);
    var to = s.substring(arrow.end);
    String? suffix;
    final dash = to.indexOf(' — ');
    if (dash >= 0) {
      suffix = to.substring(dash + 3).trim();
      to = to.substring(0, dash);
    }
    relations.add(_PendingRelation(_plain(from.trim()), _plain(to.trim()),
        suffix == null ? null : _plain(suffix), idm?.group(1), idm?.group(2),
        idm?.group(3), dependency));
  }

  void _resolveRelations(MindMap map) {
    final all = <Topic>[];
    void walk(Topic t) {
      all.add(t);
      t.children.forEach(walk);
      t.callouts.forEach(walk);
    }

    walk(map.root);
    floating.forEach(walk);
    Topic? find(String? id, String text) {
      if (id != null) {
        for (final t in all) {
          if (t.id == id) return t;
        }
      }
      for (final t in all) {
        if (t.text == text) return t;
      }
      final lower = text.toLowerCase();
      for (final t in all) {
        if (t.text.toLowerCase() == lower) return t;
      }
      return null;
    }

    final relIds = <String>{};
    for (final r in relations) {
      final a = find(r.fromId, r.fromText);
      final b = find(r.toId, r.toText);
      if (a == null || b == null || identical(a, b)) continue;
      TaskDependency? dep;
      if (r.dependency) {
        dep = TaskDependency.finishToStart;
        for (final e in aiDependencyNames.entries) {
          if (r.suffix?.toLowerCase() == e.value.toLowerCase()) dep = e.key;
        }
      }
      final id = r.id != null && _oid.hasMatch(r.id!) && relIds.add(r.id!)
          ? r.id!
          : newMmapId();
      map.relationships.add(Relationship(
        id: id,
        fromId: a.id,
        toId: b.id,
        label: r.dependency ? '' : (r.suffix ?? ''),
        dependency: dep,
      ));
    }
  }
}

/// `2026-11-02`, `2026-11-02 08:00`, `2026-11-02T08:00:00` oder `02.11.2026`.
DateTime? parseAiDate(String v) {
  final s = v.trim();
  final iso = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})(?:[ T](\d{1,2}):(\d{2})(?::(\d{2}))?)?')
      .firstMatch(s);
  if (iso != null) {
    int g(int i) => int.parse(iso.group(i) ?? '0');
    return _valid(g(1), g(2), g(3), g(4), g(5));
  }
  final de = RegExp(r'^(\d{1,2})\.(\d{1,2})\.(\d{4})(?:\s+(\d{1,2}):(\d{2}))?').firstMatch(s);
  if (de != null) {
    int g(int i) => int.parse(de.group(i) ?? '0');
    return _valid(g(3), g(2), g(1), g(4), g(5));
  }
  return null;
}

DateTime? _valid(int y, int m, int d, int h, int min) {
  if (m < 1 || m > 12 || d < 1 || d > 31 || h > 23 || min > 59) return null;
  final r = DateTime(y, m, d, h, min);
  return r.month == m ? r : null;
}

/// `2 Tage`, `1 Tag`, `3 h`, `90 min`, `1,5 Tage` → Minuten (Tag = 8 h).
int? parseAiDuration(String v) {
  final m = RegExp(
    r'^(\d+(?:[.,]\d+)?)\s*(Werktage?|Arbeitstage?|Tage?|Tag\(e\)|d|Stunden?|Std\.?|h|Minuten?|min)?\.?$',
    caseSensitive: false,
  ).firstMatch(v.trim());
  if (m == null) return null;
  final n = double.parse(m.group(1)!.replaceAll(',', '.'));
  final unit = (m.group(2) ?? 'min').toLowerCase();
  final factor = unit.startsWith('min')
      ? 1
      : (unit.startsWith('st') || unit == 'h')
          ? 60
          : 480;
  return (n * factor).round();
}
