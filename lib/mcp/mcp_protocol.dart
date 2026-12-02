// Model Context Protocol (MCP) – Grundbausteine einer eigenen, kleinen
// JSON-RPC-2.0-Umsetzung (reines Dart, keine Flutter-Imports: läuft in der
// App und im Konsolen-Hilfsprogramm `areole-mcp`).
//
// Unterstützt beide Generationen des Protokolls („dual-era"):
// - modern (2026-07-28): zustandslos, jede Anfrage trägt Version, Client-Info
//   und -Fähigkeiten in `params._meta`, `server/discover` statt Handshake.
// - klassisch (2025-11-25 … 2024-11-05): `initialize`-Handshake.
// Siehe docs/mcp.md.

/// Moderne Protokollversionen (Version je Anfrage in `_meta`).
const mcpModernVersions = ['2026-07-28'];

/// Handshake-Versionen (`initialize`), neueste zuerst.
const mcpLegacyVersions = ['2025-11-25', '2025-06-18', '2025-03-26', '2024-11-05'];

const mcpMetaVersion = 'io.modelcontextprotocol/protocolVersion';
const mcpMetaClientInfo = 'io.modelcontextprotocol/clientInfo';
const mcpMetaServerInfo = 'io.modelcontextprotocol/serverInfo';

/// JSON-RPC- und MCP-Fehlercodes.
abstract final class McpCodes {
  static const parseError = -32700;
  static const invalidRequest = -32600;
  static const methodNotFound = -32601;
  static const invalidParams = -32602;
  static const internalError = -32603;

  /// Klassisch: Ressource nicht gefunden (modern: [invalidParams]).
  static const resourceNotFound = -32002;
  static const headerMismatch = -32020;
  static const unsupportedProtocolVersion = -32022;
}

/// Protokollfehler (wird zur JSON-RPC-Fehlerantwort).
class McpError implements Exception {
  McpError(this.code, this.message, {this.data, this.httpStatus});
  final int code;
  final String message;
  final Object? data;

  /// Abweichender HTTP-Status (modern: 400/404), null = Standard.
  final int? httpStatus;

  Map<String, Object?> toJson() => {
        'code': code,
        'message': message,
        if (data != null) 'data': data,
      };

  @override
  String toString() => 'McpError($code): $message';
}

/// Fehler bei der Ausführung eines Werkzeugs: wird als Ergebnis mit
/// `isError: true` gemeldet (die KI soll ihn lesen und reagieren können).
/// Die Meldung nennt Ursache und nächsten Schritt.
class McpToolError implements Exception {
  McpToolError(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Antwort des Servers für die Transportschicht.
class McpReply {
  const McpReply(this.body, {this.httpStatus = 200});

  /// JSON-RPC-Antwort (Map oder Liste bei Stapeln), null = keine (Notification).
  final Object? body;
  final int httpStatus;
}

Map<String, Object?> jsonRpcResult(Object? id, Object? result) =>
    {'jsonrpc': '2.0', 'id': id, 'result': result};

Map<String, Object?> jsonRpcError(Object? id, McpError e) =>
    {'jsonrpc': '2.0', 'id': id, 'error': e.toJson()};
