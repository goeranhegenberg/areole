// Eingabe-Befehle wie die Referenz 17 (reine Logik, je ein Undo-Schritt):
// Zweig aufteilen, Datum/Uhrzeit einfügen, Einfügen-Sonderformen,
// Beschriftung, Erinnerung, weitere Links.

import 'package:flutter/services.dart';

import '../../document/map_document.dart';
import '../../document/outline_text.dart';
import '../../document/topic_ids.dart';
import '../../format/mmap/mmap_ids.dart';
import '../../format/mmap/mmap_input.dart' show normalizeLabelName;
import '../../model/day_math.dart';
import '../../model/mind_map.dart';
import '../../model/words.dart';
import '../content/link_target.dart';

// Weiterleitung: die Wortzerlegung lebt in model/words.dart.
export '../../model/words.dart' show splitWords;

/// Platzhaltertexte neuer Zweige: Datum ersetzt sie statt davorzustehen.
const _placeholders = {
  'Hauptthema',
  'Hauptzweig',
  'Unterzweig',
  'Zweig',
  'Anmerkung',
  'Freie Anmerkung',
};

/// Formate für „Datum und Uhrzeit einfügen“ (Alt+Strg+D). Das erste ist das
/// Format von Strg+Umschalt+D (deutsche Kurzform wie Windows).
enum DateTimeStyle {
  dateTime('19.11.2026 15:42'),
  date('19.11.2026'),
  dateShortYear('19.11.26'),
  dateLong('Donnerstag, 19. November 2026'),
  dateMonth('19. November 2026'),
  time('15:42'),
  isoDate('2026-11-19 (sortierbar)'),
  isoDateTime('2026-11-19 15:42 (sortierbar)');

  const DateTimeStyle(this.example);

  /// Beispiel für die Auswahlliste.
  final String example;
}

String _two(int v) => v.toString().padLeft(2, '0');

/// Text für [d] im Stil [style].
String formatDateTime(DateTime d, DateTimeStyle style) {
  final date = '${_two(d.day)}.${_two(d.month)}.${d.year}';
  final time = '${_two(d.hour)}:${_two(d.minute)}';
  final iso = '${d.year}-${_two(d.month)}-${_two(d.day)}';
  return switch (style) {
    DateTimeStyle.dateTime => '$date $time',
    DateTimeStyle.date => date,
    DateTimeStyle.dateShortYear =>
      '${_two(d.day)}.${_two(d.month)}.${_two(d.year % 100)}',
    DateTimeStyle.dateLong =>
      '${germanWeekdays[d.weekday - 1]}, ${d.day}. ${germanMonths[d.month - 1]} ${d.year}',
    DateTimeStyle.dateMonth => '${d.day}. ${germanMonths[d.month - 1]} ${d.year}',
    DateTimeStyle.time => time,
    DateTimeStyle.isoDate => iso,
    DateTimeStyle.isoDateTime => '$iso $time',
  };
}

/// Text eines Zweigs nach dem Einfügen von [stamp]: ersetzt den Platzhalter,
/// sonst am Anfang (Referenz: „an Stelle des Standard-Zweigtextes oder am
/// Anfang des vorhandenen Textes“).
String textWithStamp(String text, String stamp) {
  final t = text.trim();
  if (t.isEmpty || _placeholders.contains(t)) return stamp;
  return '$stamp $text';
}


abstract final class InputActions {
  // ------------------------------------------------------------ Aufteilen

  /// Lässt sich [t] aufteilen (mindestens zwei Wörter)?
  static bool canSplit(Topic t) => splitWords(t.text).length > 1;

  /// Zweig aufteilen wie die Referenz (Alt+Strg+Enter / Alt+Strg+Einfg):
  /// das erste Wort bleibt im Zweig, jedes weitere wird ein neuer Zweig
  /// danach ([asSubtopics] = false) bzw. ein Unterzweig. Am Hauptthema und an
  /// freien Anmerkungen gibt es keine Nebenzweige – dort entstehen
  /// Unterzweige. Anders als in der Referenz rückgängig machbar.
  static void splitSelection(MapDocument doc, {required bool asSubtopics}) {
    final targets = doc.selectedTopics.where(canSplit).toList();
    if (targets.isEmpty) return;
    final created = <Topic>[];
    doc.mutate(
      asSubtopics ? 'Als mehrere Unterzweige' : 'Als mehrere Zweige',
      () {
        for (final t in targets) {
          final words = splitWords(t.text);
          t
            ..text = words.first
            ..fontRanges = [];
          final fresh = [
            for (final w in words.skip(1)) Topic(id: newTopicId(), text: w),
          ];
          created.addAll(fresh);
          final parent = doc.parentOf(t);
          if (asSubtopics || parent == null) {
            t.collapsed = false;
            t.children.addAll(fresh);
          } else {
            final i = parent.children.indexOf(t);
            parent.children.insertAll(i + 1, fresh);
          }
        }
      },
    );
    doc.markFresh(created);
    doc.setSelection([
      ...targets.map((t) => t.id),
      ...created.map((t) => t.id),
    ]);
  }

  /// Im Editiermodus an der Cursorposition teilen (Alt+Umschalt+↓ / →): der
  /// Text rechts vom Cursor wird ein neuer Nebenzweig bzw. Unterzweig.
  /// [text] ist der aktuelle Editortext, [caret] die Position.
  static Topic? splitAtCaret(
    MapDocument doc,
    String topicId,
    String text,
    int caret, {
    required bool asSubtopic,
  }) {
    final t = doc.findById(topicId);
    if (t == null) return null;
    final at = caret.clamp(0, text.length);
    final left = text.substring(0, at).trimRight();
    final right = text.substring(at).trim();
    if (right.isEmpty) return null;
    final parent = doc.parentOf(t);
    late Topic fresh;
    doc.mutate(asSubtopic ? 'Als Unterzweig' : 'Als Zweig', () {
      t
        ..text = left
        ..fontRanges = [];
      fresh = Topic(id: newTopicId(), text: right);
      if (asSubtopic || parent == null) {
        t.collapsed = false;
        t.children.insert(0, fresh);
      } else {
        parent.children.insert(parent.children.indexOf(t) + 1, fresh);
      }
    });
    doc.markFresh([fresh]);
    return fresh;
  }

  // ------------------------------------------------------------ Datum

  /// Strg+Umschalt+D / Alt+Strg+D: Datum/Uhrzeit in alle gewählten Zweige.
  static void insertDateTime(
    MapDocument doc,
    DateTime when,
    DateTimeStyle style,
  ) {
    final sel = doc.selectedTopics;
    if (sel.isEmpty) return;
    final stamp = formatDateTime(when, style);
    doc.mutate('Datum und Uhrzeit einfügen', () {
      for (final t in sel) {
        final placeholder = textWithStamp(t.text, stamp) == stamp;
        if (placeholder || t.fontRanges.isEmpty) {
          t.text = textWithStamp(t.text, stamp);
          t.fontRanges = [];
        } else {
          // Zeichenformate rücken um den eingefügten Text nach hinten.
          final shift = stamp.length + 1;
          t.text = '$stamp ${t.text}';
          for (final r in t.fontRanges) {
            r
              ..from += shift
              ..to += shift;
          }
        }
        t.textMissing = false;
      }
    });
  }

  // ------------------------------------------------------------ Einfügen

  /// Strg+Umschalt+V: Inhalt der Zwischenablage als Anmerkung(en) am Zweig.
  static Future<bool> pasteAsCallout(MapDocument doc) async {
    final owner = doc.primary;
    if (owner == null || doc.isRoot(owner)) return false;
    final topics = await doc.clipboardTopics();
    if (topics == null || topics.isEmpty) return false;
    doc.mutate('Als Anmerkung einfügen', () => owner.callouts.addAll(topics));
    doc.markFresh(topics);
    doc.setSelection(topics.map((t) => t.id));
    return true;
  }

  /// Alt+Strg+V: als nächsten Zweig (Nebenzweig nach der Auswahl); am
  /// Hauptthema als Hauptzweige.
  static Future<bool> pasteAsNextTopic(MapDocument doc) async {
    final cur = doc.primary;
    if (cur == null) return false;
    final topics = await doc.clipboardTopics();
    if (topics == null || topics.isEmpty) return false;
    final parent = doc.isRoot(cur) ? null : doc.parentOf(cur);
    doc.mutate('Als nächsten Zweig einfügen', () {
      if (parent == null) {
        if (doc.isRoot(cur)) {
          cur.children.addAll(topics);
        } else {
          // Freie Anmerkung: neue freie Anmerkungen darunter.
          var dy = 12.0;
          for (final t in topics) {
            t
              ..offsetX = cur.offsetX
              ..offsetY = (cur.offsetY ?? 0) + dy;
            dy += 12;
            doc.map.floatingTopics.add(t);
          }
        }
      } else {
        parent.children.insertAll(parent.children.indexOf(cur) + 1, topics);
      }
    });
    doc.markFresh(topics);
    doc.setSelection(topics.map((t) => t.id));
    return true;
  }

  /// Text der Systemzwischenablage (bzw. interner Gliederungstext).
  static Future<String?> clipboardText(MapDocument doc) async {
    try {
      final t = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
      if (t != null && t.isNotEmpty) return t;
    } catch (_) {
      // Ohne Plattform-Zwischenablage (Tests): interne Themen als Text.
    }
    final topics = await doc.clipboardTopics();
    return topics == null ? null : topicsToOutline(topics);
  }

  /// Alt+Strg+Umschalt+V „Innerhalb einfügen“: Text an den Zweigtext hängen.
  static Future<bool> pasteInside(MapDocument doc) async {
    final t = doc.primary;
    if (t == null) return false;
    final raw = await clipboardText(doc);
    final add = raw?.replaceAll(RegExp(r'\s*\r?\n\s*'), ' ').trim();
    if (add == null || add.isEmpty) return false;
    doc.mutate('Innerhalb einfügen', () {
      final sep = t.text.isEmpty || t.text.endsWith(' ') ? '' : ' ';
      t
        ..text = '${t.text}$sep$add'
        ..textMissing = false;
    });
    return true;
  }

  /// „Unformatierten Text einfügen“: nur der Text, ohne Formate/Elemente.
  static Future<bool> pastePlainText(MapDocument doc) async {
    final raw = await clipboardText(doc);
    if (raw == null || raw.trim().isEmpty) return false;
    final topics = outlineToTopics(raw);
    if (topics.isEmpty) return false;
    final parent = doc.primary ?? doc.map.root;
    doc.mutate('Unformatierten Text einfügen', () {
      parent.collapsed = false;
      parent.children.addAll(topics);
    });
    doc.markFresh(topics);
    doc.setSelection(topics.map((t) => t.id));
    return true;
  }

  /// „Link einfügen“: Text der Zwischenablage als Link (URL, E-Mail, Pfad,
  /// Zweig-Link aus „Als Link kopieren“).
  static Future<bool> pasteAsLink(MapDocument doc) async {
    final raw = (await clipboardText(doc))?.trim();
    if (raw == null || raw.isEmpty || raw.contains('\n')) return false;
    final url = linkFromClipboard(raw);
    if (url == null) return false;
    addLink(doc, Hyperlink(url: url, absolute: !_isRelative(url)));
    return true;
  }

  static bool _isRelative(String url) =>
      LinkTarget.topicIdOf(url) != null ||
      (!url.contains(':') && !url.startsWith('/') && !url.startsWith(r'\'));

  /// Gültiges Link-Ziel aus Zwischenablagen-Text, sonst null.
  static String? linkFromClipboard(String text) {
    final t = text.trim();
    if (LinkTarget.topicIdOf(t) != null || t.contains('#xpointer(')) return t;
    if (RegExp(r'^[\w.+-]+@[\w-]+\.[\w.-]+$').hasMatch(t)) return 'mailto:$t';
    if (t.toLowerCase().startsWith('mailto:')) return t;
    if (LinkTarget.isWeb(t)) return LinkTarget.normalizeWeb(t);
    if (RegExp(r'^[a-zA-Z]:[\\/]').hasMatch(t) ||
        t.startsWith(r'\\') ||
        t.startsWith('/') ||
        t.startsWith('file:')) {
      return t;
    }
    return null;
  }

  /// „Notizen einfügen“: Text der Zwischenablage an die Notiz hängen.
  static Future<bool> pasteAsNotes(MapDocument doc) async {
    final t = doc.primary;
    if (t == null) return false;
    final raw = await clipboardText(doc);
    if (raw == null || raw.trim().isEmpty) return false;
    final para = [
      for (final line in raw.split(RegExp(r'\r?\n'))) '<p>${_escape(line)}</p>',
    ].join();
    doc.mutate('Notizen einfügen', () {
      final old = t.notesXhtml;
      t.notesXhtml = old == null || old.isEmpty
          ? '<html xmlns="http://www.w3.org/1999/xhtml"><body>$para</body></html>'
          : old.contains('</body>')
          ? old.replaceFirst('</body>', '$para</body>')
          : '$old$para';
    });
    return true;
  }

  /// Wie die XML-Serialisierung der Datei (`>` bleibt stehen).
  static String _escape(String s) =>
      s.replaceAll('&', '&amp;').replaceAll('<', '&lt;');

  /// Alt+Strg+C „Als Link kopieren“: Link auf den gewählten Zweig (in eine
  /// gespeicherte Map mit Pfad davor) in die Zwischenablage.
  static Future<String?> copyAsLink(MapDocument doc) async {
    final t = doc.primary;
    if (t == null) return null;
    final url = LinkTarget.topicUrl(t.id);
    try {
      await Clipboard.setData(ClipboardData(text: url));
    } catch (_) {
      // Tests ohne Plattform-Zwischenablage.
    }
    return url;
  }

  // ------------------------------------------------------------ Links

  /// Weiteren Link anhängen (der erste landet in [Topic.hyperlink]).
  static void addLink(MapDocument doc, Hyperlink link) {
    final sel = doc.selectedTopics;
    if (sel.isEmpty) return;
    doc.mutate('Link einfügen', () {
      for (final t in sel) {
        if (t.allLinks.any((l) => l.url == link.url)) continue;
        if (t.hyperlink == null) {
          t.hyperlink = link.copy()..id = null;
        } else {
          t.moreLinks.add(link.copy()..id = newMmapId());
        }
      }
    });
  }

  /// Link [index] (0 = erster) am Zweig [topicId] entfernen; der nächste
  /// rückt nach.
  static void removeLink(MapDocument doc, String topicId, int index) {
    final t = doc.findById(topicId);
    if (t == null || index >= t.allLinks.length) return;
    doc.mutate('Link entfernen', () {
      if (index == 0) {
        t.hyperlink = t.moreLinks.isEmpty
            ? null
            : (t.moreLinks.removeAt(0)..id = null);
      } else {
        t.moreLinks.removeAt(index - 1);
      }
    });
  }

  /// Link [index] eine Stelle nach oben (Referenz: „Nach oben verschieben“).
  static void moveLinkUp(MapDocument doc, String topicId, int index) {
    final t = doc.findById(topicId);
    if (t == null || index <= 0 || index >= t.allLinks.length) return;
    doc.mutate('Link verschieben', () {
      final all = t.allLinks;
      final l = all.removeAt(index);
      all.insert(index - 1, l);
      t.hyperlink = all.first.copy()..id = null;
      t.moreLinks = [for (final m in all.skip(1)) m.copy()..id ??= newMmapId()];
    });
  }

  // ------------------------------------------------------------ Beschriftung

  /// Beschriftung setzen/entfernen ([name] leer = entfernen).
  static void setLabel(MapDocument doc, String topicId, String? name) {
    final t = doc.findById(topicId);
    if (t == null) return;
    final n = name == null ? null : normalizeLabelName(name);
    doc.mutate(
      n == null || n.isEmpty ? 'Beschriftung entfernen' : 'Beschriftung',
      () => t.label = n == null || n.isEmpty ? null : n,
    );
  }

  /// Beschriftungen der Map (für Links auf beschriftete Zweige).
  static Map<String, Topic> labels(MindMap map) => {
    for (final t in map.allTopics) ?t.label: t,
  };

  // ------------------------------------------------------------ Erinnerung

  static void setReminder(MapDocument doc, String topicId, TopicReminder? r) {
    final t = doc.findById(topicId);
    if (t == null) return;
    doc.mutate(
      r == null ? 'Erinnerung entfernen' : 'Erinnerung',
      () => t.reminder = r,
    );
  }

  /// „Verwerfen“: Serien springen zum nächsten Termin, sonst erledigt.
  static void dismissReminder(MapDocument doc, String topicId) {
    final t = doc.findById(topicId);
    final r = t?.reminder;
    if (r == null) return;
    doc.mutate('Erinnerung verwerfen', () {
      final next = r.nextOccurrence();
      final now = DateTime.now();
      if (next == null) {
        r
          ..dismissed = true
          ..snoozeUntil = null;
        return;
      }
      var n = next;
      // Verpasste Termine einer Serie überspringen.
      while (n.isBefore(now)) {
        r.due = n;
        n = r.nextOccurrence()!;
      }
      r
        ..due = n
        ..snoozeUntil = null;
    });
  }

  /// „Erneut erinnern“ in [delay].
  static void snoozeReminder(
    MapDocument doc,
    String topicId,
    Duration delay, {
    DateTime? now,
  }) {
    final r = doc.findById(topicId)?.reminder;
    if (r == null) return;
    doc.mutate(
      'Erneut erinnern',
      () => r.snoozeUntil = (now ?? DateTime.now()).add(delay),
    );
  }
}
