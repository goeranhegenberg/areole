// KI-Zugriff (MCP) der Desktop-App: Einstellungen, eingebauter Server auf
// 127.0.0.1 und Statushinweis („KI verbunden", „KI hat … geändert").
// Standardmäßig AUS; nur Windows/Linux/macOS (Android/Web: kein Server).

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../mcp/http_transport.dart';
import '../../mcp/map_backend.dart';
import '../../mcp/mcp_server.dart';
import '../about/app_version.dart';
import '../shell/workspace.dart';
import 'workspace_backend.dart';

/// Gibt es auf dieser Plattform einen eingebauten Server?
bool get aiServerSupported =>
    !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

class AiAccess extends ChangeNotifier {
  AiAccess(this.ws, {this.persist = true});

  final Workspace ws;

  static final _of = Expando<AiAccess>('aiAccess');

  /// KI-Zugriff des Arbeitsbereichs (null = keiner registriert, z. B. Web).
  static AiAccess? of(Workspace ws) => _of[ws];
  static void attach(Workspace ws, AiAccess a) => _of[ws] = a;

  /// Einstellungen in SharedPreferences schreiben (Tests: aus).
  final bool persist;

  static const _kEnabled = 'areole.mcp.enabled';
  static const _kPort = 'areole.mcp.port';
  static const _kToken = 'areole.mcp.token';
  static const _kReadOnly = 'areole.mcp.readOnly';

  bool _enabled = false;
  bool get enabled => _enabled;
  int _port = mcpDefaultPort;
  int get port => _http?.boundPort ?? _port;
  bool _readOnly = false;
  bool get readOnly => _readOnly;
  String _token = '';
  String get token => _token;

  /// Fehler beim Start (Port belegt …), null = läuft bzw. aus.
  String? error;

  McpHttpServer? _http;
  bool get running => _http?.isRunning ?? false;
  String get url => 'http://127.0.0.1:$port/mcp';

  late final McpServer server = McpServer(
    backend: WorkspaceMapBackend(ws),
    version: kAreoleVersion,
    readOnly: () => _readOnly,
    onActivity: _onActivity,
  );

  // ------------------------------------------------------------ Status

  DateTime? lastSeen;
  String? client;
  String? lastChange;
  String? lastChangeMap;
  DateTime? lastChangeAt;
  Timer? _fade;

  /// Wie lange „verbunden" bzw. „hat geändert" angezeigt wird.
  static const connectedFor = Duration(minutes: 3);
  static const changedFor = Duration(seconds: 20);

  void _onActivity(McpActivity a) {
    final now = DateTime.now();
    lastSeen = now;
    client = a.client ?? client;
    if (a.change != null) {
      lastChange = a.change;
      lastChangeMap = a.mapTitle;
      lastChangeAt = now;
    }
    _fade?.cancel();
    _fade = Timer(a.change != null ? changedFor : connectedFor, notifyListeners);
    notifyListeners();
  }

  /// Text für die Statusleiste, null = nichts anzeigen.
  String? get statusText {
    if (!_enabled) return null;
    if (error != null) return 'KI-Zugriff: $error';
    final now = DateTime.now();
    final changedAt = lastChangeAt;
    if (changedAt != null && now.difference(changedAt) < changedFor) {
      return 'KI hat „$lastChange" geändert'
          '${lastChangeMap == null ? '' : ' ($lastChangeMap)'}';
    }
    final seen = lastSeen;
    if (seen != null && now.difference(seen) < connectedFor) {
      return 'KI verbunden${client == null ? '' : ' ($client)'}';
    }
    return _readOnly ? 'KI-Zugriff an (nur lesen)' : 'KI-Zugriff an';
  }

  // ------------------------------------------------------------ Einstellungen

  Future<void> load() async {
    if (!aiServerSupported) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      _enabled = prefs.getBool(_kEnabled) ?? false;
      _port = prefs.getInt(_kPort) ?? mcpDefaultPort;
      _readOnly = prefs.getBool(_kReadOnly) ?? false;
      _token = prefs.getString(_kToken) ?? '';
    } catch (_) {
      // Ohne Plattform-Speicher: Standard (aus).
    }
    if (_enabled) await _start();
    notifyListeners();
  }

  Future<void> _save() async {
    if (!persist) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kEnabled, _enabled);
      await prefs.setInt(_kPort, _port);
      await prefs.setBool(_kReadOnly, _readOnly);
      await prefs.setString(_kToken, _token);
    } catch (_) {}
  }

  Future<void> setEnabled(bool on) async {
    if (on == _enabled && (on == running)) return;
    _enabled = on;
    if (on) {
      await _start();
    } else {
      await _stop();
      _fade?.cancel();
      error = null;
    }
    await _save();
    notifyListeners();
    ws.refresh();
  }

  Future<void> setReadOnly(bool v) async {
    _readOnly = v;
    await _save();
    notifyListeners();
    ws.refresh();
  }

  /// Neuer Port (1024–65535); läuft der Server, startet er neu.
  Future<void> setPort(int port) async {
    if (port < 1024 || port > 65535) {
      throw ArgumentError('Port muss zwischen 1024 und 65535 liegen.');
    }
    _port = port;
    if (_enabled) {
      await _stop();
      await _start();
    }
    await _save();
    notifyListeners();
  }

  /// Neues Token – bisher eingerichtete KI-Programme müssen es übernehmen.
  Future<void> regenerateToken() async {
    _token = newMcpToken();
    _http?.token = _token;
    await _save();
    notifyListeners();
  }

  Future<void> _start() async {
    if (_token.isEmpty) _token = newMcpToken();
    final h = McpHttpServer(server: server, token: _token, port: _port);
    try {
      await h.start();
      _http = h;
      error = null;
    } on SocketException {
      _http = null;
      error = 'Port $_port ist belegt – anderen Port wählen';
    }
  }

  Future<void> _stop() async {
    final h = _http;
    _http = null;
    await h?.stop();
  }

  @override
  void dispose() {
    _fade?.cancel();
    unawaited(_stop());
    super.dispose();
  }
}
