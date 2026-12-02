// OPML 2.0 - Gliederungsformat vieler Outliner (Import und Export).
//
// Abbildung: ein `outline` = ein Thema (`text`), `_note` = Notiz als Klartext,
// `type="link"` + `url` = Hyperlink. Haken: `_complete="true"` (Workflowy,
// Dynalist auch `complete`), `_status="checked|unchecked|indeterminate"`
// (OmniOutliner), `checkbox="true"` (Dynalist, offen); Zwischenstände
// schreibt Areole zusätzlich als `_areoleProgress`. Tags = `category`
// (durch Kommas getrennt), eingeklappte Zweige = `head/expansionState`
// (Zeilennummern der aufgeklappten Einträge wie in der OPML-Spezifikation),
// Autor = `ownerName`, Erstelldatum = `dateCreated`. Hat der `body` genau ein
// äußeres `outline`, wird es zum Zentralthema, sonst wird der Titel zum
// Zentralthema und alle äußeren `outline`s zu Hauptästen. Freie Zweige
// stehen als weitere äußere `outline`s mit `_areoleFloating="true"` darin.
//
// Unbekannte Attribute (`_mirrorRoot`, `colorLabel`, `created` …) und
// Kopf-Elemente (`ownerEmail`, `docs` …) hängen als `ForeignSource('opml', …)`
// an Zweig bzw. Map und werden beim Zurückschreiben übernommen.

import 'package:xml/xml.dart';

import '../../model/mind_map.dart';
import '../mmap/mmap_ids.dart';
import '../notes_xhtml.dart';

class OpmlFormat {
  OpmlFormat._();

  /// Kennzeichnet äußere outlines, die in Areole freie Zweige sind.
  static const floatingAttribute = '_areoleFloating';

  /// Fortschritt zwischen 0 und 100 (nur Areole; andere sehen `_status`).
  static const progressAttribute = '_areoleProgress';

  /// Format-ID der Rohdaten in `ForeignSource`.
  static const formatId = 'opml';

  /// Attribute, die Areole selbst liest und schreibt.
  static const _known = {
    'text', 'title', '_note', 'note', 'type', 'url', 'htmlUrl', '_complete', //
    'complete', '_status', 'checkbox', 'category', progressAttribute,
    floatingAttribute,
  };

  /// Kopf-Elemente, die Areole selbst schreibt.
  static const _knownHead = {
    'title', 'dateCreated', 'expansionState', 'ownerName', //
  };

  /// OPML-Text → [MindMap]. Wirft [FormatException] bei ungültigem OPML.
  static MindMap import(String opml, {String fallbackTitle = 'OPML'}) {
    final XmlDocument doc;
    try {
      doc = XmlDocument.parse(opml);
    } on XmlException catch (e) {
      throw FormatException('Keine gültige OPML-Datei: ${e.message}');
    }
    final root = doc.rootElement;
    if (root.name.local != 'opml') {
      throw FormatException(
          'Keine OPML-Datei: Wurzel ist <${root.name.local}> statt <opml>.');
    }
    final head = root.getElement('head');
    final title = head?.getElement('title')?.innerText.trim();
    final body = root.getElement('body');
    final all = body?.findElements('outline').toList() ?? const [];
    // Freie Zweige schreibt Areole als weitere äußere outlines mit
    // `_areoleFloating="true"` – andere Programme sehen sie als Einträge.
    bool floating(XmlElement o) => o.getAttribute(floatingAttribute) == 'true';
    final summits = [for (final o in all) _topic(o)];
    final outlines = [
      for (var i = 0; i < all.length; i++)
        if (!floating(all[i])) summits[i],
    ];
    final Topic central;
    if (outlines.length == 1) {
      central = outlines.single;
    } else {
      central = Topic(
        id: newMmapId(),
        text: title == null || title.isEmpty ? fallbackTitle : title,
        children: outlines,
      );
    }
    final map = MindMap(root: central)
      ..floatingTopics = [
        for (var i = 0; i < all.length; i++)
          if (floating(all[i])) summits[i],
      ];
    final expansion = head?.getElement('expansionState');
    if (expansion != null) _applyExpansion(summits, expansion.innerText);
    final owner = head?.getElement('ownerName')?.innerText.trim();
    if (owner != null && owner.isNotEmpty) map.metadata.author = owner;
    final created = _parseRfc822(head?.getElement('dateCreated')?.innerText);
    if (created != null) map.metadata.created = created;
    final extraHead = [
      for (final e in head?.childElements ?? const <XmlElement>[])
        if (!_knownHead.contains(e.name.local)) e.copy(),
    ];
    if (extraHead.isNotEmpty) map.source = ForeignSource(formatId, extraHead);
    // Der Titel ist meist nur der Text des Hauptthemas (so schreibt Areole).
    map.metadata.title =
        title == null || title.isEmpty || title == central.text ? null : title;
    return map;
  }

  /// `expansionState`: für jede Zahl X (aufsteigend) die X-te sichtbare
  /// Zeile aufklappen; alles mit Unterzweigen, was zu bleibt, ist eingeklappt.
  static void _applyExpansion(List<Topic> summits, String state) {
    final visible = [...summits];
    final open = Set<Topic>.identity();
    for (final part in state.split(',')) {
      final x = int.tryParse(part.trim());
      if (x == null || x < 0 || x >= visible.length) continue;
      final t = visible[x];
      if (open.add(t)) visible.insertAll(x + 1, t.children);
    }
    void walk(Topic t) {
      if (t.children.isNotEmpty && !open.contains(t)) t.collapsed = true;
      t.children.forEach(walk);
    }

    summits.forEach(walk);
  }

  /// Zeilennummern der aufgeklappten Zweige (null = nichts eingeklappt).
  static String? _expansionState(List<Topic> summits) {
    var any = false;
    final open = <int>[];
    var line = 0;
    void walk(Topic t) {
      final at = line++;
      if (t.children.isEmpty) return;
      if (t.collapsed) {
        any = true;
        return;
      }
      open.add(at);
      t.children.forEach(walk);
    }

    summits.forEach(walk);
    return any ? open.join(',') : null;
  }

  static Topic _topic(XmlElement o) {
    final t = Topic(
      id: newMmapId(),
      text: o.getAttribute('text') ?? o.getAttribute('title') ?? '',
      children: [for (final c in o.findElements('outline')) _topic(c)],
    );
    final note = o.getAttribute('_note') ?? o.getAttribute('note');
    if (note != null && note.trim().isNotEmpty) {
      t.notesXhtml = notesFromPlainText(note);
    }
    final url = o.getAttribute('url') ?? o.getAttribute('htmlUrl');
    if (url != null && url.isNotEmpty) {
      t.hyperlink = Hyperlink(url: url, absolute: _isAbsolute(url));
    }
    t.source = ForeignSource(formatId, {
      for (final a in o.attributes) a.name.qualified: a.value,
    });
    t.task.percentage = _progress(o);
    final category = o.getAttribute('category');
    if (category != null) {
      t.tags = [
        for (final c in category.split(','))
          if (c.trim().replaceFirst(RegExp(r'^/'), '') case final tag
              when tag.isNotEmpty)
            tag,
      ];
    }
    return t;
  }

  /// Absolute Adresse (Schema, Laufwerk, `/`, `\\`, Sprung `#`)?
  static bool _isAbsolute(String url) =>
      RegExp(r'^([a-zA-Z][\w+.\-]*:|[\\/#])').hasMatch(url);

  /// Haken bzw. Fortschritt der verbreiteten Outliner, null = keiner.
  static int? _progress(XmlElement o) {
    final own = int.tryParse(o.getAttribute(progressAttribute) ?? '');
    if (own != null) return own.clamp(0, 100);
    bool isTrue(String name) => o.getAttribute(name)?.toLowerCase() == 'true';
    if (isTrue('_complete') || isTrue('complete')) return 100;
    switch (o.getAttribute('_status')?.toLowerCase()) {
      case 'checked':
        return 100;
      case 'unchecked':
        return 0;
      case 'indeterminate':
        return 50;
    }
    return isTrue('checkbox') ? 0 : null;
  }

  /// [MindMap] → OPML 2.0 (eingerückt, UTF-8).
  static String export(MindMap map) {
    final b = XmlBuilder();
    b.declaration(encoding: 'UTF-8');
    b.element('opml', attributes: {'version': '2.0'}, nest: () {
      b.element('head', nest: () {
        b.element('title', nest: map.metadata.title ?? map.root.text);
        final created = map.metadata.created;
        if (created != null) {
          b.element('dateCreated', nest: _rfc822(created));
        }
        final expansion = _expansionState([map.root, ...map.floatingTopics]);
        if (expansion != null) b.element('expansionState', nest: expansion);
        final author = map.metadata.author;
        if (author != null && author.isNotEmpty) {
          b.element('ownerName', nest: author);
        }
        final extra = sourceOf(map.source, formatId);
        if (extra is List<XmlElement>) {
          for (final e in extra) {
            b.xml(e.toXmlString());
          }
        }
      });
      b.element('body', nest: () {
        _outline(b, map.root);
        for (final f in map.floatingTopics) {
          _outline(b, f, floating: true);
        }
      });
    });
    return b.buildDocument().toXmlString(pretty: true, indent: '  ');
  }

  static void _outline(XmlBuilder b, Topic t, {bool floating = false}) {
    final attrs = <String, String>{
      'text': t.text,
      if (floating) floatingAttribute: 'true',
    };
    final raw = sourceOf(t.source, formatId);
    final src = raw is Map<String, String> ? raw : const <String, String>{};
    final notes = t.notesXhtml;
    if (notes != null) {
      final plain = notesToPlainText(notes);
      final key = src.containsKey('note') && !src.containsKey('_note')
          ? 'note'
          : '_note';
      if (plain.isNotEmpty) attrs[key] = plain;
    }
    final link = t.hyperlink;
    if (link != null && link.url == (src['url'] ?? src['htmlUrl'])) {
      // Wie gelesen (z. B. type="rss" mit htmlUrl).
      for (final k in ['type', 'url', 'htmlUrl']) {
        if (src[k] != null) attrs[k] = src[k]!;
      }
    } else if (link != null) {
      attrs['type'] = 'link';
      attrs['url'] = link.url;
    } else if (src['type'] != null && src['type'] != 'link') {
      attrs['type'] = src['type']!;
    }
    final p = t.task.percentage;
    if (p != null) {
      if (p == 100) attrs['_complete'] = 'true';
      if (p == 100 && src.containsKey('complete')) attrs['complete'] = 'true';
      if (src.containsKey('checkbox')) attrs['checkbox'] = src['checkbox']!;
      attrs['_status'] = switch (p) {
        100 => 'checked',
        0 => 'unchecked',
        _ => 'indeterminate',
      };
      if (p != 0 && p != 100) attrs[progressAttribute] = '$p';
    }
    if (t.tags.isNotEmpty) attrs['category'] = t.tags.join(',');
    for (final e in src.entries) {
      if (!_known.contains(e.key) && !attrs.containsKey(e.key)) {
        attrs[e.key] = e.value;
      }
    }
    b.element('outline', attributes: attrs, nest: () {
      for (final c in t.children) {
        _outline(b, c);
      }
    });
  }

  /// `Mon, 02 Nov 2026 07:30:00 GMT` (auch mit `+0100`) → Ortszeit.
  static DateTime? _parseRfc822(String? s) {
    if (s == null) return null;
    final m = RegExp(r'(\d{1,2})\s+([A-Za-z]{3})\w*\s+(\d{4})\s+(\d{1,2}):(\d{2})'
            r'(?::(\d{2}))?\s*(GMT|UTC|Z|[+-]\d{4})?')
        .firstMatch(s);
    if (m == null) return DateTime.tryParse(s.trim());
    const months = [
      'jan', 'feb', 'mar', 'apr', 'may', 'jun', //
      'jul', 'aug', 'sep', 'oct', 'nov', 'dec',
    ];
    final month = months.indexOf(m.group(2)!.toLowerCase()) + 1;
    if (month == 0) return null;
    var d = DateTime.utc(int.parse(m.group(3)!), month, int.parse(m.group(1)!),
        int.parse(m.group(4)!), int.parse(m.group(5)!), int.parse(m.group(6) ?? '0'));
    final zone = m.group(7);
    if (zone != null && (zone.startsWith('+') || zone.startsWith('-'))) {
      final minutes =
          int.parse(zone.substring(1, 3)) * 60 + int.parse(zone.substring(3));
      d = d.subtract(Duration(minutes: zone.startsWith('+') ? minutes : -minutes));
    }
    return d.toLocal();
  }

  static String _rfc822(DateTime d) {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final u = d.toUtc();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${days[u.weekday - 1]}, ${two(u.day)} ${months[u.month - 1]} '
        '${u.year} ${two(u.hour)}:${two(u.minute)}:${two(u.second)} GMT';
  }
}
