// MCP über stdio: eine JSON-RPC-Nachricht je Zeile (UTF-8, ohne
// eingebettete Zeilenumbrüche) auf stdin/stdout; Meldungen nur auf stderr.

import 'dart:async';
import 'dart:convert';

import 'mcp_protocol.dart';
import 'mcp_server.dart';

/// Liest Nachrichten aus [input] und schreibt Antworten nach [output], bis
/// [input] endet. Anfragen laufen nacheinander (gleiche Reihenfolge wie
/// gesendet, keine gleichzeitigen Änderungen).
Future<void> serveStdio(
  McpServer server,
  Stream<List<int>> input,
  void Function(String line) output, {
  void Function(String message)? log,
}) async {
  final lines = input.transform(utf8.decoder).transform(const LineSplitter());
  await for (final line in lines) {
    if (line.trim().isEmpty) continue;
    Object? msg;
    try {
      msg = jsonDecode(line);
    } on FormatException catch (e) {
      output(jsonEncode(jsonRpcError(
          null, McpError(McpCodes.parseError, 'Ungültiges JSON: ${e.message}'))));
      continue;
    }
    try {
      final reply = await server.handle(msg);
      if (reply.body != null) output(jsonEncode(reply.body));
    } catch (e, st) {
      log?.call('Fehler: $e\n$st');
    }
  }
}
