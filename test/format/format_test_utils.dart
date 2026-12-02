// Hilfen für die Format-Tests: Fixtures laden, XML kanonisch vergleichen.

import 'dart:io';
import 'dart:typed_data';

import 'package:areole/format/mmap/mmap_package.dart';
import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

/// Ordner mit Görans echten Packlisten (Kopien, privat). Er ist nicht im
/// Repo (`.gitignore`), liegt nur lokal – in einem frischen Klon fehlt er.
final packlistenDir = Directory(p.join('test', 'fixtures', 'packlisten'));

/// Grund zum Überspringen für `skip:` an `test`/`testWidgets`/`group`, wenn
/// die privaten Packlisten fehlen; sonst null (Test läuft).
final String? packlistenSkip = packlistenDir.existsSync()
    ? null
    : 'Private Packlisten fehlen: test/fixtures/packlisten/ ist nicht im '
        'Repo (nur lokale Kopien der echten Dateien).';

/// Ordner mit erzeugten Beispiel-Maps (erfundene Inhalte, im Repo) – die
/// wichtigsten Fälle des Formats für Round-Trip-Tests ohne Packlisten.
final beispielDir = Directory(p.join('test', 'fixtures', 'beispiele'));

/// Alle Packlisten-Fixtures (Kopien der echten Dateien); leer, wenn der
/// private Ordner fehlt.
List<File> packlistFixtures() {
  final dir = packlistenDir;
  if (!dir.existsSync()) return [];
  return dir
      .listSync()
      .whereType<File>()
      .where((f) => f.path.toLowerCase().endsWith('.mmap'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));
}

/// Bytes einer Packliste (nur mit [packlistenSkip] im Test verwenden).
Uint8List fixtureBytes(String name) =>
    File(p.join(packlistenDir.path, name)).readAsBytesSync();

/// Alle erzeugten Beispiel-Maps (`test/fixtures/beispiele/*.mmap`).
List<File> beispielFixtures() => beispielDir
    .listSync()
    .whereType<File>()
    .where((f) => f.path.toLowerCase().endsWith('.mmap'))
    .toList()
  ..sort((a, b) => a.path.compareTo(b.path));

/// Bytes einer Beispiel-Map (immer vorhanden).
Uint8List beispielBytes(String name) =>
    File(p.join(beispielDir.path, name)).readAsBytesSync();

/// Document.xml eines .mmap-ZIPs als Text.
String documentXmlOf(Uint8List mmap) {
  final pkg = MmapPackage.decode(mmap);
  return pkg.document.toXmlString();
}

/// Kanonische Zeilen eines XML-Baums: ein Element pro Zeile mit Pfad,
/// sortierten Attributen (Reihenfolge egal) und Text. [ignore] filtert
/// Attribute als `Element@Attribut` (lokale Namen), z. B.
/// `DateTimeStamps@LastModified`.
List<String> canonicalLines(String xml, {Set<String> ignore = const {}}) {
  final doc = XmlDocument.parse(xml);
  final lines = <String>[];
  void walk(XmlElement e, String path) {
    final name = '{${e.name.namespaceUri ?? ''}}${e.name.local}';
    final attrs = <String>[
      for (final a in e.attributes)
        if (!a.isNamespaceDeclaration &&
            !ignore.contains('${e.name.local}@${a.name.local}'))
          '{${a.name.namespaceUri ?? ''}}${a.name.local}=${a.value}',
    ]..sort();
    final p0 = '$path/$name';
    final text = e.children
        .whereType<XmlText>()
        .map((t) => t.value)
        .join()
        .trim();
    lines.add('$p0 [${attrs.join(' ')}]${text.isEmpty ? '' : ' "$text"'}');
    var i = 0;
    for (final c in e.childElements) {
      walk(c, '$p0[${i++}]');
    }
  }

  walk(doc.rootElement, '');
  return lines;
}

/// Unterschiede zweier XML-Dokumente (kanonisch), höchstens [max] Zeilen.
List<String> canonicalDiff(String a, String b,
    {Set<String> ignore = const {}, int max = 20}) {
  final la = canonicalLines(a, ignore: ignore);
  final lb = canonicalLines(b, ignore: ignore);
  final diff = <String>[];
  final n = la.length > lb.length ? la.length : lb.length;
  for (var i = 0; i < n && diff.length < max; i++) {
    final x = i < la.length ? la[i] : '<fehlt>';
    final y = i < lb.length ? lb[i] : '<fehlt>';
    if (x != y) diff.add('- $x\n+ $y');
  }
  return diff;
}

/// Kanonische Zeilen mit stabilen Pfaden: Elemente mit `OId` werden über
/// ihre OId adressiert, andere über den Index unter gleichnamigen
/// Geschwistern. So verschieben eingefügte Themen nicht alle Pfade.
List<String> stableLines(String xml, {Set<String> ignore = const {}}) {
  final doc = XmlDocument.parse(xml);
  final lines = <String>[];
  void walk(XmlElement e, String path) {
    final attrs = <String>[
      for (final a in e.attributes)
        if (!a.isNamespaceDeclaration &&
            !ignore.contains('${e.name.local}@${a.name.local}'))
          '${a.name.local}=${a.value}',
    ]..sort();
    final text =
        e.children.whereType<XmlText>().map((t) => t.value).join().trim();
    lines.add('$path [${attrs.join(' ')}]${text.isEmpty ? '' : ' "$text"'}');
    final counts = <String, int>{};
    for (final c in e.childElements) {
      final id = c.getAttribute('OId');
      final local = c.name.local;
      final seg = id != null
          ? '$local#$id'
          : '$local[${counts[local] = (counts[local] ?? -1) + 1}]';
      walk(c, '$path/$seg');
    }
  }

  walk(doc.rootElement, doc.rootElement.name.local);
  return lines;
}

/// Entfernte und hinzugekommene Zeilen (Multimengen-Vergleich).
({List<String> removed, List<String> added}) stableDiff(String a, String b,
    {Set<String> ignore = const {'DateTimeStamps@LastModified'}}) {
  final la = stableLines(a, ignore: ignore);
  final lb = stableLines(b, ignore: ignore);
  final counts = <String, int>{};
  for (final l in la) {
    counts[l] = (counts[l] ?? 0) + 1;
  }
  final added = <String>[];
  for (final l in lb) {
    final c = counts[l] ?? 0;
    if (c > 0) {
      counts[l] = c - 1;
    } else {
      added.add(l);
    }
  }
  final removed = <String>[
    for (final e in counts.entries)
      for (var i = 0; i < e.value; i++) e.key,
  ];
  return (removed: removed, added: added);
}
