// Regressionstests der Verlust-Prüfung 2026-11-19 (Areole ↔ Referenz 17).
//
// Fixtures `test/fixtures/referenz17/` (erfundene Inhalte, im Repo):
//  · synthetisch.mmap          – per COM in Referenz 17 erzeugt: Notiz mit
//    Bild, mehrere Links, Anhang, Bild, eigenes Symbol, Aufgabe, Eigenschaften,
//    Tabelle, Formel, Kommentar, Rahmen, Add-in-Daten (`cor:Custom`) an Zweig,
//    Umrandung und Verbindung, Umrandung mit Zusammenfassung, Verbindung zur
//    Umrandung und zur Zusammenfassung, Abhängigkeit, Map-Eigenschaften.
//  · synthetisch_zusaetze.mmap – dazu Anmerkung, freies Thema, Beschriftung
//    und Verbindung zu einer Beschriftung; von Referenz 17 gespeichert.
//  · synthetisch_unbekannt.mmap – dazu Elemente/Attribute, die erst neuere
//    Versionen schreiben (Referenz 17 öffnet sie nicht; Areole muss sie
//    trotzdem behalten).

import 'dart:io';
import 'dart:typed_data';

import 'package:areole/format/mmap/mmap_package.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_template.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/format/mmap/mmap_xml.dart';
import 'package:areole/format/mmap/mmap_zip.dart';
import 'package:areole/format/model_compare.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

import 'format_test_utils.dart';

Uint8List _fixture(String name) =>
    File(p.join('test', 'fixtures', 'referenz17', name)).readAsBytesSync();

Map<String, ZipRecord> _records(Uint8List zip) => {
  for (final r in readZipRecords(zip).records) r.name: r,
};

/// Lokaler Kopf + Daten ohne Abhängigkeit von der Position im ZIP.
List<int> _local(ZipRecord r) => r.localRaw!;

int _count(Uint8List mmap, String local) =>
    MmapPackage.decode(mmap).document.rootElement.descendantElements
        .where((e) => isAp(e, local))
        .length;

Topic _byText(MindMap m, String text) {
  Topic? hit;
  void walk(Topic t) {
    if (t.text == text) hit ??= t;
    t.children.forEach(walk);
    t.callouts.forEach(walk);
  }

  walk(m.root);
  m.floatingTopics.forEach(walk);
  return hit ?? (throw StateError('kein Zweig "$text"'));
}

void main() {
  const names = [
    'synthetisch.mmap',
    'synthetisch_zusaetze.mmap',
    'synthetisch_unbekannt.mmap',
  ];

  group('ZIP-Hülle (H1)', () {
    for (final name in names) {
      test('$name: unverändert = jeder Eintrag Byte für Byte', () {
        final original = _fixture(name);
        final written = MmapWriter.write(MmapReader.read(original));
        final a = _records(original), b = _records(written);
        expect(b.keys.toList(), a.keys.toList());
        expect(
          readZipRecords(written).commentBytes,
          readZipRecords(original).commentBytes,
        );
        for (final n in a.keys) {
          if (n == MmapPackage.documentEntry) {
            // Neu komprimiert, aber mit dem Zusatzfeld und den Kopffeldern
            // des Originals.
            expect(b[n]!.localExtra, a[n]!.localExtra, reason: n);
            expect(b[n]!.internalAttr, a[n]!.internalAttr);
            expect(b[n]!.versionNeededCentral, a[n]!.versionNeededCentral);
            expect(b[n]!.flags, a[n]!.flags);
            continue;
          }
          expect(_local(b[n]!), _local(a[n]!), reason: n);
        }
      });
    }

    test('Zusatzfeld der Referenz (MJHI) bleibt, auch nach Bearbeitung', () {
      final original = _fixture('synthetisch.mmap');
      final extra = _records(original)[MmapPackage.documentEntry]!.localExtra;
      expect(extra, hasLength(1068));
      expect(String.fromCharCodes(extra.sublist(0, 4)), 'MJHI');
      final map = MmapReader.read(original);
      map.root.children.first.text = 'Umbenannt';
      final written = MmapWriter.write(map);
      expect(_records(written)[MmapPackage.documentEntry]!.localExtra, extra);
    });

    test('Neue Maps bekommen das Zusatzfeld wie die Referenz es schreibt', () {
      final fromRef = _records(
        _fixture('synthetisch.mmap'),
      )[MmapPackage.documentEntry]!;
      expect(documentHeaderInfo(), fromRef.localExtra);
      final written = MmapWriter.write(MmapTemplate.newMap(rootText: 'Neu'));
      final doc = _records(written)[MmapPackage.documentEntry]!;
      expect(doc.localExtra, documentHeaderInfo());
      // Kopffelder wie die Referenz: Version 20, Inhaltsverzeichnis 0, Text.
      expect(doc.versionNeededLocal, 20);
      expect(doc.versionNeededCentral, 0);
      expect(doc.internalAttr, 1);
      // Und das ZIP ist für Standard-Leser gültig.
      expect(MmapReader.read(written).root.text, 'Neu');
    });

    test('Packlisten: alle Einträge außer Document.xml roh übernommen', () {
      for (final f in packlistFixtures()) {
        final original = f.readAsBytesSync();
        final written = MmapWriter.write(MmapReader.read(original));
        final a = _records(original), b = _records(written);
        for (final n in a.keys) {
          if (n == MmapPackage.documentEntry) {
            expect(b[n]!.localExtra, a[n]!.localExtra, reason: f.path);
          } else {
            expect(_local(b[n]!), _local(a[n]!), reason: '${f.path} $n');
          }
        }
      }
    }, skip: packlistenSkip);
  });

  group('Verbindungen (H2)', () {
    test('zu Umrandung und Zusammenfassung bleiben (unverändert)', () {
      final original = _fixture('synthetisch.mmap');
      final map = MmapReader.read(original);
      final written = MmapWriter.write(map);
      expect(_count(written, 'Relationship'), _count(original, 'Relationship'));
      expect(_count(original, 'Relationship'), 4);
      expect(diffMaps(map, MmapReader.read(written)), isEmpty);
      final diff = canonicalDiff(
        documentXmlOf(original),
        documentXmlOf(written),
        ignore: {'DateTimeStamps@LastModified'},
      );
      expect(diff, isEmpty, reason: diff.join('\n'));
    });

    test('zu einer Beschriftung bleibt; nach Bearbeitung ebenso', () {
      final original = _fixture('synthetisch_zusaetze.mmap');
      expect(_count(original, 'Relationship'), 6);
      final map = MmapReader.read(original);
      _byText(map, 'Addin-Zweig').text = 'Addin-Zweig (neu)';
      final written = MmapWriter.write(map);
      expect(_count(written, 'Relationship'), 6);
    });

    test('Endpunkt gelöscht → nur die Verbindungen dorthin fallen weg', () {
      final map = MmapReader.read(_fixture('synthetisch_zusaetze.mmap'));
      final notes = _byText(map, 'Notiz-Zweig');
      map.root.children.remove(notes);
      final written = MmapWriter.write(map);
      // Die Verbindung am Zweig und die zu ihrer Beschriftung.
      expect(_count(written, 'Relationship'), 4);
      final refs = MmapPackage.decode(written)
          .document
          .rootElement
          .descendantElements
          .where((e) => isAp(e, 'ObjectReference'))
          .map((e) => e.getAttribute('OIdRef'));
      expect(refs, isNot(contains(notes.id)));
    });

    test('Umrandung entfernt → Verbindung zur Umrandung fällt weg', () {
      final map = MmapReader.read(_fixture('synthetisch.mmap'));
      final bound = _byText(map, 'Umrandung-Zweig');
      map.boundaries.removeWhere((b) => b.topicId == bound.id);
      final written = MmapWriter.write(map);
      // Zur Umrandung und zur Zusammenfassung (gehörte zur Umrandung).
      expect(_count(written, 'Relationship'), 2);
    });
  });

  group('Unbekanntes aus neueren Versionen (N1)', () {
    test('Kinder von Relationships/OneTopic und Zweige in unbekannten '
        'Containern bleiben – auch nach Bearbeitung', () {
      final original = _fixture('synthetisch_unbekannt.mmap');
      for (final edit in [false, true]) {
        final map = MmapReader.read(original);
        if (edit) _byText(map, 'Weblink-Zweig').text = 'Weblink (neu)';
        final xml = MmapPackage.decode(MmapWriter.write(map)).document;
        final root = xml.rootElement;
        expect(
          apPath(root, ['Relationships', 'FutureRelationshipThing']),
          isNotNull,
        );
        expect(apPath(root, ['OneTopic', 'FutureOneTopicThing']), isNotNull);
        expect(
          root.descendantElements.where((e) => isAp(e, 'FutureElement')),
          hasLength(1),
        );
        // Verbindung zum Zweig im unbekannten Container.
        expect(
          root.descendantElements.any(
            (e) =>
                isAp(e, 'ObjectReference') &&
                e.getAttribute('OIdRef') == 'VW5rbm93bkNvbnRhaW5lcg==',
          ),
          isTrue,
        );
        expect(xml.descendants.whereType<XmlComment>(), isNotEmpty);
        expect(xml.descendants.whereType<XmlProcessing>(), isNotEmpty);
      }
    });
  });
}
