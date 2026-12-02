// .areole: eigenes Format, verlustfrei für alle Funktionen von Areole.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:areole/format/areole/areole_format.dart';
import 'package:areole/format/codec/map_formats.dart';
import 'package:areole/format/mmap/mmap_format.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/model_compare.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../_shared/format_test_kit.dart';

const areole = AreoleFormat();
const mmap = MmapFormat();

/// areole.json einer .areole-Datei als Text.
String jsonOf(Uint8List bytes) => utf8.decode(
    ZipDecoder().decodeBytes(bytes).find('areole.json')!.readBytes()!);

MindMap areoleRoundTrip(MindMap map) => areole.read(areole.write(map));

void expectSameDeep(MindMap a, MindMap b, String reason) {
  final diff = diffMapsDeep(a, b);
  expect(diff, isEmpty, reason: '$reason: ${diff.take(8).join('\n')}');
  final changed = changedFeatures(a, b);
  expect(changed, isEmpty, reason: '$reason: Merkmale $changed');
}

void main() {
  final kit = FormatTestKit(areole);
  kit.fixtureTests({
    'feldtest.areole': (map) {
      expect(map.root.text, 'Areole Feldtest');
      expect(unusedFeatures(map), isEmpty);
      expect(map.media!.ids, hasLength(2));
    },
  }, canonical: (b) => canonicalZip(b, ignore: {'meta.json'}));
  kit.standardTests();

  test('die Map mit allen Merkmalen nutzt wirklich jedes Merkmal', () {
    expect(unusedFeatures(fullFeatureMap()), isEmpty);
  });

  group('verlustfrei', () {
    test('alle Merkmale (strenger Vergleich aller Felder)', () {
      final map = fullFeatureMap();
      final back = areoleRoundTrip(map);
      expectSameDeep(map, back, 'alle Merkmale');
      expect(back.media!.read(back.root.children[2].image!.binId),
          map.media!.read(map.root.children[2].image!.binId));
    });

    test('Beispiel-Maps und Packlisten: .mmap → .areole → Modell gleich', () {
      for (final f in [...beispielMapFiles(), ...packlistFiles()]) {
        final map = MmapReader.read(f.readAsBytesSync());
        expectSameDeep(map, areoleRoundTrip(map), p.basename(f.path));
      }
    });

    test('.mmap → .areole → .mmap ohne inhaltliche Verluste', () {
      for (final f in [...beispielMapFiles(), ...packlistFiles()]) {
        final original = MmapReader.read(f.readAsBytesSync());
        final viaAreole = areoleRoundTrip(original);
        final again = mmap.read(mmap.write(viaAreole));
        final diff = diffMaps(original, again);
        expect(diff, isEmpty, reason: '${p.basename(f.path)}: ${diff.take(8)}');
        expect(changedFeatures(original, again), isEmpty,
            reason: p.basename(f.path));
      }
    });

    test('Zufalls-Maps mit Sonderzeichen (strenger Vergleich)', () {
      for (var seed = 1; seed <= 60; seed++) {
        final map = randomMap(seed);
        expectSameDeep(map, areoleRoundTrip(map), 'Zufall $seed');
      }
    });

    test('Tag-Farben und Termin-Hinweise bleiben', () {
      final map = fullFeatureMap()
        ..tagColors = {'Packen': 0xffe2f4fd, 'Göran': 0x80ff0000}
        ..taskHighlights = true;
      final back = areoleRoundTrip(map);
      expect(back.tagColors, map.tagColors);
      expect(back.taskHighlights, isTrue);
      expectSameDeep(map, back, 'Tag-Farben');
    });

    test('alle Textzeichen bleiben (Steuerzeichen, Emoji, Surrogate, RTL)', () {
      final texts = [
        for (var c = 0; c < 0x20; c++) 'Steuer ${String.fromCharCode(c)} Ende',
        '\u{1F600}\u{1F3D5}\u{FE0F}', '\u{200B}\u{200D}\u{FEFF}', 'עברית', r'Back\slash / \\ "Zitat"',
        'Zeile 1\r\nZeile 2\rZeile 3',
      ];
      final map = MindMap(root: Topic(id: 'r', text: 'Zeichen', children: [
        for (var i = 0; i < texts.length; i++) Topic(id: 't$i', text: texts[i]),
      ]));
      final back = areoleRoundTrip(map);
      expect([for (final t in back.root.children) t.text], texts);
    });
  });

  group('Datei', () {
    test('Aufbau: mimetype zuerst und unkomprimiert, areole.json, meta.json', () {
      final bytes = areole.write(fullFeatureMap());
      // Wie ODF/EPUB: der MIME-Typ steht ab Byte 38 lesbar in der Datei.
      expect(ascii.decode(bytes.sublist(30, 38)), 'mimetype');
      expect(ascii.decode(bytes.sublist(38, 38 + areoleMimeType.length)),
          areoleMimeType);
      final zip = ZipDecoder().decodeBytes(bytes);
      expect(zip.files.first.name, 'mimetype');
      final names = zip.files.map((f) => f.name).toList();
      expect(names, containsAll(['areole.json', 'meta.json']));
      expect(names.where((n) => n.startsWith('media/')), hasLength(2));
      final meta = jsonDecode(utf8.decode(zip.find('meta.json')!.readBytes()!));
      expect(meta['format'], 'areole');
      expect(meta['topics'], greaterThan(10));
    });

    test('JSON lesbar und stabil: sortierte Schlüssel, LF, gleiche Bytes', () {
      final map = fullFeatureMap();
      final a = areole.write(map), b = areole.write(map);
      expect(a, b, reason: 'gleiche Map, gleiche Datei');
      final json = jsonOf(a);
      expect(json, endsWith('}\n'));
      expect(json.contains('\r'), isFalse);
      expect(json, contains('\n  "format": "areole",\n'));
      void sorted(Object? v) {
        if (v is Map) {
          final keys = v.keys.cast<String>().toList();
          expect(keys, [...keys]..sort());
          v.values.forEach(sorted);
        } else if (v is List) {
          v.forEach(sorted);
        }
      }

      sorted(jsonDecode(json));
      // Symbole als Namen, Farben als CSS-Hex, Datum ohne Zone.
      expect(json, contains('"FlagRed"'));
      expect(json, contains('"fill": "#e2f4fd"'));
      expect(json, contains('"start": "2026-11-02T08:00:00"'));
    });

    test('Erkennung am Inhalt, auch ohne Endung', () {
      final bytes = areole.write(fullFeatureMap());
      expect(MapFormats.instance.detect(bytes)?.id, 'areole');
      expect(MapFormats.instance.detect(bytes, fileName: 'x.mmap')?.id, 'areole');
    });

    test('kaputte Dateien: verständliche Meldung', () {
      Uint8List zipWith(Map<String, String> entries) {
        final a = Archive();
        for (final e in entries.entries) {
          a.add(ArchiveFile.bytes(e.key, utf8.encode(e.value)));
        }
        return ZipEncoder().encodeBytes(a);
      }

      expect(() => areole.read(zipWith({'areole.json': '{kaputt'})),
          throwsA(isA<FormatException>().having((e) => e.message, 'message',
              contains('kein gültiges JSON'))));
      expect(() => areole.read(zipWith({'x.txt': ''})),
          throwsA(isA<FormatException>().having((e) => e.message, 'message',
              contains('fehlt areole.json'))));
      expect(
          () => areole.read(zipWith({
                'areole.json': '{"format":"areole","version":"2.0","map":{}}'
              })),
          throwsA(isA<FormatException>().having((e) => e.message, 'message',
              contains('neueren Areole-Version'))));
    });
  });

  group('Vorwärtskompatibel: Unbekanntes bleibt erhalten', () {
    Uint8List futureFile() {
      final doc = {
        'format': 'areole',
        'version': '1.7',
        'generator': 'Areole 9',
        'kuenftig': {'a': 1},
        'map': {
          'neuesFeld': [1, 2, 3],
          'metadata': {'title': 'Zukunft', 'sprache': 'de'},
          'style': {'main': {'fill': '#ff0000', 'schatten': true}},
          'root': {
            'id': 'r',
            'text': 'Zukunft',
            'emoji': '🚀',
            'task': {'progress': 50, 'risiko': 'hoch'},
            'properties': [
              {'name': 'Gewicht', 'value': '1', 'type': 'number', 'einheit': 'kg'},
            ],
            'children': [
              {'id': 'a', 'text': 'A', 'farbverlauf': ['#fff', '#000']},
              {'id': 'b', 'text': 'B'},
            ],
          },
          'relationships': [
            {'id': 'v', 'from': 'a', 'to': 'b', 'kurve': 'spline'},
          ],
        },
        'media': {
          'BILD-1': {'path': 'media/BILD-1.png', 'type': 'image/png', 'quelle': 'x'},
        },
      };
      final a = Archive()
        ..add(ArchiveFile.bytes('mimetype', ascii.encode(areoleMimeType)))
        ..add(ArchiveFile.bytes('areole.json', utf8.encode(jsonEncode(doc))))
        ..add(ArchiveFile.bytes('media/BILD-1.png', [137, 80, 78, 71, 1, 2, 3]))
        ..add(ArchiveFile.bytes('erweiterung/daten.bin', [1, 2, 3, 4]));
      return ZipEncoder().encodeBytes(a);
    }

    test('lesen, ändern, speichern: unbekannte Felder und Einträge bleiben', () {
      final map = areole.read(futureFile());
      expect(map.root.children.map((t) => t.text), ['A', 'B']);
      map.root.children.first.text = 'A geändert';
      map.root.task.percentage = 75;
      map.root.children.add(Topic(id: 'c', text: 'C neu'));
      final out = areole.write(map);
      final doc = jsonDecode(jsonOf(out)) as Map<String, Object?>;
      final m = doc['map'] as Map<String, Object?>;
      final root = m['root'] as Map<String, Object?>;
      expect(doc['version'], '1.7', reason: 'Unterversion bleibt');
      expect(doc['kuenftig'], {'a': 1});
      expect(m['neuesFeld'], [1, 2, 3]);
      expect((m['metadata'] as Map)['sprache'], 'de');
      expect(((m['style'] as Map)['main'] as Map)['schatten'], true);
      expect(root['emoji'], '🚀');
      expect(root['task'], {'progress': 75, 'risiko': 'hoch'});
      expect((root['properties'] as List).single['einheit'], 'kg');
      final kids = root['children'] as List;
      expect(kids[0]['text'], 'A geändert');
      expect(kids[0]['farbverlauf'], ['#fff', '#000']);
      expect(kids[2]['text'], 'C neu');
      expect((m['relationships'] as List).single['kurve'], 'spline');
      expect(((doc['media'] as Map)['BILD-1'] as Map)['type'], 'image/png');
      final zip = ZipDecoder().decodeBytes(out);
      expect(zip.find('erweiterung/daten.bin')!.readBytes(), [1, 2, 3, 4]);
      expect(zip.find('media/BILD-1.png'), isNotNull,
          reason: 'Medium ohne bekannten Verweis gehört zu unbekannten Daten');
    });

    test('gelöschte bekannte Felder kommen nicht zurück', () {
      final map = areole.read(futureFile());
      map.root.task.percentage = null;
      map.root.properties.clear();
      final root = (jsonDecode(jsonOf(areole.write(map)))['map'] as Map)['root'] as Map;
      expect(root['task'], {'risiko': 'hoch'});
      expect(root.containsKey('properties'), isFalse);
    });
  });

  group('Schema', () {
    final schema = jsonDecode(
            File(p.join('docs', 'format', 'areole.schema.json')).readAsStringSync())
        as Map<String, Object?>;

    test('jeder geschriebene Schlüssel ist im Schema beschrieben', () {
      for (final map in [fullFeatureMap(), randomMap(3), randomMap(11)]) {
        final doc = jsonDecode(AreoleFormat.encodeJson(map));
        final errors = validateSchema(doc, schema, schema);
        expect(errors, isEmpty, reason: errors.take(10).join('\n'));
      }
    });

    test('Feldtest-Fixture passt zum Schema', () {
      final bytes = File(p.join('test', 'fixtures', 'areole', 'feldtest.areole'))
          .readAsBytesSync();
      final errors = validateSchema(jsonDecode(jsonOf(bytes)), schema, schema);
      expect(errors, isEmpty, reason: errors.take(10).join('\n'));
    });
  });

  test('Feldtest-Fixture neu schreiben (FIXTURE_SCHREIBEN)', () {
    final map = fullFeatureMap();
    // Feste IDs, damit die Datei beim Neuschreiben stabil bleibt.
    var n = 0;
    final ids = <String, String>{};
    final topics = [
      ...map.allTopicsDeep,
      for (final b in map.boundaries)
        if (b.summary case final s?) ...[s, ...s.descendants],
    ];
    for (final t in topics) {
      ids[t.id] = 'T${(n++).toString().padLeft(3, '0')}';
    }
    for (final t in topics) {
      t.id = ids[t.id]!;
    }
    for (final r in map.relationships) {
      r
        ..id = 'R${map.relationships.indexOf(r)}'
        ..fromId = ids[r.fromId]!
        ..toId = ids[r.toId]!;
    }
    for (final b in map.boundaries) {
      b.topicId = ids[b.topicId]!;
    }
    final v = map.views;
    for (final (i, q) in v.queries.indexed) {
      q.id = 'Q$i';
    }
    for (final (i, s) in v.slides.indexed) {
      s
        ..id = 'S$i'
        ..topicId = s.topicId == null ? null : ids[s.topicId]!;
    }
    for (final a in v.analyses) {
      a.placements = {
        for (final e in a.placements.entries) ids[e.key]!: e.value,
      };
    }
    // Erfundene Namen statt der Namen aus den Feldtests (wie die Beispiel-Maps).
    const names = {'Göran': 'Alex', 'Elke': 'Kim'};
    for (final t in map.allTopicsDeep) {
      t.tags = [for (final s in t.tags) names[s] ?? s];
      t.task.resources = [for (final s in t.task.resources) names[s] ?? s];
    }
    map.metadata
      ..author = 'Areole'
      ..modified = DateTime(2026, 11, 4, 12);
    final dir = Directory(p.join('test', 'fixtures', 'areole'))..createSync(recursive: true);
    File(p.join(dir.path, 'feldtest.areole')).writeAsBytesSync(areole.write(map));
  }, skip: const bool.fromEnvironment('FIXTURE_SCHREIBEN')
      ? null
      : 'nur mit --dart-define=FIXTURE_SCHREIBEN=true');
}

/// Kleiner JSON-Schema-Prüfer (Draft 2020-12, Teilmenge: `$ref`, `type`,
/// `properties`, `additionalProperties`, `items`, `enum`, `required`,
/// `pattern`). Liefert Fehler als Pfad + Meldung.
List<String> validateSchema(Object? value, Map<String, Object?> schema,
    Map<String, Object?> root, [String path = r'$']) {
  final errors = <String>[];
  var s = schema;
  while (s[r'$ref'] is String) {
    final ref = (s[r'$ref'] as String).replaceFirst('#/', '').split('/');
    Object? target = root;
    for (final part in ref) {
      target = (target as Map)[part];
    }
    s = target as Map<String, Object?>;
  }
  final type = s['type'];
  bool isType(String t) => switch (t) {
        'object' => value is Map,
        'array' => value is List,
        'string' => value is String,
        'integer' => value is int || (value is double && value == value.roundToDouble()),
        'number' => value is num,
        'boolean' => value is bool,
        'null' => value == null,
        _ => true,
      };
  if (type is String && !isType(type)) {
    return ['$path: erwartet $type, ist ${value.runtimeType}'];
  }
  if (type is List && !type.cast<String>().any(isType)) {
    return ['$path: erwartet $type, ist ${value.runtimeType}'];
  }
  final en = s['enum'];
  if (en is List && !en.contains(value)) errors.add('$path: $value nicht in $en');
  final pattern = s['pattern'];
  if (pattern is String && value is String && !RegExp(pattern).hasMatch(value)) {
    errors.add('$path: "$value" passt nicht zu $pattern');
  }
  if (value is Map) {
    final props = (s['properties'] as Map?)?.cast<String, Object?>() ?? const {};
    for (final req in (s['required'] as List?) ?? const []) {
      if (!value.containsKey(req)) errors.add('$path: Pflichtfeld $req fehlt');
    }
    final additional = s['additionalProperties'];
    for (final e in value.entries) {
      final key = '${e.key}';
      final sub = props[key];
      if (sub is Map) {
        errors.addAll(validateSchema(e.value, sub.cast(), root, '$path.$key'));
      } else if (additional is Map) {
        errors.addAll(validateSchema(e.value, additional.cast(), root, '$path.$key'));
      } else if (props.isNotEmpty) {
        // Unbekannte Schlüssel sind erlaubt (Vorwärtskompatibilität), müssen
        // aber beim Schreiben von Areole selbst beschrieben sein.
        errors.add('$path: Schlüssel „$key" ist im Schema nicht beschrieben');
      }
    }
  }
  if (value is List && s['items'] is Map) {
    for (var i = 0; i < value.length; i++) {
      errors.addAll(validateSchema(value[i], (s['items'] as Map).cast(), root, '$path[$i]'));
    }
  }
  return errors;
}
