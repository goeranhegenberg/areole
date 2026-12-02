// Einheitlicher Test-Bausatz für Format-Pakete (`docs/formats/README.md`).
//
// Ein Format-Test sieht so aus (test/formats/<id>/<id>_format_test.dart):
//
//   void main() {
//     final kit = FormatTestKit(const XmindFormat());
//     kit.fixtureTests({'kuechenspuele.xmind': (map) {
//       expect(map.relationships, hasLength(4));          // 1. Fixture lesen
//     }}, canonical: canonicalZipJson);                    // 2. unverändert
//     kit.standardTests();                                 // 3.–7.
//   }
//
// Prüfungen:
//   1. Fixture lesen: eigene Erwartungen je Datei.
//   2. Unverändert zurückschreiben: Modell gleich und (falls [canonical]
//      angegeben) Datei semantisch gleich.
//   3. Rundlauf mit Änderung: Zweig hinzufügen + umbenennen, nur das ändert sich.
//   4. Areole → Format → Areole mit einer Map, die jedes Merkmal nutzt:
//      verloren geht genau, was `losses` meldet.
//   5. Kreuzmatrix: Beispiel-Maps (und lokale Packlisten-Kopien) ebenso.
//   6. Zufalls-Maps mit Sonderzeichen: wie 4., dazu stabil beim zweiten Mal.
//   7. Sniffer: jede Fixture ohne, mit falscher und mit richtiger Endung.

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:areole/format/codec/map_format.dart';
import 'package:areole/format/codec/map_formats.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

import 'feature_maps.dart';

export 'package:areole/format/codec/map_format.dart';
export 'feature_maps.dart';

/// Datei → semantisch vergleichbarer Text (z. B. JSON normalisiert).
typedef Canonical = String Function(Uint8List bytes);

/// Bekannte Umformung eines Formats (z. B. freie Zweige werden Hauptzweige):
/// liefert die Map so, wie sie nach dem Rundlauf aussehen soll.
typedef ShapeTransform = MindMap Function(MindMap map);

class FormatTestKit {
  FormatTestKit(
    this.format, {
    this.fixtureDir,
    this.shape,
    this.randomOptions = const RandomMapOptions(),
    this.randomCount = 25,
    this.sniffByContent = true,
  });

  final MapFormat format;

  /// Ordner mit Fixtures dieses Formats (Standard `test/fixtures/<id>/`).
  final String? fixtureDir;

  /// Umformung der Baumform beim Rundlauf (null = keine).
  final ShapeTransform? shape;

  /// Was der Zufallsgenerator benutzt (manche Formate tragen z. B. keine
  /// Zeilenumbrüche – dann meldet `losses` das, und der Test prüft genau das).
  final RandomMapOptions randomOptions;
  final int randomCount;

  /// Erkennt das Format seine Dateien auch ohne passende Endung? Reiner Text
  /// lässt sich nicht von Markdown unterscheiden – dort nur mit Endung prüfen.
  final bool sniffByContent;

  String get _dir => fixtureDir ?? p.join('test', 'fixtures', format.id);

  /// Fixtures dieses Formats (alle Dateien mit einer Endung des Formats).
  List<File> fixtures() {
    final dir = Directory(_dir);
    if (!dir.existsSync()) return [];
    return dir
        .listSync()
        .whereType<File>()
        .where((f) => format.extensions.contains(
            p.extension(f.path).replaceFirst('.', '').toLowerCase()))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));
  }

  // ------------------------------------------------------------ Einzelprüfungen

  /// Schreibt [map] und liest das Ergebnis wieder.
  MindMap roundTrip(MindMap map, {Uint8List? original}) {
    final bytes = format.write(map, original: original);
    return format.read(bytes, title: map.root.text);
  }

  /// 4./5./6.: Verloren geht genau, was [MapFormat.losses] meldet.
  void expectLossesExact(MindMap map, {String reason = ''}) {
    final reported = {for (final l in format.losses(map)) l.feature};
    final back = roundTrip(map);
    final changed = changedFeatures(map, back, shapeOf: shape?.call(map));
    final missing = changed.difference(reported);
    final extra = reported.difference(changed);
    expect(
      missing,
      isEmpty,
      reason: '$reason: ${format.id} verliert ohne Meldung: '
          '${[for (final f in missing) ...describeFeatureChanges(map, back, f)]}',
    );
    expect(extra, isEmpty,
        reason: '$reason: ${format.id} meldet Verluste, die nicht eintreten: $extra');
  }

  /// 2.: Unverändert zurückschreiben bleibt gleich.
  void expectUnchanged(Uint8List bytes, {Canonical? canonical, String reason = ''}) {
    final map = format.read(bytes);
    final written = format.write(map, original: bytes);
    final back = format.read(written);
    final changed = changedFeatures(map, back);
    expect(changed, isEmpty,
        reason: '$reason: ${[for (final f in changed) ...describeFeatureChanges(map, back, f)]}');
    if (canonical != null) {
      expect(canonical(written), canonical(bytes), reason: reason);
    }
  }

  /// 3.: Zweig hinzufügen und umbenennen, schreiben, lesen – sonst gleich.
  void expectEdit(Uint8List bytes, {String reason = ''}) {
    final map = format.read(bytes);
    final added = Topic(id: 'neu-${map.allTopicsDeep.length}', text: 'Neu: Ä&<>"');
    map.root.children.add(added);
    final renamed = map.root.children.first;
    renamed.text = '${renamed.text} (geändert)';
    final written = format.write(map, original: bytes);
    final back = format.read(written);
    final lost = {for (final l in format.losses(map)) l.feature};
    final changed = changedFeatures(map, back).difference(lost);
    expect(changed, isEmpty,
        reason: '$reason: ${[for (final f in changed) ...describeFeatureChanges(map, back, f)]}');
    expect(back.root.children.last.text, added.text, reason: reason);
    expect(back.root.children.first.text, renamed.text, reason: reason);
  }

  /// 7.: Erkennung am Inhalt (ohne, mit falscher, mit richtiger Endung).
  void expectSniffed(Uint8List bytes, {String reason = ''}) {
    final formats = MapFormats.instance;
    final name = 'datei.${format.extensions.first}';
    if (sniffByContent) {
      expect(formats.detect(bytes)?.id, format.id, reason: '$reason ohne Endung');
      expect(formats.detect(bytes, fileName: 'datei.bin')?.id, format.id,
          reason: '$reason mit Endung .bin');
    }
    expect(formats.detect(bytes, fileName: name)?.id, format.id,
        reason: '$reason mit Endung');
  }

  // ------------------------------------------------------------ Testgruppen

  /// 1. + 2. + 3. + 7. für jede Fixture; [expectations] je Dateiname.
  void fixtureTests(Map<String, void Function(MindMap map)> expectations,
      {Canonical? canonical, bool sniffed = true}) {
    group('${format.id}: Fixtures', () {
      for (final e in expectations.entries) {
        test('liest ${e.key}', () {
          final f = File(p.join(_dir, e.key));
          e.value(format.read(f.readAsBytesSync(), title: p.basenameWithoutExtension(f.path)));
        });
      }
      for (final f in fixtures()) {
        final name = p.basename(f.path);
        test('$name unverändert zurück', () {
          expectUnchanged(f.readAsBytesSync(), canonical: canonical, reason: name);
        });
        if (format.canWrite) {
          test('$name mit Änderung zurück', () {
            expectEdit(f.readAsBytesSync(), reason: name);
          });
        }
        if (sniffed) {
          test('$name am Inhalt erkannt', () {
            expectSniffed(f.readAsBytesSync(), reason: name);
          });
        }
      }
    });
  }

  /// 4. + 5. + 6. (nur für schreibbare Formate) und 7. für Selbstgeschriebenes.
  void standardTests({bool packlisten = true}) {
    group('${format.id}: Rundläufe', () {
      test('Map mit allen Merkmalen: Verluste genau wie gemeldet', () {
        expectLossesExact(fullFeatureMap(), reason: 'alle Merkmale');
      }, skip: format.canWrite ? null : 'nur lesbar');

      test('Beispiel-Maps (Kreuzmatrix)', () {
        for (final f in beispielMapFiles()) {
          expectLossesExact(MmapReader.read(f.readAsBytesSync()),
              reason: p.basename(f.path));
        }
      }, skip: format.canWrite ? null : 'nur lesbar');

      test('Packlisten-Kopien (Kreuzmatrix)', () {
        for (final f in packlistFiles()) {
          expectLossesExact(MmapReader.read(f.readAsBytesSync()),
              reason: p.basename(f.path));
        }
      }, skip: !format.canWrite
          ? 'nur lesbar'
          : (!packlisten || packlistFiles().isEmpty)
              ? 'Private Packlisten fehlen (test/fixtures/packlisten/)'
              : null);

      test('Zufalls-Maps mit Sonderzeichen', () {
        for (var seed = 1; seed <= randomCount; seed++) {
          final map = randomMap(seed, options: randomOptions);
          expectLossesExact(map, reason: 'Zufall $seed');
          // Stabil: was einmal geschrieben wurde, bleibt beim zweiten Mal gleich.
          final once = roundTrip(map);
          final twice = roundTrip(once);
          final changed = changedFeatures(once, twice);
          expect(changed, isEmpty, reason: 'Zufall $seed zweiter Rundlauf: '
              '${[for (final f in changed) ...describeFeatureChanges(once, twice, f)]}');
        }
      }, skip: format.canWrite ? null : 'nur lesbar');

      test('Selbst geschriebene Dateien am Inhalt erkannt', () {
        expectSniffed(format.write(fullFeatureMap()), reason: 'alle Merkmale');
        expectSniffed(format.write(randomMap(7, options: randomOptions)),
            reason: 'Zufall');
      }, skip: format.canWrite ? null : 'nur lesbar');
    });
  }
}

// ---------------------------------------------------------------- Dateien

/// Erzeugte Beispiel-Maps im Repo (`test/fixtures/beispiele/*.mmap`).
List<File> beispielMapFiles() => _mmapFiles(p.join('test', 'fixtures', 'beispiele'));

/// Lokale Kopien der Packlisten (privat, gitignored; leer im frischen Klon).
List<File> packlistFiles() => _mmapFiles(p.join('test', 'fixtures', 'packlisten'));

List<File> _mmapFiles(String dir) {
  final d = Directory(dir);
  if (!d.existsSync()) return [];
  return d
      .listSync()
      .whereType<File>()
      .where((f) => f.path.toLowerCase().endsWith('.mmap'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));
}

// ---------------------------------------------------------------- Kanonische Formen

/// JSON mit sortierten Schlüsseln (Reihenfolge und Leerraum egal).
String canonicalJson(Uint8List bytes) {
  Object? sort(Object? v) {
    if (v is Map) {
      final keys = v.keys.map((k) => '$k').toList()..sort();
      return {for (final k in keys) k: sort(v[k])};
    }
    if (v is List) return [for (final e in v) sort(e)];
    return v;
  }

  return jsonEncode(sort(jsonDecode(utf8.decode(bytes))));
}

/// XML kanonisch: ein Element je Zeile mit Pfad, sortierten Attributen, Text.
String canonicalXml(Uint8List bytes) {
  final doc = XmlDocument.parse(utf8.decode(bytes, allowMalformed: true));
  final lines = <String>[];
  void walk(XmlElement e, String path) {
    final attrs = [
      for (final a in e.attributes) '${a.name.qualified}=${a.value}',
    ]..sort();
    final text = e.children.whereType<XmlText>().map((t) => t.value).join().trim();
    final here = '$path/${e.name.qualified}';
    lines.add('$here [${attrs.join(' ')}] $text');
    for (final c in e.childElements) {
      walk(c, here);
    }
  }

  walk(doc.rootElement, '');
  return lines.join('\n');
}

/// ZIP kanonisch: Einträge sortiert, JSON/XML-Einträge kanonisch, sonst
/// Länge und Prüfsumme. [ignore] = Einträge, die sich ändern dürfen.
String canonicalZip(Uint8List bytes, {Set<String> ignore = const {}}) {
  final archive = ZipDecoder().decodeBytes(bytes);
  final out = <String>[];
  for (final f in [...archive.files]..sort((a, b) => a.name.compareTo(b.name))) {
    if (!f.isFile || ignore.contains(f.name)) continue;
    final data = f.readBytes() ?? Uint8List(0);
    final lower = f.name.toLowerCase();
    String body;
    try {
      body = lower.endsWith('.json')
          ? canonicalJson(data)
          : lower.endsWith('.xml')
              ? canonicalXml(data)
              : '${data.length}:${_crc(data)}';
    } on FormatException {
      body = '${data.length}:${_crc(data)}';
    }
    out.add('${f.name}\n$body');
  }
  return out.join('\n---\n');
}

int _crc(List<int> data) => getCrc32(data);

// ---------------------------------------------------------------- Zufalls-Maps

/// Was der Zufallsgenerator einbaut.
class RandomMapOptions {
  const RandomMapOptions({
    this.maxTopics = 60,
    this.lineBreaks = true,
    this.edgeSpaces = true,
    this.features = true,
  });

  final int maxTopics;

  /// Zeilenumbrüche im Zweigtext.
  final bool lineBreaks;

  /// Leerzeichen am Anfang/Ende des Zweigtexts.
  final bool edgeSpaces;

  /// Notizen, Symbole, Tags, Aufgaben, Links, Eigenschaften usw. setzen.
  final bool features;
}

const _texts = [
  'Zelt', 'Müsli & Brot', 'Größe <XL>', '"Zitat"', "Apostroph's", //
  'Ärger ÖL Übermaß ß', '😀 Emoji 🚲🏕️', '中文 日本語', 'עברית العربية',
  r'Backslash \ und /Slash/', 'Sterne * _unter_ `code` [x] #tag', '& &amp; &lt;',
  'Tab\tTrenner', '100 % fertig', 'a', '', '-', '1.', '# kein Titel', '> kein Zitat',
];

/// Zufällige Map (reproduzierbar über [seed]) mit Sonderzeichen, langen
/// Texten, 0/1/viele Kinder und – mit `features` – vielen Merkmalen.
MindMap randomMap(int seed, {RandomMapOptions options = const RandomMapOptions()}) {
  final r = Random(seed);
  var n = 0;
  String text() {
    var s = switch (r.nextInt(10)) {
      0 => List.generate(1 + r.nextInt(40), (_) => _texts[r.nextInt(_texts.length)]).join(' '),
      1 when options.lineBreaks => '${_texts[r.nextInt(_texts.length)]}\nzweite Zeile',
      _ => _texts[r.nextInt(_texts.length)],
    };
    if (options.edgeSpaces && r.nextInt(12) == 0) s = '  $s ';
    if (s.trim().isEmpty) s = 'leer $n';
    return s;
  }

  Topic topic(int depth) {
    final t = Topic(id: 'z$seed-${n++}', text: text());
    if (options.features) _decorate(t, r);
    final kids = depth > 4 || n >= options.maxTopics
        ? 0
        : switch (r.nextInt(6)) { 0 || 1 => 0, 2 => 1, _ => 2 + r.nextInt(5) };
    for (var i = 0; i < kids && n < options.maxTopics; i++) {
      t.children.add(topic(depth + 1));
    }
    return t;
  }

  final map = MindMap(root: topic(0));
  if (r.nextBool()) map.floatingTopics.add(topic(3));
  return map;
}

void _decorate(Topic t, Random r) {
  if (r.nextInt(4) == 0) {
    t.notesXhtml = '<html xmlns="http://www.w3.org/1999/xhtml"><p>Notiz &amp; '
        '${['Ümlaut', '😀', '<b>?</b>'.replaceAll('<', '&lt;')][r.nextInt(3)]}</p></html>';
  }
  if (r.nextInt(5) == 0) t.icons = [areoleIconFor(r.nextInt(8))];
  if (r.nextInt(6) == 0) t.tags = ['Tag ${r.nextInt(3)}'];
  if (r.nextInt(4) == 0) t.task.percentage = [0, 25, 50, 100][r.nextInt(4)];
  if (r.nextInt(8) == 0) t.task.priority = 1 + r.nextInt(5);
  if (r.nextInt(8) == 0) t.hyperlink = Hyperlink(url: 'https://example.org/${r.nextInt(99)}?a=1&b=2');
  if (r.nextInt(10) == 0) {
    t.properties = [CustomProperty(name: 'Gewicht', value: '${r.nextInt(900) / 10}', type: 'number')];
  }
  if (r.nextInt(12) == 0) t.task.dueDate = DateTime(2027, 1 + r.nextInt(12), 1 + r.nextInt(28), 17);
  if (r.nextInt(12) == 0) t.collapsed = true;
}
