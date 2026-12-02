// MCP über Streamable HTTP – nur auf 127.0.0.1, mit Bearer-Token.
//
// Sicherheit (MCP-Spezifikation „Security & Endpoint"):
// - lauscht nur auf der Loopback-Adresse (nie 0.0.0.0), Gegenstelle muss
//   Loopback sein;
// - DNS-Rebinding: `Host` muss 127.0.0.1/localhost mit unserem Port sein,
//   ein vorhandener `Origin` ebenso – sonst 403;
// - `Authorization: Bearer <token>` (Vergleich in konstanter Zeit) – sonst 401;
// - nur POST auf /mcp (GET/DELETE → 405, kein Sitzungs- oder SSE-Kanal),
//   Antworten als `application/json`, Notifications → 202, Größe begrenzt.
// Moderne Anfragen (2026-07-28) prüfen zusätzlich die gespiegelten Kopfzeilen
// `MCP-Protocol-Version`, `Mcp-Method`, `Mcp-Name` (sonst 400 HeaderMismatch).

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'mcp_protocol.dart';
import 'mcp_server.dart';

/// Standard-Port des eingebauten Servers.
const mcpDefaultPort = 47600;

/// Neues zufälliges Token (32 Byte, Base64url ohne Füllzeichen).
String newMcpToken() {
  final r = Random.secure();
  return base64Url
      .encode(List<int>.generate(32, (_) => r.nextInt(256)))
      .replaceAll('=', '');
}

class McpHttpServer {
  McpHttpServer({
    required this.server,
    required this.token,
    this.port = mcpDefaultPort,
    this.maxBodyBytes = 8 * 1024 * 1024,
    this.log,
  });

  final McpServer server;

  /// Erwartetes Bearer-Token (ohne „Bearer ").
  String token;
  final int port;
  final int maxBodyBytes;
  final void Function(String message)? log;

  HttpServer? _http;
  Future<void> _last = Future.value();

  Future<T> _serial<T>(Future<T> Function() f) {
    final r = _last.then((_) => f());
    _last = r.then((_) {}, onError: (_) {});
    return r;
  }

  /// Tatsächlicher Port (bei [port] 0 vom System vergeben).
  int get boundPort => _http?.port ?? port;
  bool get isRunning => _http != null;

  /// Startet den Server; wirft [SocketException], wenn der Port belegt ist.
  Future<void> start() async {
    if (_http != null) return;
    final h = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    h.autoCompress = false;
    h.idleTimeout = const Duration(seconds: 30);
    _http = h;
    h.listen(_onRequest, onError: (Object e) => log?.call('HTTP: $e'));
  }

  Future<void> stop() async {
    final h = _http;
    _http = null;
    await h?.close(force: true);
  }

  bool _hostOk(String? host) {
    if (host == null) return false;
    final h = host.toLowerCase();
    return h == '127.0.0.1:$boundPort' || h == 'localhost:$boundPort' || h == '[::1]:$boundPort';
  }

  bool _originOk(String origin) {
    final o = origin.toLowerCase();
    for (final scheme in ['http', 'https']) {
      for (final host in ['127.0.0.1', 'localhost', '[::1]']) {
        if (o == '$scheme://$host:$boundPort') return true;
      }
    }
    return false;
  }

  static bool _sameSecret(String a, String b) {
    final x = utf8.encode(a), y = utf8.encode(b);
    var diff = x.length ^ y.length;
    for (var i = 0; i < x.length; i++) {
      diff |= x[i] ^ (i < y.length ? y[i] : 0);
    }
    return diff == 0;
  }

  Future<void> _onRequest(HttpRequest req) async {
    final res = req.response;
    try {
      if (!req.connectionInfo!.remoteAddress.isLoopback) {
        return await _plain(res, 403, 'Nur lokale Verbindungen.');
      }
      // DNS-Rebinding: fremder Host-Name bzw. fremde Herkunft.
      if (!_hostOk(req.headers.value(HttpHeaders.hostHeader))) {
        return await _error(res, 403, 'Host nicht erlaubt (nur 127.0.0.1:$boundPort).');
      }
      final origin = req.headers.value('origin');
      if (origin != null && !_originOk(origin)) {
        return await _error(res, 403, 'Origin „$origin" nicht erlaubt.');
      }
      if (req.uri.path != '/mcp') {
        return await _plain(res, 404, 'Der MCP-Endpunkt ist /mcp.');
      }
      final auth = req.headers.value(HttpHeaders.authorizationHeader) ?? '';
      final given = auth.startsWith('Bearer ') ? auth.substring(7).trim() : '';
      if (given.isEmpty || !_sameSecret(given, token)) {
        res.headers.set(HttpHeaders.wwwAuthenticateHeader,
            'Bearer realm="areole", error="invalid_token"');
        return await _error(res, 401,
            'Token fehlt oder ist falsch. Ursache: Kopfzeile „Authorization: Bearer <Token>" '
            'stimmt nicht mit dem Token aus Areole überein. Nächster Schritt: in Areole '
            '„KI verbinden" öffnen und den Konfig-Schnipsel neu kopieren.');
      }
      if (req.method != 'POST') {
        res.headers.set(HttpHeaders.allowHeader, 'POST');
        return await _error(res, 405, 'Nur POST (kein SSE-Kanal, keine Sitzungen).');
      }
      final ct = req.headers.contentType?.mimeType;
      if (ct != 'application/json') {
        return await _error(res, 415, 'Content-Type muss application/json sein.');
      }
      final bytes = <int>[];
      await for (final chunk in req) {
        bytes.addAll(chunk);
        if (bytes.length > maxBodyBytes) {
          return await _error(res, 413, 'Anfrage zu groß (max. ${maxBodyBytes ~/ 1024 ~/ 1024} MB).');
        }
      }
      Object? msg;
      try {
        msg = jsonDecode(utf8.decode(bytes));
      } on FormatException catch (e) {
        return await _json(res, 400,
            jsonRpcError(null, McpError(McpCodes.parseError, 'Ungültiges JSON: ${e.message}')));
      }
      final headerError = _checkHeaders(req.headers, msg);
      if (headerError != null) return await _json(res, headerError.$1, headerError.$2);
      // Nacheinander, damit sich zwei Änderungen nie überschneiden.
      final reply = await _serial(() => server.handle(msg, http: true));
      if (reply.body == null) {
        res.statusCode = 202;
        await res.close();
        return;
      }
      await _json(res, reply.httpStatus, reply.body);
    } catch (e) {
      log?.call('HTTP-Anfrage: $e');
      try {
        await _error(res, 500, 'Interner Fehler.');
      } catch (_) {}
    }
  }

  /// Prüft Versions- und gespiegelte Kopfzeilen; null = in Ordnung.
  (int, Object?)? _checkHeaders(HttpHeaders h, Object? msg) {
    final header = h.value('mcp-protocol-version');
    if (msg is! Map) return null;
    final params = msg['params'];
    final meta = params is Map ? params['_meta'] : null;
    final modernVersion = meta is Map ? meta[mcpMetaVersion] : null;
    final id = msg['id'];
    (int, Object?) mismatch(String what) => (
          400,
          jsonRpcError(id, McpError(McpCodes.headerMismatch, 'Header mismatch: $what')),
        );
    if (modernVersion == null) {
      // Klassisch: Kopfzeile ab 2025-06-18; fehlt sie, gilt 2025-03-26.
      if (header != null && !mcpLegacyVersions.contains(header) &&
          !mcpModernVersions.contains(header)) {
        return (
          400,
          jsonRpcError(id, McpError(McpCodes.invalidRequest,
              'MCP-Protocol-Version „$header" wird nicht unterstützt.',
              data: {'supported': [...mcpModernVersions, ...mcpLegacyVersions]})),
        );
      }
      return null;
    }
    if (header == null) return mismatch('MCP-Protocol-Version fehlt');
    if (header != modernVersion) {
      return mismatch('MCP-Protocol-Version „$header" ≠ _meta „$modernVersion"');
    }
    final method = msg['method'];
    final mh = h.value('mcp-method');
    if (mh == null) return mismatch('Mcp-Method fehlt');
    if (mh != method) return mismatch('Mcp-Method „$mh" ≠ „$method"');
    final nameSource = switch (method) {
      'tools/call' || 'prompts/get' => params is Map ? params['name'] : null,
      'resources/read' => params is Map ? params['uri'] : null,
      _ => null,
    };
    if (nameSource != null) {
      var nh = h.value('mcp-name');
      if (nh == null) return mismatch('Mcp-Name fehlt');
      final b64 = RegExp(r'^=\?base64\?(.*)\?=$').firstMatch(nh);
      if (b64 != null) {
        try {
          nh = utf8.decode(base64.decode(b64.group(1)!));
        } on FormatException {
          return mismatch('Mcp-Name nicht dekodierbar');
        }
      }
      if (nh != '$nameSource') return mismatch('Mcp-Name „$nh" ≠ „$nameSource"');
    }
    return null;
  }

  Future<void> _json(HttpResponse res, int status, Object? body) async {
    res.statusCode = status;
    res.headers.contentType = ContentType('application', 'json', charset: 'utf-8');
    res.headers.set('cache-control', 'no-store');
    res.write(jsonEncode(body));
    await res.close();
  }

  Future<void> _error(HttpResponse res, int status, String message) => _json(
        res,
        status,
        jsonRpcError(null, McpError(McpCodes.invalidRequest, message)),
      );

  Future<void> _plain(HttpResponse res, int status, String message) async {
    res.statusCode = status;
    res.headers.contentType = ContentType.text;
    res.write(message);
    await res.close();
  }
}
