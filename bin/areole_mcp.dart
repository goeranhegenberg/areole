// Konsolen-Hilfsprogramm `areole-mcp` (MCP-Server ohne Fenster).
//
//   areole-mcp [--read-only] [--open <datei.mmap>]…      stdio (Standard)
//   areole-mcp --http [--port 47600] [--token <t>]        Streamable HTTP (Test)
//
// Gebaut mit `dart build cli -t bin/areole_mcp.dart` (Ergebnis areole-mcp.exe)
// (läuft beim Windows-/Linux-Build automatisch, siehe windows/mcp_cli.cmake)
// und neben `areole.exe` ausgeliefert; `areole.exe --mcp` startet es mit
// denselben Ein-/Ausgabekanälen. Nur reines Dart – keine Flutter-Imports.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:areole/features/about/app_version.dart';
import 'package:areole/mcp/file_backend.dart';
import 'package:areole/mcp/http_transport.dart';
import 'package:areole/mcp/mcp_server.dart';
import 'package:areole/mcp/stdio_transport.dart';

const _usage = '''
Areole MCP-Server (KI-Zugriff auf Mindmaps, ohne Fenster)

  areole-mcp [Optionen]          über stdio (für Claude Desktop/Code, Cursor …)
  areole-mcp --http [--port N]   über HTTP auf 127.0.0.1 (Token: --token oder
                                 Umgebungsvariable AREOLE_MCP_TOKEN)

Optionen:
  --read-only        nur lesen (keine Änderungen, kein Speichern/Export)
  --open <datei>     Datei gleich öffnen (mehrfach möglich)
  --data-dir <ordn>  App-Datenordner (Sicherungen, zuletzt geöffnet)
  --version          Version ausgeben
  --help             diese Hilfe
''';

Future<void> main(List<String> args) async {
  // MCP verlangt UTF-8 – unabhängig von der Codepage der Konsole.
  stdout.encoding = utf8;
  stderr.encoding = utf8;
  var readOnly = false, http = false;
  var port = mcpDefaultPort;
  String? token = Platform.environment['AREOLE_MCP_TOKEN'];
  String? dataDir;
  final open = <String>[];
  for (var i = 0; i < args.length; i++) {
    final a = args[i];
    String next() {
      if (i + 1 >= args.length) {
        stderr.writeln('Fehlender Wert nach $a.\n\n$_usage');
        exit(64);
      }
      return args[++i];
    }

    switch (a) {
      case '--mcp':
        break; // von areole.exe durchgereicht
      case '--read-only':
        readOnly = true;
      case '--http':
        http = true;
      case '--port':
        port = int.tryParse(next()) ?? (throw ArgumentError('Port muss eine Zahl sein.'));
      case '--token':
        token = next();
      case '--open':
        open.add(next());
      case '--data-dir':
        dataDir = next();
      case '--version':
        stdout.writeln('areole-mcp $kAreoleVersion');
        return;
      case '--help' || '-h':
        stdout.write(_usage);
        return;
      default:
        stderr.writeln('Unbekannte Option „$a".\n\n$_usage');
        exit(64);
    }
  }
  final backend = FileMapBackend(dataDir: dataDir);
  final server = McpServer(
    backend: backend,
    version: kAreoleVersion,
    readOnly: () => readOnly,
  );
  for (final f in open) {
    try {
      await backend.open(f);
    } catch (e) {
      stderr.writeln('Konnte „$f" nicht öffnen: $e');
    }
  }
  Future<void> shutdown() async {
    await backend.close();
  }

  if (http) {
    if (token == null || token.isEmpty) {
      token = newMcpToken();
      stderr.writeln('Token: $token');
    }
    final h = McpHttpServer(server: server, token: token, port: port, log: stderr.writeln);
    try {
      await h.start();
    } on SocketException catch (e) {
      stderr.writeln('Port $port ist belegt (${e.message}). Nächster Schritt: --port <anderer>.');
      exit(69);
    }
    stderr.writeln('Areole MCP (HTTP) auf http://127.0.0.1:${h.boundPort}/mcp');
    await ProcessSignal.sigint.watch().first;
    await h.stop();
    await shutdown();
    return;
  }
  stderr.writeln('Areole MCP (stdio) bereit${readOnly ? ' – nur lesen' : ''}.');
  await serveStdio(
    server,
    stdin,
    (line) => stdout.writeln(line),
    log: stderr.writeln,
  );
  await stdout.flush();
  await shutdown();
}
