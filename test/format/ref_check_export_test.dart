// Erzeugt die Dateien für die echte Abnahme mit Referenz 17
// (tool/ref_check.ps1). Läuft nur, wenn AREOLE_REF_CHECK_DIR gesetzt ist.
//
// Geschrieben werden: alle 50 Packlisten nach Round-Trip, eine bearbeitete
// Packliste, eine neue Map mit allen Feldern und eine Map ohne Vorlage -
// dazu `expected.json` mit dem, was die Referenz daraus lesen muss.

import 'dart:convert';
import 'dart:io';

import 'package:areole/format/mmap/format_ids.dart';
import 'package:areole/format/mmap/mmap_ids.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/format/notes_xhtml.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'format_test_utils.dart';
import 'full_map_builder.dart';

/// Erwartete Sicht der Referenz auf ein Thema.
Map<String, Object?> topicJson(Topic t) => {
      'text': t.text,
      'icons': [
        for (final i in t.icons) i.replaceFirst(kUrn, ''),
      ],
      'complete': t.task.percentage ?? -1,
      'labels': t.tags,
      'notes': t.notesXhtml == null ? '' : notesToPlainText(t.notesXhtml!),
      'link': t.hyperlink?.url ?? '',
      'image': t.image != null,
      'attachments': t.attachments.length,
      'subtopics': t.children.length,
      'callouts': t.callouts.length,
    };

/// Kompakte Vergleichszeile je Thema (gleiches Format baut das Prüfskript
/// aus Sicht der Referenz): Text, Icons, Fortschritt, Tags, Notiz ohne
/// Leerraum, Link, Bild, Anhänge, Unterthemen, Callouts.
String topicSignature(Topic t) => [
      t.text,
      t.icons.map((i) => i.replaceFirst(kUrn, '')).join(','),
      '${t.task.percentage ?? -1}',
      t.tags.join(','),
      t.notesXhtml == null
          ? ''
          : notesToPlainText(t.notesXhtml!).replaceAll(RegExp(r'\s+'), ''),
      t.hyperlink?.url ?? '',
      t.image == null ? '0' : '1',
      '${t.attachments.length}',
      '${t.children.length}',
      '${t.callouts.length}',
    ].join('\t');

/// Themen in der Reihenfolge, in der das Prüfskript sie besucht:
/// Thema, Unterthemen (rekursiv), Callouts (rekursiv); danach freie Themen.
List<T> expectedTopics<T>(MindMap m, T Function(Topic) f) {
  final out = <T>[];
  void visit(Topic t) {
    out.add(f(t));
    t.children.forEach(visit);
    t.callouts.forEach(visit);
  }

  visit(m.root);
  m.floatingTopics.forEach(visit);
  return out;
}

void main() {
  final dirPath = Platform.environment['AREOLE_REF_CHECK_DIR'];
  test('Dateien für die Referenz-Abnahme schreiben', () {
    final dir = Directory(dirPath!)..createSync(recursive: true);
    final expected = <Map<String, Object?>>[];

    void emit(String name, MindMap map) {
      final bytes = MmapWriter.write(
          map, const MmapWriteOptions(userName: 'areole-check'));
      File(p.join(dir.path, name)).writeAsBytesSync(bytes);
      // Erwartung aus dem wieder gelesenen Modell (so wie es in der Datei steht).
      final back = MmapReader.read(bytes);
      expected.add({
        'file': name,
        'topics': expectedTopics(back, topicJson),
        'sig': expectedTopics(back, topicSignature),
        'floating': back.floatingTopics.length,
        'relationships': back.relationships.length,
        'boundaries': back.boundaries.length,
      });
    }

    // 1. Alle Packlisten nach Round-Trip.
    for (final f in packlistFixtures()) {
      emit('rt_${p.basename(f.path)}', MmapReader.read(f.readAsBytesSync()));
    }

    // 2. Bearbeitete Packliste: Text, neues Thema mit Icon/Haken/Tag/Notiz,
    //    Löschen, Verschieben, Beziehung.
    final edited =
        MmapReader.read(fixtureBytes('2026_Winter_Silvester_Tschechien.mmap'));
    final first = edited.root.children.first;
    first.text = '${first.text} (Areole)';
    final added = Topic(id: newMmapId(), text: 'Stirnlampe')
      ..icons = ['${kUrn}FlagGreen', '${kUrn}Check']
      ..task.percentage = 100
      ..tags = ['Göran']
      ..notesXhtml = notesFromPlainText('Ersatzbatterien');
    first.children.insert(0, added);
    final parent = edited.root.descendants
        .firstWhere((t) => t.children.where((c) => c.children.isEmpty).length > 1);
    final leaves = parent.children.where((c) => c.children.isEmpty).toList();
    parent.children.remove(leaves.first);
    final moved = leaves.last;
    parent.children.remove(moved);
    edited.root.children.last.children.add(moved);
    edited.relationships.add(Relationship(
        id: newMmapId(), fromId: added.id, toId: moved.id, label: 'prüfen'));
    emit('edited_packliste.mmap', edited);

    // 3. Neue Map mit allen Feldern, 4. Map ganz ohne Vorlage.
    emit('new_full.mmap', buildFullMap());
    emit(
      'new_plain.mmap',
      MindMap(
        root: Topic(id: 'r', text: 'Neue Map', children: [
          Topic(id: 'a', text: 'Erster Ast')..task.percentage = 0,
          Topic(id: 'b', text: 'Zweiter Ast', children: [
            Topic(id: 'c', text: 'Blatt')..icons = ['${kUrn}QuestionMark'],
          ]),
        ]),
      ),
    );

    File(p.join(dir.path, 'expected.json')).writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert(expected));
  },
      skip: packlistenSkip ??
          (dirPath == null ? 'nur mit AREOLE_REF_CHECK_DIR' : null));
}
