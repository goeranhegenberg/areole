// MCP-Protokoll: Handshake (klassisch und modern), Werkzeuge, Fehlerfälle,
// nur lesen, Ressourcen, Prompts, stdio – mit dem Datei-Backend auf Kopien
// in einem Temp-Ordner.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/notes_xhtml.dart';
import 'package:areole/mcp/file_backend.dart';
import 'package:areole/mcp/mcp_protocol.dart';
import 'package:areole/mcp/stdio_transport.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'mcp_test_support.dart';

const _toolNames = [
  'list_maps', 'open_map', 'new_map', 'get_map', 'find_topics', 'add_topic',
  'update_topic', 'move_topic', 'delete_topic', 'set_task', 'set_markers',
  'add_relationship', 'save_map', 'export_map',
];

Map<String, Object?> _modernMeta([String v = '2026-07-28']) => {
      '_meta': {
        mcpMetaVersion: v,
        mcpMetaClientInfo: {'name': 'test', 'version': '1'},
        'io.modelcontextprotocol/clientCapabilities': <String, Object?>{},
      },
    };

void main() {
  late McpHarness h;
  late File mapFile;
  setUp(() {
    h = McpHarness.create();
    mapFile = writeTestMap(h.dir);
  });
  tearDown(() => h.dispose());

  group('Handshake', () {
    test('initialize (klassisch) handelt die Version aus', () async {
      final r = await h.rpc('initialize', {
        'protocolVersion': '2025-06-18',
        'capabilities': {},
        'clientInfo': {'name': 'claude-code', 'version': '2'},
      });
      final res = r['result']! as Map;
      expect(res['protocolVersion'], '2025-06-18');
      expect((res['serverInfo'] as Map)['name'], 'areole');
      expect((res['capabilities'] as Map).keys, containsAll(['tools', 'resources', 'prompts']));
      expect(res['instructions'], contains('get_map'));
      expect(h.server.clientName, 'claude-code');
      // Unbekannte Version → neueste klassische.
      final r2 = await h.rpc('initialize', {'protocolVersion': '1999-01-01'});
      expect((r2['result'] as Map)['protocolVersion'], mcpLegacyVersions.first);
      // Notifications bekommen keine Antwort.
      final n = await h.server.handle({'jsonrpc': '2.0', 'method': 'notifications/initialized'});
      expect(n.body, isNull);
      expect(n.httpStatus, 202);
    });

    test('modern: server/discover, Version je Anfrage, resultType', () async {
      final d = await h.rpc('server/discover', _modernMeta());
      final res = d['result']! as Map;
      expect(res['supportedVersions'], contains('2026-07-28'));
      expect(res['resultType'], 'complete');
      expect(((res['_meta'] as Map)[mcpMetaServerInfo] as Map)['name'], 'areole');
      final tools = await h.rpc('tools/list', _modernMeta());
      final tr = tools['result']! as Map;
      expect(tr['ttlMs'], isA<int>());
      expect(tr['cacheScope'], 'private');
      final bad = await h.server.handle({
        'jsonrpc': '2.0',
        'id': 9,
        'method': 'tools/list',
        'params': _modernMeta('2099-01-01'),
      }, http: true);
      expect(bad.httpStatus, 400);
      final err = (bad.body! as Map)['error'] as Map;
      expect(err['code'], McpCodes.unsupportedProtocolVersion);
      expect((err['data'] as Map)['requested'], '2099-01-01');
      expect((err['data'] as Map)['supported'], contains('2026-07-28'));
      final unknown = await h.server.handle(
          {'jsonrpc': '2.0', 'id': 10, 'method': 'nope/x', 'params': _modernMeta()}, http: true);
      expect(unknown.httpStatus, 404);
      expect(((unknown.body! as Map)['error'] as Map)['code'], McpCodes.methodNotFound);
    });

    test('Fehler: unbekannte Methode, kaputte Nachricht, Stapel', () async {
      final r = await h.rpc('foo/bar');
      expect((r['error'] as Map)['code'], McpCodes.methodNotFound);
      final bad = await h.server.handle('kein Objekt');
      expect(((bad.body! as Map)['error'] as Map)['code'], McpCodes.invalidRequest);
      final batch = await h.server.handle([
        {'jsonrpc': '2.0', 'id': 1, 'method': 'ping'},
        {'jsonrpc': '2.0', 'method': 'notifications/initialized'},
        {'jsonrpc': '2.0', 'id': 2, 'method': 'ping'},
      ]);
      expect((batch.body! as List).map((e) => (e as Map)['id']), [1, 2]);
    });
  });

  group('Werkzeuge', () {
    test('tools/list: alle Werkzeuge mit Schema, feste Reihenfolge', () async {
      final r = await h.rpc('tools/list');
      final tools = ((r['result'] as Map)['tools'] as List).cast<Map>();
      expect(tools.map((t) => t['name']), _toolNames);
      for (final t in tools) {
        expect((t['description'] as String).length, greaterThan(40), reason: t['name'] as String);
        final schema = t['inputSchema'] as Map;
        expect(schema['type'], 'object');
        expect(schema['properties'], isA<Map>());
        expect(t['annotations'], isA<Map>());
      }
      final del = tools.firstWhere((t) => t['name'] == 'delete_topic');
      expect((del['annotations'] as Map)['destructiveHint'], isTrue);
    });

    test('open_map, get_map (Markdown/JSON), find_topics', () async {
      var (text, err) = await h.call('list_maps');
      expect(err, isFalse);
      expect(text, contains('Keine Map geöffnet'));
      (text, err) = await h.call('open_map', {'path': mapFile.path});
      expect(err, isFalse, reason: text);
      expect(text, contains('m1'));
      (text, err) = await h.call('get_map');
      expect(text, contains('format: areole-markdown/1'));
      expect(text, contains('## [ ] (50 %) Aufgabe <!-- id:'));
      expect(text, contains('Symbole: 🚩 Flagge rot'));
      (text, err) = await h.call('get_map', {'format': 'json', 'topic': 'Mit allem'});
      final json = jsonDecode(text) as Map;
      expect((json['topic'] as Map)['icons'], ['Flagge rot', 'Erledigt']);
      expect((json['topic'] as Map)['children'], hasLength(1));
      (text, err) = await h.call('find_topics', {'query': 'socken'});
      expect(text, contains('Areole Feldtest › Mit allem › Socken · erledigt'));
      (text, err) = await h.call('find_topics', {'status': 'open'});
      expect(text, contains('Wolle'));
      expect(text, isNot(contains('Socken · erledigt')));
    });

    test('Bearbeiten: add, update, move, set_task, set_markers, Beziehung, löschen', () async {
      await h.call('open_map', {'path': mapFile.path});
      var (text, err) = await h.call('add_topic', {
        'parent': 'Mit allem',
        'text': 'Handschuhe',
        'done': false,
        'priority': 2,
        'icons': ['Flagge grün'],
        'tags': ['Winter'],
        'notes': 'warm\ngefüttert',
        'children': ['Links', {'text': 'Rechts', 'done': true}],
      });
      expect(err, isFalse, reason: text);
      expect(text, contains('3 Zweige'));
      expect(text, contains('save_map'));
      final map = h.backend.read('m1');
      final hand = map.allTopics.firstWhere((t) => t.text == 'Handschuhe');
      expect(hand.task.percentage, 0);
      expect(hand.task.priority, 2);
      expect(hand.tags, ['Winter']);
      expect(notesToPlainText(hand.notesXhtml!), 'warm\ngefüttert');
      expect(hand.children.map((c) => c.text), ['Links', 'Rechts']);

      (text, err) = await h.call('update_topic',
          {'id': hand.id, 'text': 'Fäustlinge', 'properties': {'Gewicht': 0.2}});
      expect(err, isFalse, reason: text);
      var t = h.backend.read('m1').allTopics.firstWhere((t) => t.id == hand.id);
      expect(t.text, 'Fäustlinge');
      expect(t.properties.single.type, 'number');

      (text, err) = await h.call('move_topic', {'id': hand.id, 'parent': 'root', 'index': 0});
      expect(err, isFalse, reason: text);
      expect(h.backend.read('m1').root.children.first.id, hand.id);

      final kids = h.backend.read('m1').root.children.first.children;
      (text, err) = await h.call('set_task', {
        'ids': [for (final k in kids) k.id],
        'done': true,
        'start': '2026-12-01',
        'due': '2026-12-03',
      });
      expect(err, isFalse, reason: text);
      for (final k in h.backend.read('m1').root.children.first.children) {
        expect(k.task.percentage, 100);
        expect(k.task.durationMinutes, 3 * 480);
      }
      (text, err) = await h.call('set_markers',
          {'id': hand.id, 'add_icons': ['❓'], 'remove_icons': ['Flagge grün'], 'add_tags': ['Hand']});
      expect(err, isFalse, reason: text);
      t = h.backend.read('m1').allTopics.firstWhere((t) => t.id == hand.id);
      expect(t.icons, hasLength(1));
      expect(t.tags, ['Winter', 'Hand']);

      (text, err) = await h.call('add_relationship',
          {'from': hand.id, 'to': 'Aufgabe', 'dependency': 'finish_to_start'});
      expect(err, isFalse, reason: text);
      expect(h.backend.read('m1').relationships.last.fromId, hand.id);

      (text, err) = await h.call('delete_topic', {'id': hand.id});
      expect(err, isFalse, reason: text);
      expect(h.backend.read('m1').allTopics.where((t) => t.id == hand.id), isEmpty);
      // Beziehungen zum gelöschten Zweig fallen weg.
      expect(h.backend.read('m1').relationships.where((r) => r.fromId == hand.id), isEmpty);
    });

    test('Fehlertexte nennen Ursache und nächsten Schritt, Map bleibt unverändert', () async {
      await h.call('open_map', {'path': mapFile.path});
      final before = h.backend.read('m1').allTopics.length;
      var (text, err) = await h.call('add_topic', {'parent': 'gibtsnicht', 'text': 'x'});
      expect(err, isTrue);
      expect(text, contains('nicht gefunden'));
      expect(text, contains('Nächster Schritt'));
      expect(h.backend.read('m1').allTopics.length, before);
      (text, err) = await h.call('delete_topic', {'id': 'root'});
      expect(err, isTrue);
      expect(text, contains('Hauptthema'));
      (text, err) = await h.call('set_task', {'id': 'Aufgabe', 'due': 'morgen'});
      expect(err, isTrue);
      expect(text, contains('kein Datum'));
      (text, err) = await h.call('set_markers', {'id': 'Aufgabe', 'icons': ['Einhorn']});
      expect(err, isTrue);
      expect(text, contains('gibt es nicht'));
      (text, err) = await h.call('move_topic', {'id': 'Mit allem', 'parent': 'Socken'});
      expect(err, isTrue);
      expect(text, contains('unter sich selbst'));
      (text, err) = await h.call('get_map', {'map': 'm7'});
      expect(err, isTrue);
      expect(text, contains('list_maps'));
      (text, err) = await h.call('open_map', {'path': p.join(h.dir.path, 'fehlt.mmap')});
      expect(err, isTrue);
      expect(text, contains('gibt es nicht'));
      (text, err) = await h.call('add_topic', {'text': 7});
      expect(err, isFalse, reason: 'Zahl wird Text');
      // Unbekanntes Werkzeug = Protokollfehler.
      final r = await h.rpc('tools/call', {'name': 'zaubern', 'arguments': {}});
      expect((r['error'] as Map)['code'], McpCodes.invalidParams);
    });

    test('nur lesen: Schreibwerkzeuge fehlen in der Liste und sind gesperrt', () async {
      var ro = true;
      final h2 = McpHarness.create(readOnly: () => ro);
      addTearDown(h2.dispose);
      final f = writeTestMap(h2.dir);
      final list = await h2.rpc('tools/list');
      final names = ((list['result'] as Map)['tools'] as List).map((t) => (t as Map)['name']);
      expect(names, ['list_maps', 'open_map', 'get_map', 'find_topics']);
      expect((await h2.call('open_map', {'path': f.path})).$2, isFalse);
      final (text, err) = await h2.call('add_topic', {'text': 'x'});
      expect(err, isTrue);
      expect(text, contains('nur lesen'));
      expect((await h2.call('save_map')).$2, isTrue);
      ro = false;
      expect((await h2.call('add_topic', {'text': 'x'})).$2, isFalse);
    });
  });

  group('Dateien (Konsolen-Modus)', () {
    test('Speichern: Sicherung, atomar, Sperrdatei nur solange ungespeichert', () async {
      await h.call('open_map', {'path': mapFile.path});
      final lock = File(FileMapBackend.lockPathFor(mapFile.path));
      expect(lock.existsSync(), isFalse);
      await h.call('add_topic', {'text': 'Neu von der KI'});
      expect(lock.existsSync(), isTrue, reason: 'eigene Sperre ab der ersten Änderung');
      final (text, err) = await h.call('save_map');
      expect(err, isFalse, reason: text);
      expect(lock.existsSync(), isFalse);
      final back = MmapReader.read(mapFile.readAsBytesSync());
      expect(back.root.children.last.text, 'Neu von der KI');
      final backups = Directory(p.join(h.backend.dataDir, 'backups')).listSync();
      expect(backups, hasLength(1));
      expect(h.backend.listMaps().single.dirty, isFalse);
    });

    test('fremde Sperre: nur lesen; außerhalb geändert: nicht überschreiben', () async {
      final lock = File(FileMapBackend.lockPathFor(mapFile.path))
        ..writeAsStringSync('<?xml version="1.0"?><Lock><LockOwner UserName="elke"/></Lock>');
      var (text, err) = await h.call('open_map', {'path': mapFile.path});
      expect(text, contains('elke'));
      (text, err) = await h.call('add_topic', {'text': 'x'});
      expect(err, isTrue);
      expect(text, contains('gesperrt'));
      expect(text, contains('KI-Zugriff (MCP)'));
      lock.deleteSync();
      (text, err) = await h.call('open_map', {'path': mapFile.path, 'reload': true});
      (text, err) = await h.call('add_topic', {'text': 'x'});
      expect(err, isFalse, reason: text);
      // Jemand anderes speichert inzwischen.
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      mapFile.writeAsBytesSync(mapFile.readAsBytesSync());
      (text, err) = await h.call('save_map');
      expect(err, isTrue);
      expect(text, contains('außerhalb geändert'));
    });

    test('new_map + save_map(path), export_map ohne Überschreiben', () async {
      var (text, err) = await h.call('new_map', {'title': 'Radtour 2027'});
      expect(err, isFalse, reason: text);
      await h.call('add_topic', {
        'topics': ['Werkzeug', {'text': 'Kleidung', 'children': ['Regenjacke']}],
      });
      final target = p.join(h.dir.path, '2027_Radtour.mmap');
      (text, err) = await h.call('save_map', {'path': target});
      expect(err, isFalse, reason: text);
      final back = MmapReader.read(File(target).readAsBytesSync());
      expect(back.root.text, 'Radtour 2027');
      expect(back.root.children.map((c) => c.text), ['Werkzeug', 'Kleidung']);
      final md = p.join(h.dir.path, 'radtour.md');
      (text, err) = await h.call('export_map', {'path': md});
      expect(err, isFalse, reason: text);
      expect(File(md).readAsStringSync(), contains('- Regenjacke <!-- id:'));
      (text, err) = await h.call('export_map', {'path': md});
      expect(err, isTrue);
      expect(text, contains('overwrite'));
    });
  });

  test('Ressourcen und Prompts', () async {
    await h.call('open_map', {'path': mapFile.path});
    final list = await h.rpc('resources/list');
    final res = ((list['result'] as Map)['resources'] as List).cast<Map>();
    expect(res.first['uri'], 'areole://map/m1');
    final read = await h.rpc('resources/read', {'uri': 'areole://map/m1'});
    final content = (((read['result'] as Map)['contents'] as List).single as Map);
    expect(content['mimeType'], 'text/markdown');
    expect(content['text'], contains('<!-- id:'));
    final missing = await h.rpc('resources/read', {'uri': 'areole://map/m9'});
    expect((missing['error'] as Map)['code'], McpCodes.resourceNotFound);
    final icons = await h.rpc('resources/read', {'uri': 'areole://icons'});
    expect(jsonEncode(icons), contains('Flagge rot'));

    final prompts = await h.rpc('prompts/list');
    expect(((prompts['result'] as Map)['prompts'] as List).map((e) => (e as Map)['name']),
        ['packliste_aus_reise', 'map_zusammenfassen']);
    final pr = await h.rpc('prompts/get', {'name': 'map_zusammenfassen', 'arguments': {}});
    final msgs = ((pr['result'] as Map)['messages'] as List).cast<Map>();
    expect(msgs, hasLength(2));
    expect((msgs[1]['content'] as Map)['type'], 'resource');
    final pack = await h.rpc('prompts/get', {'name': 'packliste_aus_reise', 'arguments': {}});
    expect((pack['error'] as Map)['code'], McpCodes.invalidParams);
  });

  test('stdio: eine Nachricht je Zeile, Antworten der Reihe nach', () async {
    final input = StreamController<List<int>>();
    final out = <String>[];
    final done = serveStdio(h.server, input.stream, out.add);
    input.add(utf8.encode('{"jsonrpc":"2.0","id":1,"method":"initialize","params":'
        '{"protocolVersion":"2025-11-25"}}\n'));
    input.add(utf8.encode('{"jsonrpc":"2.0","method":"notifications/initialized"}\n'));
    input.add(utf8.encode('kein json\n'));
    input.add(utf8.encode('{"jsonrpc":"2.0","id":2,"method":"tools/list"}\n'));
    await input.close();
    await done;
    expect(out, hasLength(3));
    expect((jsonDecode(out[0]) as Map)['id'], 1);
    expect(((jsonDecode(out[1]) as Map)['error'] as Map)['code'], McpCodes.parseError);
    expect((jsonDecode(out[2]) as Map)['id'], 2);
    expect(out.every((l) => !l.contains('\n')), isTrue);
  });
}
