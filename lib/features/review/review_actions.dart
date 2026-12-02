// Kommentare am Zweig (Referenz 17, Register „Überprüfen"): anlegen,
// beantworten, ändern, löschen, zum vorigen/nächsten kommentierten Zweig.
//
// Jede Änderung ist ein Undo-Schritt (`MapDocument.mutate`). Die Referenz kennt
// keine Fäden: eine Antwort ist ein weiterer Kommentar in derselben Liste
// (in Areole mit „@Name: " am Anfang).

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../document/map_document.dart';
import '../../model/mind_map.dart';

/// Name, unter dem neue Kommentare gespeichert werden (wie der Benutzername
/// in den Optionen der Referenz). Gespeichert in SharedPreferences.
abstract final class CommentAuthor {
  static const _key = 'areole.review.author';
  static final name = ValueNotifier<String>(_fallback());

  static String _fallback() {
    const env = String.fromEnvironment('AREOLE_USER');
    return env.isNotEmpty ? env : 'Ich';
  }

  static Future<void> load({String? systemName}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final v = prefs.getString(_key);
      if (v != null && v.trim().isNotEmpty) {
        name.value = v;
      } else if (systemName != null && systemName.trim().isNotEmpty) {
        name.value = systemName.trim();
      }
    } on Object {
      // Ohne Einstellungen (Tests) bleibt der Standardname.
    }
  }

  static Future<void> set(String value) async {
    final v = value.trim();
    if (v.isEmpty) return;
    name.value = v;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, v);
    } on Object {
      // Nicht dauerhaft speicherbar – gilt für diese Sitzung.
    }
  }
}

abstract final class CommentActions {
  /// Uhr für Tests.
  static DateTime Function() now = DateTime.now;

  /// Neuer Kommentar am Zweig [topicId] (ohne Sekundenbruchteile, wie die
  /// Datei sie speichert).
  static TopicComment? add(
    MapDocument doc,
    String topicId,
    String text, {
    String? author,
  }) {
    final t = doc.findById(topicId);
    final v = text.trim();
    if (t == null || v.isEmpty) return null;
    final n = now();
    final c = TopicComment(
      text: v,
      author: author ?? CommentAuthor.name.value,
      dateTime: DateTime(n.year, n.month, n.day, n.hour, n.minute, n.second),
    );
    doc.mutate('Kommentar hinzufügen', () => t.comments.add(c));
    return c;
  }

  /// Antwort auf den Kommentar [index]: neuer Kommentar „@Autor: …".
  static TopicComment? reply(
    MapDocument doc,
    String topicId,
    int index,
    String text,
  ) {
    final t = doc.findById(topicId);
    if (t == null || index < 0 || index >= t.comments.length) return null;
    final to = t.comments[index].author.trim();
    final v = text.trim();
    if (v.isEmpty) return null;
    return add(doc, topicId, to.isEmpty ? v : '@$to: $v');
  }

  static void edit(MapDocument doc, String topicId, int index, String text) {
    final t = doc.findById(topicId);
    final v = text.trim();
    if (t == null || index < 0 || index >= t.comments.length) return;
    if (v.isEmpty || t.comments[index].text == v) return;
    doc.mutate('Kommentar ändern', () => t.comments[index].text = v);
  }

  static void delete(MapDocument doc, String topicId, int index) {
    final t = doc.findById(topicId);
    if (t == null || index < 0 || index >= t.comments.length) return;
    doc.mutate('Kommentar löschen', () => t.comments.removeAt(index));
  }

  /// Entfernt alle Kommentare der Zweige [ids] (Referenz: „Entfernen").
  static void deleteAll(MapDocument doc, Iterable<String> ids) {
    final topics = [
      for (final id in ids)
        if (doc.findById(id) case final t? when t.comments.isNotEmpty) t,
    ];
    if (topics.isEmpty) return;
    doc.mutate('Kommentare entfernen', () {
      for (final t in topics) {
        t.comments.clear();
      }
    });
  }

  /// Kommentierte Zweige in Dokumentreihenfolge (Hauptbaum mit Anmerkungen,
  /// freie Zweige, Zusammenfassungen).
  static List<Topic> commented(MindMap map) {
    final out = <Topic>[];
    map.visitTopics((t, _, _) {
      if (t.comments.isNotEmpty) out.add(t);
    });
    return out;
  }

  /// Nächster (bzw. voriger) kommentierter Zweig nach dem Fokus, ringsum.
  static Topic? step(MapDocument doc, {bool forward = true}) {
    final list = commented(doc.map);
    if (list.isEmpty) return null;
    final cur = doc.primary;
    final i = cur == null ? -1 : list.indexWhere((t) => identical(t, cur));
    if (i < 0) return forward ? list.first : list.last;
    return list[(i + (forward ? 1 : -1)) % list.length];
  }
}
