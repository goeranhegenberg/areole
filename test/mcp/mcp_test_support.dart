// Hilfen der MCP-Tests: Test-Map als Datei, Server mit Datei-Backend,
// JSON-RPC-Aufrufe.

import 'dart:io';

import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/mcp/file_backend.dart';
import 'package:areole/mcp/mcp_server.dart';
import 'package:areole/model/mind_map.dart';
import 'package:path/path.dart' as p;

import '../format/ai_test_map.dart';

/// Schreibt die Feldtest-Map als .mmap in [dir].
File writeTestMap(Directory dir, {String name = 'Testreise.mmap', MindMap? map}) {
  final f = File(p.join(dir.path, name));
  f.writeAsBytesSync(MmapWriter.write(map ?? aiTestMap(), MmapWriteOptions(userName: 'test')));
  return f;
}

class McpHarness {
  McpHarness._(this.dir, this.backend, this.server);

  static McpHarness create({bool Function()? readOnly}) {
    final dir = Directory.systemTemp.createTempSync('areole_mcp_');
    final backend = FileMapBackend(dataDir: p.join(dir.path, 'data'), userName: 'test');
    final server = McpServer(
      backend: backend,
      version: '0.0.0-test',
      readOnly: readOnly ?? () => false,
    );
    return McpHarness._(dir, backend, server);
  }

  final Directory dir;
  final FileMapBackend backend;
  final McpServer server;
  var _id = 0;

  Future<Map<String, Object?>> rpc(String method, [Map<String, Object?>? params]) async {
    final r = await server.handle({
      'jsonrpc': '2.0',
      'id': ++_id,
      'method': method,
      'params': ?params,
    });
    return (r.body! as Map).cast<String, Object?>();
  }

  /// Ruft ein Werkzeug auf; liefert (Text, isError).
  Future<(String, bool)> call(String tool, [Map<String, Object?> args = const {}]) async {
    final r = await rpc('tools/call', {'name': tool, 'arguments': args});
    final result = (r['result'] as Map?)?.cast<String, Object?>();
    if (result == null) throw StateError('Protokollfehler: ${r['error']}');
    final text = ((result['content'] as List).first as Map)['text'] as String;
    return (text, result['isError'] == true);
  }

  Future<void> dispose() async {
    await backend.close();
    try {
      dir.deleteSync(recursive: true);
    } catch (_) {}
  }
}
