// Map-Statistiken (Referenz 17: Überprüfen → Map-Statistiken bzw.
// Datei → Eigenschaften → Statistik): Zahl der Zweige (alle Typen), Wörter,
// Links, Notizen, Bilder, Verbindungen, Umrandungen – genauso gezählt, wie
// die Referenz sie als `ap:Statistics` in die Datei schreibt (Wörter =
// durch Leerraum getrennte Teile der Zweigtexte).

import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../../model/mind_map.dart';
import '../../model/words.dart';

// Weiterleitung: die Wortzählung lebt in model/words.dart.
export '../../model/words.dart' show wordCount;

class MapStatistics {
  const MapStatistics({
    required this.topics,
    required this.mainTopics,
    required this.subtopics,
    required this.callouts,
    required this.floating,
    required this.words,
    required this.hyperlinks,
    required this.notes,
    required this.pictures,
    required this.attachments,
    required this.relationships,
    required this.boundaries,
    required this.tasks,
    required this.done,
  });

  /// Alle Zweige einschließlich Hauptthema, Anmerkungen, freier Anmerkungen.
  final int topics;
  final int mainTopics;
  final int subtopics;
  final int callouts;
  final int floating;
  final int words;
  final int hyperlinks;
  final int notes;
  final int pictures;
  final int attachments;
  final int relationships;
  final int boundaries;

  /// Zweige mit Aufgabeninfo bzw. davon erledigt (100 %).
  final int tasks;
  final int done;

  factory MapStatistics.of(MindMap map) {
    var topics = 0, main = 0, sub = 0, callouts = 0, floating = 0;
    var words = 0, links = 0, notes = 0, pics = 0, files = 0;
    var tasks = 0, done = 0;
    void count(Topic t) {
      topics++;
      words += wordCount(t.text);
      if (t.hyperlink != null) links++;
      if ((t.notesXhtml ?? '').isNotEmpty) notes++;
      if (t.image != null) pics++;
      files += t.attachments.length;
      if (!t.task.isEmpty) tasks++;
      if ((t.task.percentage ?? 0) >= 100) done++;
    }

    void walk(Topic t, {required int depth, required bool inFloating}) {
      count(t);
      if (depth == 1 && !inFloating) {
        main++;
      } else if (depth >= 2 && !inFloating) {
        sub++;
      }
      for (final c in t.callouts) {
        callouts++;
        _walkCallout(c, count);
      }
      for (final c in t.children) {
        walk(c, depth: depth + 1, inFloating: inFloating);
      }
    }

    walk(map.root, depth: 0, inFloating: false);
    for (final f in map.floatingTopics) {
      floating++;
      walk(f, depth: 0, inFloating: true);
    }
    return MapStatistics(
      topics: topics,
      mainTopics: main,
      subtopics: sub,
      callouts: callouts,
      floating: floating,
      words: words,
      hyperlinks: links,
      notes: notes,
      pictures: pics,
      attachments: files,
      relationships: map.relationships.length,
      boundaries: map.boundaries.length,
      tasks: tasks,
      done: done,
    );
  }

  static void _walkCallout(Topic t, void Function(Topic) count) {
    count(t);
    for (final c in t.callouts) {
      _walkCallout(c, count);
    }
    for (final c in t.children) {
      _walkCallout(c, count);
    }
  }
}

/// Dialog „Map-Statistiken".
Future<void> showMapStatistics(
  BuildContext context,
  MindMap map, {
  required String title,
}) => showDialog<void>(
  context: context,
  builder: (dc) {
    final s = MapStatistics.of(map);
    final p = dc.palette;
    Widget row(String label, int value, {bool sub = false, String? key}) =>
        Padding(
          padding: EdgeInsets.only(left: sub ? 16 : 0, top: 3, bottom: 3),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontFamily: kAreoleFont,
                    fontSize: sub ? 12.5 : 13.5,
                    color: sub ? p.textMuted : p.textBody,
                  ),
                ),
              ),
              Text(
                '$value',
                key: key == null ? null : Key('stat-$key'),
                style: TextStyle(
                  fontFamily: kAreoleFont,
                  fontSize: sub ? 12.5 : 13.5,
                  fontWeight: sub ? FontWeight.w400 : FontWeight.w600,
                  color: sub ? p.textMuted : p.text,
                  fontFeatures: kTabularFigures,
                ),
              ),
            ],
          ),
        );
    return AlertDialog(
      title: const Text('Map-Statistiken'),
      content: SizedBox(
        width: 340,
        child: Column(
          key: const Key('map-statistics'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: kAreoleFont,
                fontSize: 12,
                color: p.textMuted,
              ),
            ),
            const SizedBox(height: 10),
            row('Zweige', s.topics, key: 'topics'),
            row('Hauptzweige', s.mainTopics, sub: true),
            row('Unterzweige', s.subtopics, sub: true),
            if (s.callouts > 0) row('Anmerkungen', s.callouts, sub: true),
            if (s.floating > 0) row('Freie Anmerkungen', s.floating, sub: true),
            row('Wörter', s.words, key: 'words'),
            row('Links', s.hyperlinks, key: 'links'),
            row('Notizen', s.notes, key: 'notes'),
            row('Bilder', s.pictures, key: 'pictures'),
            row('Angehängte Dateien', s.attachments),
            row('Verbindungen', s.relationships),
            row('Umrandungen', s.boundaries),
            if (s.tasks > 0) ...[
              row('Aufgaben', s.tasks),
              row('davon erledigt', s.done, sub: true),
            ],
          ],
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(dc),
          child: const Text('Schließen'),
        ),
      ],
    );
  },
);
