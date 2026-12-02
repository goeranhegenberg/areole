// Streamable HTTP gegen den laufenden Server im Test: Token, Origin/Host
// (DNS-Rebinding), Methoden, Notifications, moderne Kopfzeilen, und ein
// kompletter Ablauf initialize → tools/call.

import 'dart:convert';
import 'dart:io';

import 'package:areole/mcp/http_transport.dart';
import 'package:areole/mcp/mcp_protocol.dart';
import 'package:flutter_test/flutter_test.dart';

import 'mcp_test_support.dart';

void main() {
  late McpHarness h;
  late McpHttpServer http;
  late HttpClient client;
  const token = 'test-token-0123456789';

  setUp(() async {
    h = McpHarness.create();
    writeTestMap(h.dir);
    http = McpHttpServer(server: h.server, token: token, port: 0);
    await http.start();
    client = HttpClient();
  });
  tearDown(() async {
    client.close(force: true);
    await http.stop();
    await h.dispose();
  });

  Future<(int, Object?, HttpHeaders)> post(
    Object? body, {
    String? auth = 'Bearer $token',
    String? origin,
    String? host,
    String method = 'POST',
    String path = '/mcp',
    Map<String, String> headers = const {},
  }) async {
    final req = await client.openUrl(method, Uri.parse('http://127.0.0.1:${http.boundPort}$path'));
    req.headers.contentType = ContentType.json;
    req.headers.set('accept', 'application/json, text/event-stream');
    if (auth != null) req.headers.set('authorization', auth);
    if (origin != null) req.headers.set('origin', origin);
    if (host != null) req.headers.host = host;
    headers.forEach(req.headers.set);
    if (body != null) req.write(jsonEncode(body));
    final res = await req.close();
    final text = await res.transform(utf8.decoder).join();
    return (res.statusCode, text.isEmpty ? null : _tryJson(text), res.headers);
  }

  final init = {
    'jsonrpc': '2.0',
    'id': 1,
    'method': 'initialize',
    'params': {
      'protocolVersion': '2025-06-18',
      'capabilities': {},
      'clientInfo': {'name': 't', 'version': '1'},
    },
  };

  test('lauscht nur auf 127.0.0.1', () async {
    expect(http.isRunning, isTrue);
    final others = (await NetworkInterface.list())
        .expand((i) => i.addresses)
        .where((a) => a.type == InternetAddressType.IPv4 && !a.isLoopback);
    for (final a in others) {
      await expectLater(Socket.connect(a, http.boundPort, timeout: const Duration(seconds: 1)),
          throwsA(isA<SocketException>()), reason: a.address);
    }
  });

  test('Ablauf: initialize, initialized (202), tools/call', () async {
    var (status, body, _) = await post(init);
    expect(status, 200);
    expect(((body! as Map)['result'] as Map)['protocolVersion'], '2025-06-18');
    (status, body, _) = await post({'jsonrpc': '2.0', 'method': 'notifications/initialized'},
        headers: {'mcp-protocol-version': '2025-06-18'});
    expect(status, 202);
    expect(body, isNull);
    (status, body, _) = await post({
      'jsonrpc': '2.0',
      'id': 2,
      'method': 'tools/call',
      'params': {
        'name': 'open_map',
        'arguments': {'path': '${h.dir.path}${Platform.pathSeparator}Testreise.mmap'},
      },
    }, headers: {'mcp-protocol-version': '2025-06-18'});
    expect(status, 200);
    expect(jsonEncode(body), contains('Geöffnet: m1'));
  });

  test('Token fehlt oder falsch → 401', () async {
    var (status, body, headers) = await post(init, auth: null);
    expect(status, 401);
    expect(headers.value('www-authenticate'), startsWith('Bearer'));
    expect(jsonEncode(body), contains('KI verbinden'));
    (status, _, _) = await post(init, auth: 'Bearer falsch');
    expect(status, 401);
    (status, _, _) = await post(init, auth: 'Basic $token');
    expect(status, 401);
  });

  test('fremder Origin oder Host → 403 (DNS-Rebinding)', () async {
    var (status, _, _) = await post(init, origin: 'https://evil.example');
    expect(status, 403);
    (status, _, _) = await post(init, origin: 'null');
    expect(status, 403);
    (status, _, _) = await post(init, origin: 'http://localhost:1');
    expect(status, 403);
    (status, _, _) = await post(init, origin: 'http://127.0.0.1:${http.boundPort}');
    expect(status, 200);
    (status, _, _) = await post(init, host: 'evil.example');
    expect(status, 403);
  });

  test('nur POST auf /mcp, JSON, Größe begrenzt', () async {
    var (status, _, headers) = await post(null, method: 'GET');
    expect(status, 405);
    expect(headers.value('allow'), 'POST');
    (status, _, _) = await post(null, method: 'DELETE');
    expect(status, 405);
    (status, _, _) = await post(init, path: '/anders');
    expect(status, 404);
    final req = await client.post('127.0.0.1', http.boundPort, '/mcp');
    req.headers.set('authorization', 'Bearer $token');
    req.headers.contentType = ContentType.text;
    req.write('x');
    expect((await req.close()).statusCode, 415);
    final big = McpHttpServer(server: h.server, token: token, port: 0, maxBodyBytes: 100);
    await big.start();
    addTearDown(big.stop);
    final r2 = await client.post('127.0.0.1', big.boundPort, '/mcp');
    r2.headers.set('authorization', 'Bearer $token');
    r2.headers.contentType = ContentType.json;
    r2.write(jsonEncode({...init, 'pad': 'x' * 500}));
    expect((await r2.close()).statusCode, 413);
  });

  test('modern: Kopfzeilen müssen zum Inhalt passen', () async {
    Map<String, Object?> req(String method, [Map<String, Object?> extra = const {}]) => {
          'jsonrpc': '2.0',
          'id': 5,
          'method': method,
          'params': {
            ...extra,
            '_meta': {mcpMetaVersion: '2026-07-28'},
          },
        };
    var (status, body, _) = await post(req('tools/list'),
        headers: {'mcp-protocol-version': '2026-07-28', 'mcp-method': 'tools/list'});
    expect(status, 200);
    expect(((body! as Map)['result'] as Map)['resultType'], 'complete');
    (status, body, _) = await post(req('tools/list'), headers: {'mcp-protocol-version': '2026-07-28'});
    expect(status, 400);
    expect(((body! as Map)['error'] as Map)['code'], McpCodes.headerMismatch);
    (status, body, _) = await post(req('tools/call', {'name': 'list_maps', 'arguments': {}}),
        headers: {
          'mcp-protocol-version': '2026-07-28',
          'mcp-method': 'tools/call',
          'mcp-name': 'get_map',
        });
    expect(status, 400);
    (status, body, _) = await post(req('tools/call', {'name': 'list_maps', 'arguments': {}}),
        headers: {
          'mcp-protocol-version': '2026-07-28',
          'mcp-method': 'tools/call',
          'mcp-name': '=?base64?${base64.encode(utf8.encode('list_maps'))}?=',
        });
    expect(status, 200, reason: jsonEncode(body));
    (status, body, _) = await post(req('gibt/es/nicht'),
        headers: {'mcp-protocol-version': '2026-07-28', 'mcp-method': 'gibt/es/nicht'});
    expect(status, 404);
    expect(((body! as Map)['error'] as Map)['code'], McpCodes.methodNotFound);
    // Klassisch mit unbekannter Version in der Kopfzeile.
    (status, _, _) = await post(init, headers: {'mcp-protocol-version': '1999-01-01'});
    expect(status, 400);
  });

  test('Token-Wechsel gilt sofort', () async {
    http.token = 'neu';
    var (status, _, _) = await post(init);
    expect(status, 401);
    (status, _, _) = await post(init, auth: 'Bearer neu');
    expect(status, 200);
  });
}

Object? _tryJson(String s) {
  try {
    return jsonDecode(s);
  } on FormatException {
    return s;
  }
}
