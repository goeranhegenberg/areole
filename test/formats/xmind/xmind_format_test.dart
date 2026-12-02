// Tests für XMind (.xmind): Fixtures aus XMind (Zen 2019, 25.07, 27.01, 8),
// Rundläufe mit dem Bausatz, Zusatzdaten, Blätter, Versionen, Verschlüsselung.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:areole/format/codec/map_formats.dart';
import 'package:areole/format/mmap/format_ids.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/notes_xhtml.dart';
import 'package:areole/format/xmind/xmind_format.dart';
import 'package:areole/format/xmind/xmind_html.dart';
import 'package:areole/format/xmind/xmind_reader.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';

import '../_shared/format_test_kit.dart';

const format = XmindFormat();

Uint8List fixture(String name) =>
    File('test/fixtures/xmind/$name').readAsBytesSync();

Map<String, Uint8List> unzip(Uint8List bytes) => {
      for (final f in ZipDecoder().decodeBytes(bytes).files)
        if (f.isFile) f.name: f.readBytes()!,
    };

List<Object?> contentOf(Uint8List bytes) =>
    jsonDecode(utf8.decode(unzip(bytes)['content.json']!)) as List<Object?>;

Map<String, Object?> metadataOf(Uint8List bytes) =>
    jsonDecode(utf8.decode(unzip(bytes)['metadata.json']!)) as Map<String, Object?>;

Topic byText(MindMap map, String text) =>
    map.allTopicsDeep.firstWhere((t) => t.text == text);

/// Zusatzdaten eines Topic-Objekts (`extensions` mit Areole-Anbieter).
Map<String, Object?>? areoleExt(Map<String, Object?> topic) {
  for (final e in (topic['extensions'] as List? ?? const [])) {
    if (e is Map && e['provider'] == 'com.intsode.areole') {
      return (e['content'] as Map).cast<String, Object?>();
    }
  }
  return null;
}

void main() {
  final kit = FormatTestKit(format);

  kit.fixtureTests({
    'xmindparser_v25.xmind': (map) {
      expect(map.root.text, 'test');
      expect(map.root.layout, TopicLayout.map);
      expect(map.root.children.map((t) => t.text), ['a', 'b', 'c']);
      expect(map.floatingTopics.single.text, 'floating test');
      expect(map.floatingTopics.single.offsetX, closeTo(32.27, 0.01));
      expect(map.relationships, hasLength(1));
      final note = byText(map, 'note');
      expect(notesToPlainText(note.notesXhtml!), 'hello');
      expect(byText(map, 'label').tags, ['this', 'that', 'then']);
      final marker = byText(map, 'marker');
      expect(marker.task.priority, 2);
      expect(marker.task.percentage, 13);
      expect(marker.icons, ['${kUrn}Marker2', '${kUrn}FlagOrange', '${kUrn}ThumbsUp']);
      expect(byText(map, 'to url').hyperlink!.url, 'http://github.com');
      expect(byText(map, '0.jpeg').image, isNotNull);
      expect(map.media!.read(byText(map, '0.jpeg').image!.binId), isNotNull);
      expect(map.metadata.title, 'test');
      expect(map.backgroundColor, 0xffffffff);
      expect(const XmindFormat().openNotes(map), contains('1 Zusammenfassung bleibt erhalten, wird aber nicht angezeigt'));
    },
    'xmindparser_v25_in_xmind27_gespeichert.xmind': (map) {
      expect(map.root.text, 'test');
      expect((map.package! as XmindPackage).dataStructureVersion, '3');
      expect(byText(map, 'c').children, hasLength(3));
    },
    'xmindparser_zen_2019.xmind': (map) {
      expect(map.root.text, 'Central Topic');
      expect(byText(map, 'label topic').tags, ['great']);
      expect(byText(map, 'link topic').hyperlink!.url, 'http://www.link.com');
      expect(notesToPlainText(byText(map, 'note topic').notesXhtml!),
          'note info\nnew line of note');
      expect(byText(map, 'topic 1').task.priority, 1);
      expect(map.floatingTopics.single.children, hasLength(3));
      expect(byText(map, 'callout topic').callouts.single.text, 'Callout');
      expect(byText(map, 'test.txt').attachments, hasLength(1));
      expect(const XmindFormat().openNotes(map), contains('1 weiteres Blatt (Areole zeigt Blatt 1)'));
    },
    'xmind27_feldtest_bearbeitet.xmind': (map) {
      // Areole-Feldtest (Beispiel-Map) → XMind 27: Umrandung, Zusammenfassung,
      // Anmerkung und Blatt in XMind ergänzt, gespeichert (Datenstruktur 3).
      expect((map.package! as XmindPackage).dataStructureVersion, '3');
      expect(byText(map, 'Layout map').callouts.single.text, 'XMind-Callout');
      final right = byText(map, 'Layout right');
      expect(map.boundaries.where((b) => b.topicId == right.id), hasLength(1));
      expect(const XmindFormat().openNotes(map),
          containsAll(['1 weiteres Blatt (Areole zeigt Blatt 1)', '1 Zusammenfassung bleibt erhalten, wird aber nicht angezeigt']));
      // Areole-Zusatzdaten haben das Speichern in XMind überstanden.
      final feld = MmapReader.read(File('test/fixtures/beispiele/feldtest.mmap').readAsBytesSync());
      final aufgabe = byText(map, 'Aufgabe');
      expect(aufgabe.task.dueDate, byText(feld, 'Aufgabe').task.dueDate);
      expect(aufgabe.task.resources, byText(feld, 'Aufgabe').task.resources);
      expect(byText(map, 'Mit allem').properties, hasLength(byText(feld, 'Mit allem').properties.length));
      expect(byText(map, 'Formatiert').fontRanges, isNotEmpty);
    },
    'xmind27_sommerfest_gespeichert.xmind': (map) {
      // Beispiel-Map → XMind 27 geöffnet und gespeichert → gleich wie vorher.
      final before = MmapReader.read(
          File('test/fixtures/beispiele/sommerfest_2027.mmap').readAsBytesSync());
      final changed = changedFeatures(before, map);
      expect(changed, isEmpty,
          reason: '${[for (final f in changed) ...describeFeatureChanges(before, map, f)]}');
    },
  }, canonical: (b) => canonicalZip(b));

  kit.standardTests();

  // XMind 8 (nur lesen): gespeichert wird im neuen Format – die Datei kann
  // also nicht gleich bleiben, das Modell schon.
  FormatTestKit(format, fixtureDir: 'test/fixtures/xmind/xmind8').fixtureTests({
    'xmindparser_xmind8.xmind': (map) {
      expect(map.root.text, 'test');
      expect(map.root.icons, isEmpty);
      expect(map.root.children.map((t) => t.text), ['a', 'b', 'c']);
      final b = byText(map, 'b');
      expect(b.task.percentage, 100);
      expect(b.icons, ['${kUrn}FlagRed', '${kUrn}ArrowUp']);
      expect(byText(map, 'pic').collapsed, isTrue);
      expect(byText(map, 'test.txt').attachments.single.name, 'test.txt');
      expect(notesToPlainText(byText(map, 'note2').notesXhtml!), 'line1\nline2');
      expect(byText(map, 'to topic').hyperlink!.url, contains('4tmccl0gm2i50cploeik8jd9pc'));
      expect(map.floatingTopics.single.text, 'floating test');
      expect(map.relationships, hasLength(1));
      expect(map.metadata.author, 'toby.qin');
      expect((map.package! as XmindPackage).legacy, isTrue);
      expect(const XmindFormat().openNotes(map), contains('1 weiteres Blatt (Areole zeigt Blatt 1)'));
    },
  });

  group('xmind: Versionen und Blätter', () {
    test('neue Dateien bekommen Datenstruktur 2', () {
      final bytes = format.write(fullFeatureMap());
      expect(metadataOf(bytes)['dataStructureVersion'], '2');
      expect(unzip(bytes).keys, containsAll(['content.json', 'metadata.json', 'manifest.json', 'content.xml']));
    });

    test('Version 3 bleibt beim Zurückspeichern erhalten', () {
      final src = fixture('xmindparser_v25_in_xmind27_gespeichert.xmind');
      final map = format.read(src);
      map.floatingTopics.add(Topic(id: 'neu-frei', text: 'Neu frei')..offsetX = 10..offsetY = 20);
      final out = format.write(map, original: src);
      expect(metadataOf(out)['dataStructureVersion'], '3');
      final sheet = contentOf(out).first as Map;
      expect(sheet['arrangeableLayerOrder'], [map.root.id, map.floatingTopics.first.id, 'neu-frei']);
      expect(sheet['zones'], isEmpty);
    });

    test('Version 2 bleibt Version 2', () {
      final src = fixture('xmindparser_v25.xmind');
      final out = format.write(format.read(src)..root.text = 'geändert', original: src);
      expect(metadataOf(out)['dataStructureVersion'], '2');
      expect((contentOf(out).first as Map).containsKey('arrangeableLayerOrder'), isFalse);
    });

    test('weitere Blätter bleiben unverändert', () {
      final src = fixture('xmindparser_zen_2019.xmind');
      final map = format.read(src);
      map.root.children.first.text = 'anders';
      final out = format.write(map, original: src);
      final before = contentOf(src), after = contentOf(out);
      expect(after, hasLength(2));
      expect(jsonEncode(after[1]), jsonEncode(before[1]));
    });

    test('XMind 8 wird im neuen Format gespeichert', () {
      final src = fixture('xmind8/xmindparser_xmind8.xmind');
      final map = format.read(src);
      final out = format.write(map, original: src);
      final entries = unzip(out);
      expect(entries.keys, contains('content.json'));
      expect(entries.keys.where((k) => k.startsWith('attachments/')), isEmpty);
      expect(entries.keys.where((k) => k.startsWith('resources/')), hasLength(2));
      expect(contentOf(out), hasLength(2));
      final back = format.read(out);
      expect(back.root.children.map((t) => t.text), ['a', 'b', 'c']);
      expect(back.media!.read(byText(back, 'test.txt').attachments.single.binId), isNotNull);
    });
  });

  group('xmind: Areole-Zusatzdaten', () {
    test('Termine und Eigenschaften stehen unsichtbar in extensions', () {
      final map = MindMap(root: Topic(id: 'root', text: 'Reise'));
      final t = Topic(id: 'a', text: 'Zelt')
        ..task.dueDate = DateTime(2027, 5, 1, 17)
        ..properties = [CustomProperty(name: 'Gewicht', value: '2.5', type: 'number')];
      map.root.children.add(t);
      final out = format.write(map);
      final root = (contentOf(out).first as Map)['rootTopic'] as Map;
      final child = ((root['children'] as Map)['attached'] as List).single as Map<String, Object?>;
      final ext = areoleExt(child)!;
      expect(ext['version'], 1);
      expect((ext['values'] as Map).keys, containsAll(['properties', 'task.due']));
      final back = format.read(out);
      expect(back.root.children.single.task.dueDate, DateTime(2027, 5, 1, 17));
      expect(back.root.children.single.properties.single.value, '2.5');
    });

    test('übersteht das Speichern in XMind (null-Werte entfernt, Datenstruktur 3)', () {
      // XMind 27 entfernt beim Speichern alle `null` in extensions und hebt
      // auf Datenstruktur 3 (geprüft per Abnahme, docs/formats/xmind.md).
      Object? strip(Object? v) => v is Map
          ? {for (final e in v.entries) if (e.value != null) e.key: strip(e.value)}
          : v is List
              ? [for (final x in v) strip(x)]
              : v;
      final map = fullFeatureMap();
      final out = format.write(map);
      final entries = unzip(out)
        ..['content.json'] = utf8.encode(jsonEncode(strip(contentOf(out))))
        ..['metadata.json'] = utf8.encode(jsonEncode({
          'dataStructureVersion': '3',
          'creator': {'name': 'Vana', 'version': '27.01.05087'},
          'layoutEngineVersion': '5',
        }));
      final archive = Archive();
      for (final e in entries.entries) {
        archive.add(ArchiveFile.bytes(e.key, e.value));
      }
      final back = format.read(ZipEncoder().encodeBytes(archive));
      final lost = {for (final l in format.losses(map)) l.feature};
      expect(lost, {MapFeature.customIcons, MapFeature.backgroundImage});
      final changed = changedFeatures(map, back).difference(lost);
      expect(changed, isEmpty,
          reason: '${[for (final f in changed) ...describeFeatureChanges(map, back, f)]}');
    });

    test('in XMind geänderte Felder gewinnen gegen die Zusatzdaten', () {
      final map = MindMap(root: Topic(id: 'root', text: 'R'));
      // 30 % hat kein XMind-Achtel: Areole merkt sich den genauen Wert.
      map.root.children.add(Topic(id: 'a', text: 'A')..task.percentage = 30);
      final out = format.write(map);
      expect(format.read(out).root.children.single.task.percentage, 30);
      // XMind-Nutzer setzt „erledigt".
      final sheets = contentOf(out);
      final child = (((sheets.first as Map)['rootTopic'] as Map)['children'] as Map)['attached'] as List;
      (child.single as Map)['markers'] = [{'markerId': 'task-done'}];
      final entries = unzip(out)..['content.json'] = utf8.encode(jsonEncode(sheets));
      final archive = Archive();
      for (final e in entries.entries) {
        archive.add(ArchiveFile.bytes(e.key, e.value));
      }
      final edited = ZipEncoder().encodeBytes(archive);
      expect(format.read(edited).root.children.single.task.percentage, 100);
    });

    test('Anmerkung mit Unterzweigen, weitere Anhänge', () {
      final map = MindMap(root: Topic(id: 'root', text: 'R'));
      final media = map.ensureMedia();
      final a1 = media.add(Uint8List.fromList(utf8.encode('eins')), name: 'eins.txt');
      final a2 = media.add(Uint8List.fromList(utf8.encode('zwei')), name: 'zwei.txt');
      map.root.children.add(Topic(id: 'a', text: 'A')
        ..hyperlink = Hyperlink(url: 'https://example.org')
        ..attachments = [Attachment(name: 'eins.txt', binId: a1), Attachment(name: 'zwei.txt', binId: a2)]
        ..callouts = [Topic(id: 'c', text: 'Hinweis', children: [Topic(id: 'cc', text: 'Unter')])]);
      final out = format.write(map);
      expect(unzip(out).keys.where((k) => k.startsWith('resources/')), hasLength(2));
      final back = format.read(out);
      final a = back.root.children.single;
      expect(a.hyperlink!.url, 'https://example.org');
      expect(a.attachments.map((x) => x.name), ['eins.txt', 'zwei.txt']);
      expect(utf8.decode(back.media!.read(a.attachments[1].binId)!), 'zwei');
      expect(a.callouts.single.children.single.text, 'Unter');
    });
  });

  group('xmind: Notizen', () {
    test('HTML aus XMind wird wohlgeformtes XHTML', () {
      final x = xhtmlFromXmindHtml(
          '<div>Hallo&nbsp;<strong>fett</strong><br><br></div><ul><li>eins<li>zwei</ul><p>offen');
      expect(x, startsWith('<html xmlns="http://www.w3.org/1999/xhtml">'));
      expect(notesToPlainText(x), 'Hallo fett\n\neins\nzwei\noffen');
    });

    test('XHTML zurück in XMind-HTML', () {
      const x = '<html xmlns="http://www.w3.org/1999/xhtml"><p>A &amp; B<br/>C</p></html>';
      expect(xmindHtmlFromXhtml(x), '<div>A &amp; B<br>C</div>');
      expect(xmindPlainFromXhtml(x), 'A & B\nC\n');
    });
  });

  group('xmind: Erkennung und Fehler', () {
    test('verschlüsselte Dateien werden klar abgelehnt', () {
      final archive = Archive()
        ..add(ArchiveFile.bytes('content.json', Uint8List.fromList([1, 2, 3, 4])))
        ..add(ArchiveFile.bytes('manifest.json', utf8.encode(jsonEncode({
          'file-entries': {
            'content.json': {'encryption-data': {'algorithm-name': 'AES'}},
          },
          'password-hint': '',
        }))));
      final bytes = ZipEncoder().encodeBytes(archive);
      expect(MapFormats.instance.detect(bytes)?.id, 'xmind');
      expect(() => format.read(bytes),
          throwsA(isA<UnsupportedFormatException>().having((e) => e.message, 'message', xmindEncryptedMessage)));
    });

    test('ZIP ohne XMind-Inhalt wird nicht als XMind erkannt', () {
      final bytes = ZipEncoder().encodeBytes(Archive()..add(ArchiveFile.bytes('a.txt', utf8.encode('x'))));
      expect(format.sniff(bytes), SniffScore.none);
    });
  });
}
