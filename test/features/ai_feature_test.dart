// KI-Funktionen in der App: „Als Markdown kopieren (für KI)", eingebauter
// MCP-Server auf den geöffneten Maps (eine KI-Aktion = ein Undo-Schritt,
// ungespeichert, Statushinweis), Dialog „KI verbinden", Export-Option.

import 'dart:convert';
import 'dart:io';

import 'package:areole/features/ai/ai_access.dart';
import 'package:areole/features/ai/config_snippets.dart';
import 'package:areole/features/export/map_exporter.dart';
import 'package:areole/features/shell/commands.dart';
import 'package:areole/features/shell/workspace.dart';
import 'package:areole/format/markdown/ai_markdown.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/app_harness.dart';
import '../support/test_fonts.dart';

Future<String?> _clipboard(WidgetTester tester) async {
  String? text;
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform,
      (call) async {
    if (call.method == 'Clipboard.setData') {
      text = (call.arguments as Map)['text'] as String?;
    }
    return null;
  });
  return text;
}

Future<void> _run(WidgetTester tester, Workspace ws, String id) async {
  final ctx = CommandContext(ws, tester.element(find.byType(Scaffold).first));
  await ws.commands[id]!.run(ctx);
  await tester.pump();
}

Future<int> _freePort() async {
  final s = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = s.port;
  await s.close();
  return port;
}

void main() {
  setUpAll(loadAppFonts);

  testWidgets('Als Markdown kopieren (für KI): Map und Zweig', (tester) async {
    final ws = await pumpAreole(tester);
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform,
        (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String?;
      }
      return null;
    });
    expect(ws.commands['ai.copyMarkdown']!.menu, CommandMenu.export);
    expect(ws.commands.contextMenu.map((c) => c.id), contains('ai.copyMarkdownBranch'));
    expect(ws.commands.search('markdown ki').map((c) => c.id), contains('ai.copyMarkdown'));
    await _run(tester, ws, 'ai.copyMarkdown');
    expect(copied, startsWith('---\ntitle: "Winter Schweden"'));
    expect(copied, contains('format: areole-markdown/1'));
    final doc = ws.current!.document;
    final branch = doc.map.root.children.first;
    doc.select(branch.id);
    await _run(tester, ws, 'ai.copyMarkdownBranch');
    expect(copied, contains('# ${AiMarkdownExport.escapeText(branch.text)}'));
    expect(copied, contains('branch: '));
    await _clipboard(tester);
  });

  testWidgets('Export-Dialog: Markdown für KI mit IDs', (tester) async {
    final ws = await pumpAreole(tester);
    final map = ws.current!.document.map;
    final o = ExportOptions(markdownForAi: true, markdownIds: true);
    final bytes = await MapExporter(map, mapName: 'Winter').export(ExportFormat.markdown, o);
    final md = utf8.decode(bytes);
    expect(md, contains('title: "Winter"'));
    expect(md, contains('<!-- id:${map.root.id} -->'));
    final plain = utf8.decode(
        await MapExporter(map).export(ExportFormat.markdown, ExportOptions()));
    expect(plain, isNot(contains('format: areole-markdown')));
  });

  testWidgets('KI-Zugriff: Server auf den offenen Maps, Undo, Status, nur lesen',
      (tester) async {
    final ws = await pumpAreole(tester);
    final access = AiAccess.of(ws)!;
    expect(access.enabled, isFalse, reason: 'standardmäßig aus');
    expect(ws.commands['ai.access'], isNotNull);
    final doc = ws.current!.document;
    final before = doc.topicCount;
    final undoBefore = doc.undoLabel;
    late HttpClient client;
    Future<Map> call(Object body) async {
      final req = await client.postUrl(Uri.parse(access.url));
      req.headers.contentType = ContentType.json;
      req.headers.set('authorization', 'Bearer ${access.token}');
      req.write(jsonEncode(body));
      final res = await req.close();
      final t = await res.transform(utf8.decoder).join();
      try {
        return jsonDecode(t) as Map;
      } on FormatException {
        fail("Keine JSON-Antwort (${res.statusCode}): $t");
      }
    }

    await tester.runAsync(() async {
      // flutter_test ersetzt HttpClient durch eine Attrappe (immer 400).
      HttpOverrides.global = null;
      client = HttpClient();
      await access.setPort(await _freePort());
      await access.setEnabled(true);
      expect(access.running, isTrue);
      expect(access.token, hasLength(greaterThan(30)));
      final init = await call({
        'jsonrpc': '2.0',
        'id': 1,
        'method': 'initialize',
        'params': {'protocolVersion': '2025-06-18', 'clientInfo': {'name': 'Testclient'}},
      });
      expect((init['result'] as Map)['protocolVersion'], '2025-06-18');
      final list = await call({
        'jsonrpc': '2.0',
        'id': 2,
        'method': 'tools/call',
        'params': {'name': 'list_maps', 'arguments': {}},
      });
      expect(jsonEncode(list), contains('Winter Schweden'));
      final add = await call({
        'jsonrpc': '2.0',
        'id': 3,
        'method': 'tools/call',
        'params': {
          'name': 'add_topic',
          'arguments': {
            'text': 'Von der KI',
            'children': ['eins', 'zwei'],
          },
        },
      });
      expect((add['result'] as Map)['isError'], isFalse, reason: jsonEncode(add));
    });
    await tester.pump();
    // Sofort sichtbar, ein Undo-Schritt, ungespeichert, Statushinweis.
    expect(doc.topicCount, before + 3);
    expect(doc.dirty, isTrue);
    expect(doc.undoLabel, 'KI: 3 Zweige hinzufügen');
    expect(access.statusText, contains('KI hat „3 Zweige hinzufügen" geändert'));
    expect(find.byKey(const ValueKey('status-ai')), findsOneWidget);
    doc.undo();
    expect(doc.topicCount, before);
    expect(doc.undoLabel, undoBefore);

    // Falsche ID: keine halbe Änderung, kein Undo-Schritt.
    await tester.runAsync(() async {
      final bad = await call({
        'jsonrpc': '2.0',
        'id': 4,
        'method': 'tools/call',
        'params': {
          'name': 'delete_topic',
          'arguments': {'ids': [doc.map.root.children.first.id, 'gibtsnicht']},
        },
      });
      expect((bad['result'] as Map)['isError'], isTrue);
      await access.setReadOnly(true);
      final ro = await call({
        'jsonrpc': '2.0',
        'id': 5,
        'method': 'tools/call',
        'params': {'name': 'add_topic', 'arguments': {'text': 'x'}},
      });
      expect(jsonEncode(ro), contains('nur lesen'));
      await access.setReadOnly(false);
      await access.setEnabled(false);
      expect(access.running, isFalse);
      client.close(force: true);
    });
    expect(doc.topicCount, before);
    expect(doc.undoLabel, undoBefore);
    await tester.pump();
    expect(find.byKey(const ValueKey('status-ai')), findsNothing);
  });

  testWidgets('Dialog „KI verbinden" zeigt Schnipsel mit Token', (tester) async {
    final ws = await pumpAreole(tester);
    final access = AiAccess.of(ws)!;
    await tester.runAsync(() async {
      await access.setPort(await _freePort());
      await access.setEnabled(true);
    });
    await _clipboard(tester);
    final ctx = CommandContext(ws, tester.element(find.byType(Scaffold).first));
    ws.commands['ai.connect']!.run(ctx);
    await tester.pumpAndSettle();
    expect(find.text('KI verbinden'), findsWidgets);
    final text = tester.widget<SelectableText>(find.byKey(const ValueKey('ai.snippet.text')));
    expect(text.data, contains('claude mcp add --transport http areole ${access.url}'));
    expect(text.data, contains('Bearer ${access.token}'));
    await tester.tap(find.byKey(const ValueKey('ai.snippet.cursor')));
    await tester.pumpAndSettle();
    final cursor = tester.widget<SelectableText>(find.byKey(const ValueKey('ai.snippet.text')));
    expect(jsonDecode(cursor.data!), isA<Map>());
    await tester.tap(find.text('Fertig'));
    await tester.pumpAndSettle();
    await tester.runAsync(() => access.setEnabled(false));
  });

  test('Konfig-Schnipsel sind gültig (JSON, Befehlszeile)', () {
    final s = mcpConfigSnippets(
      url: 'http://127.0.0.1:47600/mcp',
      token: 'abc',
      cliPath: r'C:\Program Files\Areole\areole-mcp.exe',
    );
    expect(s.map((e) => e.id), containsAll(['claude-code-http', 'claude-desktop', 'cursor']));
    for (final e in s.where((e) => e.text.startsWith('{'))) {
      expect(jsonDecode(e.text), isA<Map>(), reason: e.id);
    }
    final desk = jsonDecode(s.firstWhere((e) => e.id == 'claude-desktop').text) as Map;
    expect(((desk['mcpServers'] as Map)['areole'] as Map)['command'],
        r'C:\Program Files\Areole\areole-mcp.exe');
    expect(s.firstWhere((e) => e.id == 'claude-code-stdio').text,
        r'claude mcp add areole -- "C:\Program Files\Areole\areole-mcp.exe"');
  });
}
