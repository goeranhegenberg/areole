// Schreibt Prüfdateien für die Gegenprobe in der Referenz (per COM, z. B. mit
// dem Prüfskript des Referenz-Abgleichs): die Referenz-Fixture mit neuer
// Zusammenfassung, Kommentaren und eigenem Symbol sowie eine neue Map.
//
//   flutter test test/review/review_dump_test.dart --dart-define=STRUKTUR2_DUMP=<ordner>

import 'dart:convert';
import 'dart:io';

import 'package:areole/document/map_document.dart';
import 'package:areole/features/markers/custom_icon_actions.dart';
import 'package:areole/features/review/review_actions.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

const _dir = String.fromEnvironment('STRUKTUR2_DUMP');

/// Ordner mit den von der Referenz neu gespeicherten Prüfdateien
/// (`*.mmresaved.mmap`): Areole liest sie und findet alles wieder.
const _back = String.fromEnvironment('STRUKTUR2_BACK');

final _png = base64.decode(
  'iVBORw0KGgoAAAANSUhEUgAAABAAAAAQCAYAAAAf8/9hAAAAGUlEQVR4nGNQKLjwnxLMMGrAqAGjBgwXAwDFsV8fzFMzQwAAAABJRU5ErkJggg==',
);

void _edit(MapDocument d) {
  CommentActions.now = () => DateTime(2026, 11, 19, 10, 30);
  CommentAuthor.name.value = 'Areole Test';
  final topics = d.map.root.children;
  final a = topics.firstWhere((t) => t.children.isNotEmpty);
  CommentActions.add(d, a.id, 'Kommentar aus Areole <&> äöü');
  CommentActions.reply(d, a.id, 0, 'Antwort');
  // Neue Zusammenfassung an einem Zweig ohne Umrandung.
  final free = topics.firstWhere(
    (t) =>
        t.children.isNotEmpty &&
        d.map.boundaries.every((b) => b.topicId != t.id),
    orElse: () => topics.last,
  );
  d.select(free.id);
  final s = d.insertSummary(edit: false)!;
  d.setText(s.id, 'Zusammenfassung aus Areole');
  d.select(s.id);
  d.insertSubtopic(text: 'Detail aus Areole', edit: false);
  // Eigenes Symbol an der Zusammenfassung und am ersten Zweig.
  d.setSelection([s.id, a.id]);
  addCustomIcon(d, _png, name: 'Blaues Quadrat');
}

void main() {
  test('Prüfdateien schreiben', () async {
    final out = Directory(_dir)..createSync(recursive: true);
    final ref = MmapReader.read(
      File('test/fixtures/struktur2/struktur_ref17.mmap').readAsBytesSync(),
    );
    final d1 = MapDocument(map: ref, title: 'struktur_bearbeitet');
    _edit(d1);
    File(p.join(out.path, 'struktur_bearbeitet.mmap'))
        .writeAsBytesSync(MmapWriter.write(d1.map));

    final d2 = MapDocument(
      map:
          MindMap(
              root: Topic(id: '', text: 'Neu'),
            )
            ..root.children.addAll([
              Topic(id: '', text: 'Ast')
                ..children.addAll([
                  Topic(id: '', text: 'x'),
                  Topic(id: '', text: 'y'),
                ]),
              Topic(id: '', text: 'Zweiter'),
            ]),
      title: 'neu',
    );
    // IDs wie neue Zweige der App.
    for (final t in d2.map.allTopics) {
      t.id = 'id${t.text}';
    }
    _edit(d2);
    File(p.join(out.path, 'neu_mit_allem.mmap'))
        .writeAsBytesSync(MmapWriter.write(d2.map));
  }, skip: _dir.isEmpty);

  test('Rückweg: von der Referenz gespeicherte Prüfdateien', () {
    final files = Directory(_back)
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.mmresaved.mmap'))
        .toList();
    expect(files, hasLength(2));
    for (final f in files) {
      final m = MmapReader.read(f.readAsBytesSync());
      final s = m.boundaries
          .map((b) => b.summary)
          .firstWhere((t) => t?.text == 'Zusammenfassung aus Areole')!;
      expect(s.children.single.text, 'Detail aus Areole');
      final c = m.allTopics.expand((t) => t.comments).map((c) => c.text);
      expect(
        c,
        containsAll(['Kommentar aus Areole <&> äöü', '@Areole Test: Antwort']),
      );
      expect(s.icons.where(isCustomIcon), hasLength(1));
      expect(m.customIcons[customIconSignature(s.icons.single)], _png);
      expect(
        m.markerList!.groups.expand((g) => g.markers).map((x) => x.name),
        contains('Blaues Quadrat'),
      );
    }
  }, skip: _back.isEmpty);
}
