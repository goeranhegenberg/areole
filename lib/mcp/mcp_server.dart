// MCP-Server: beantwortet JSON-RPC-Nachrichten unabhängig vom Transport
// (stdio: `stdio_transport.dart`, Streamable HTTP: `http_transport.dart`).
//
// Dual-era (siehe mcp_protocol.dart): Anfragen mit
// `_meta["io.modelcontextprotocol/protocolVersion"]` werden zustandslos
// nach 2026-07-28 beantwortet (mit `resultType`, `serverInfo`, Cache-Feldern),
// alle anderen nach dem `initialize`-Handshake der älteren Fassungen.

import 'dart:async';

import '../format/markdown/ai_markdown.dart';
import 'map_backend.dart';
import 'map_model_ops.dart';
import 'mcp_protocol.dart';
import 'mcp_tools.dart';

const _instructions =
    'Areole ist eine Mindmap-App. Die Werkzeuge lesen und bearbeiten Mindmaps '
    '(.mmap): list_maps zeigt die offenen Maps und ihre IDs, get_map liefert eine '
    'Map als Markdown mit Zweig-IDs (<!-- id:… -->), alle ändernden Werkzeuge '
    '(add_topic, update_topic, move_topic, delete_topic, set_task, set_markers, '
    'add_relationship) nehmen diese IDs. Jede Änderung ist ein Bearbeitungsschritt; '
    'gespeichert wird erst mit save_map. Packlisten: Einträge mit Haken sind '
    'Aufgaben mit Fortschritt (done=true/false).';

class McpServer {
  McpServer({
    required this.backend,
    required this.version,
    this.readOnly = _never,
    this.onActivity,
    this.serverName = 'areole',
  });

  final MapBackend backend;
  final String version;
  final String serverName;

  /// Modus „nur lesen" (in der App jederzeit umschaltbar).
  final bool Function() readOnly;

  /// Zugriff bzw. Änderung durch die KI (Statushinweis der App).
  final void Function(McpActivity activity)? onActivity;

  static bool _never() => false;

  /// Name des zuletzt verbundenen KI-Programms.
  String? clientName;

  late final List<McpTool> _tools = buildMcpTools(backend);

  /// Verarbeitet eine eingegangene Nachricht (bereits als JSON dekodiert).
  /// [http]: Statuscodes der Streamable-HTTP-Bindung setzen.
  Future<McpReply> handle(Object? message, {bool http = false}) async {
    if (message is List) {
      // Stapel (nur 2025-03-26 erlaubt) – Antworten in gleicher Reihenfolge.
      if (message.isEmpty) {
        return McpReply(
            jsonRpcError(null, McpError(McpCodes.invalidRequest, 'Leerer Stapel')),
            httpStatus: 400);
      }
      final out = <Object?>[];
      for (final m in message) {
        final r = await handle(m, http: http);
        if (r.body != null) out.add(r.body);
      }
      return McpReply(out.isEmpty ? null : out, httpStatus: out.isEmpty ? 202 : 200);
    }
    if (message is! Map) {
      return McpReply(
          jsonRpcError(null, McpError(McpCodes.invalidRequest, 'Erwartet ein JSON-RPC-Objekt.')),
          httpStatus: 400);
    }
    final id = message['id'];
    final method = message['method'];
    final isRequest = message.containsKey('id') && id != null;
    if (method is! String) {
      // Antworten des Clients (z. B. auf Rückfragen) brauchen wir nicht.
      if (message.containsKey('result') || message.containsKey('error')) {
        return const McpReply(null, httpStatus: 202);
      }
      return McpReply(
          jsonRpcError(id, McpError(McpCodes.invalidRequest, '„method" fehlt.')),
          httpStatus: 400);
    }
    final rawParams = message['params'];
    final params = rawParams is Map ? Map<String, Object?>.from(rawParams) : <String, Object?>{};
    final meta = params['_meta'];
    final modernVersion = meta is Map ? meta[mcpMetaVersion] : null;
    final modern = modernVersion != null;
    if (!isRequest) {
      // Notifications (initialized, cancelled …): nichts zu antworten.
      return const McpReply(null, httpStatus: 202);
    }
    try {
      if (modern) {
        if (!mcpModernVersions.contains(modernVersion)) {
          throw McpError(McpCodes.unsupportedProtocolVersion, 'Unsupported protocol version',
              data: {
                'supported': [...mcpModernVersions, ...mcpLegacyVersions],
                'requested': modernVersion,
              },
              httpStatus: 400);
        }
        final info = meta is Map ? meta[mcpMetaClientInfo] : null;
        if (info is Map && info['name'] is String) clientName = info['name'] as String;
      }
      final result = await _dispatch(method, params, modern: modern);
      if (modern) {
        result['resultType'] = 'complete';
        result['_meta'] = {
          mcpMetaServerInfo: {'name': serverName, 'version': version},
        };
      }
      return McpReply(jsonRpcResult(id, result));
    } on McpError catch (e) {
      final status = !http
          ? 200
          : e.httpStatus ?? (modern && e.code == McpCodes.methodNotFound ? 404 : 200);
      return McpReply(jsonRpcError(id, e), httpStatus: status);
    } catch (e) {
      return McpReply(
          jsonRpcError(id, McpError(McpCodes.internalError, 'Interner Fehler: $e')));
    }
  }

  Map<String, Object?> get _capabilities => {
        'tools': {'listChanged': false},
        'resources': {'listChanged': false, 'subscribe': false},
        'prompts': {'listChanged': false},
      };

  Map<String, Object?> _cache(Map<String, Object?> r, bool modern, int ttlMs) {
    if (modern) {
      r['ttlMs'] = ttlMs;
      r['cacheScope'] = 'private';
    }
    return r;
  }

  Future<Map<String, Object?>> _dispatch(String method, Map<String, Object?> params,
      {required bool modern}) async {
    switch (method) {
      case 'initialize':
        final requested = params['protocolVersion'];
        final info = params['clientInfo'];
        if (info is Map && info['name'] is String) clientName = info['name'] as String;
        onActivity?.call(McpActivity(client: clientName));
        return {
          'protocolVersion':
              mcpLegacyVersions.contains(requested) ? requested : mcpLegacyVersions.first,
          'capabilities': _capabilities,
          'serverInfo': {'name': serverName, 'title': 'Areole Mindmap', 'version': version},
          'instructions': _instructions,
        };
      case 'server/discover':
        onActivity?.call(McpActivity(client: clientName));
        return {
          'supportedVersions': [...mcpModernVersions, ...mcpLegacyVersions],
          'capabilities': _capabilities,
          'instructions': _instructions,
          'ttlMs': 60000,
          'cacheScope': 'private',
        };
      case 'ping':
        return {};
      case 'tools/list':
        return _cache({
          'tools': [
            for (final t in _tools)
              if (!t.writes || !readOnly()) t.toJson(),
          ],
        }, modern, 60000);
      case 'tools/call':
        return _callTool(params);
      case 'resources/list':
        return _cache({
          'resources': [
            for (final m in backend.listMaps())
              {
                'uri': 'areole://map/${m.id}',
                'name': m.title,
                'title': m.title,
                'description': 'Mindmap „${m.title}" als Markdown mit Zweig-IDs'
                    '${m.path == null ? '' : ' (${m.path})'}',
                'mimeType': 'text/markdown',
              },
            {
              'uri': 'areole://icons',
              'name': 'Symbole',
              'title': 'Symbolnamen',
              'description': 'Alle Symbolnamen für set_markers',
              'mimeType': 'text/markdown',
            },
          ],
        }, modern, 0);
      case 'resources/templates/list':
        return _cache({
          'resourceTemplates': [
            {
              'uriTemplate': 'areole://map/{id}',
              'name': 'Mindmap',
              'description': 'Offene Map als Markdown (ID aus list_maps)',
              'mimeType': 'text/markdown',
            },
          ],
        }, modern, 60000);
      case 'resources/read':
        return _cache(_readResource(params, modern), modern, 0);
      case 'prompts/list':
        return _cache({'prompts': _promptList}, modern, 60000);
      case 'prompts/get':
        return _getPrompt(params);
      default:
        throw McpError(McpCodes.methodNotFound, 'Methode „$method" gibt es nicht.');
    }
  }

  Future<Map<String, Object?>> _callTool(Map<String, Object?> params) async {
    final name = params['name'];
    final tool = _tools.where((t) => t.name == name).firstOrNull;
    if (tool == null) {
      throw McpError(McpCodes.invalidParams,
          'Werkzeug „$name" gibt es nicht. Verfügbar: ${_tools.map((t) => t.name).join(', ')}.');
    }
    final rawArgs = params['arguments'];
    final args = rawArgs is Map ? Map<String, Object?>.from(rawArgs) : <String, Object?>{};
    onActivity?.call(McpActivity(client: clientName));
    try {
      if (tool.writes && readOnly()) {
        throw McpToolError(
          'Areole ist im Modus „nur lesen": „${tool.name}" ist gesperrt. Ursache: der '
          'Schalter „Nur lesen" im Dialog „KI verbinden" (bzw. --read-only). Nächster '
          'Schritt: den Nutzer bitten, Schreibzugriff zu erlauben, oder nur lesen.',
        );
      }
      final r = await tool.run(McpToolCall(
        backend,
        args,
        onChange: (change, title) => onActivity
            ?.call(McpActivity(client: clientName, change: change, mapTitle: title)),
      ));
      return {
        'content': [
          {'type': 'text', 'text': r.text},
        ],
        if (r.structured != null) 'structuredContent': r.structured,
        'isError': false,
      };
    } on McpToolError catch (e) {
      return {
        'content': [
          {'type': 'text', 'text': e.message},
        ],
        'isError': true,
      };
    }
  }

  Map<String, Object?> _readResource(Map<String, Object?> params, bool modern) {
    final uri = '${params['uri'] ?? ''}';
    if (uri == 'areole://icons') {
      return {
        'contents': [
          {'uri': uri, 'mimeType': 'text/markdown', 'text': iconCatalogText()},
        ],
      };
    }
    final m = RegExp(r'^areole://map/(.+)$').firstMatch(uri);
    McpMapInfo? info;
    if (m != null) {
      try {
        info = backend.resolve(Uri.decodeComponent(m.group(1)!));
      } on McpToolError {
        info = null;
      }
    }
    if (info == null) {
      throw McpError(
        modern ? McpCodes.invalidParams : McpCodes.resourceNotFound,
        'Ressource „$uri" nicht gefunden. Nächster Schritt: resources/list bzw. list_maps.',
        data: {'uri': uri},
      );
    }
    final md = AiMarkdownExport.export(backend.read(info.id),
        title: info.title, options: const AiMarkdownOptions(includeIds: true));
    return {
      'contents': [
        {'uri': uri, 'mimeType': 'text/markdown', 'text': md},
      ],
    };
  }

  static const _promptList = [
    {
      'name': 'packliste_aus_reise',
      'title': 'Packliste aus Reise erstellen',
      'description': 'Neue Packliste für eine Reise, auf Basis einer früheren Packliste',
      'arguments': [
        {'name': 'reise', 'description': 'Ziel, Anlass und Dauer der Reise', 'required': true},
        {
          'name': 'vorlage',
          'description': 'Frühere Packliste (Map-ID oder Dateipfad), optional',
          'required': false,
        },
      ],
    },
    {
      'name': 'map_zusammenfassen',
      'title': 'Map zusammenfassen',
      'description': 'Kurze Zusammenfassung einer Mindmap mit offenen Punkten',
      'arguments': [
        {'name': 'map', 'description': 'Map-ID, Pfad oder Titel (leer = angezeigte Map)', 'required': false},
      ],
    },
  ];

  Map<String, Object?> _getPrompt(Map<String, Object?> params) {
    final name = params['name'];
    final rawArgs = params['arguments'];
    final args = rawArgs is Map ? rawArgs : const {};
    // Eine Nachricht je Inhalt (PromptMessage.content ist ein einzelner Block).
    List<Map<String, Object?>> user(List<Map<String, Object?>> content) =>
        [for (final c in content) {'role': 'user', 'content': c}];
    switch (name) {
      case 'packliste_aus_reise':
        final reise = '${args['reise'] ?? ''}'.trim();
        if (reise.isEmpty) {
          throw McpError(McpCodes.invalidParams, 'Argument „reise" fehlt (Ziel, Anlass, Dauer).');
        }
        final vorlage = '${args['vorlage'] ?? ''}'.trim();
        return {
          'description': 'Packliste für: $reise',
          'messages': user([
              {
                'type': 'text',
                'text': 'Erstelle in Areole eine neue Packliste für folgende Reise: $reise.\n'
                    '${vorlage.isEmpty ? 'Suche mit list_maps eine passende frühere Packliste als Vorlage (zuletzt verwendet) und öffne sie mit open_map.' : 'Nimm „$vorlage" als Vorlage (open_map bzw. get_map).'}\n'
                    'Vorgehen: get_map der Vorlage lesen → new_map mit passendem Titel '
                    '(JJJJ_Ziel) → Hauptzweige und Einträge mit add_topic übernehmen und an '
                    'die Reise anpassen (Wetter, Dauer, Aktivitäten), jeder Eintrag mit '
                    'done=false als offener Haken → Ergebnis kurz zusammenfassen und fragen, '
                    'wo gespeichert werden soll (save_map path).',
              },
            ]),
        };
      case 'map_zusammenfassen':
        final ref = '${args['map'] ?? ''}'.trim();
        McpMapInfo info;
        try {
          info = backend.resolve(ref.isEmpty ? null : ref);
        } on McpToolError catch (e) {
          throw McpError(McpCodes.invalidParams, e.message);
        }
        final md = AiMarkdownExport.export(backend.read(info.id),
            title: info.title, options: const AiMarkdownOptions(includeIds: true));
        return {
          'description': 'Zusammenfassung von „${info.title}"',
          'messages': user([
              {
                'type': 'text',
                'text': 'Fasse die folgende Mindmap „${info.title}" in wenigen Sätzen '
                    'zusammen: Hauptthemen, Stand (erledigt/offen), fällige Termine und '
                    'die wichtigsten offenen Punkte.',
              },
              {
                'type': 'resource',
                'resource': {
                  'uri': 'areole://map/${info.id}',
                  'mimeType': 'text/markdown',
                  'text': md,
                },
              },
            ]),
        };
      default:
        throw McpError(McpCodes.invalidParams, 'Prompt „$name" gibt es nicht.');
    }
  }
}
