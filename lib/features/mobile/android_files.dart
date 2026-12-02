// Dart-Seite des Kanals `areole/android_files` (MainActivity.kt):
// System-Dateidialog, Lesen/Schreiben von content://-URIs, „Öffnen mit"/Teilen.

import 'package:flutter/services.dart';

/// Eine vom System gelieferte Datei (Ergebnis von Dialog, Abfrage, Eingang).
class SafDocument {
  const SafDocument({
    required this.uri,
    this.name,
    this.size,
    this.modified,
    this.writable = false,
    this.error,
  });

  factory SafDocument.fromMap(Map<Object?, Object?> m) {
    final modified = m['modified'];
    return SafDocument(
      uri: m['uri']! as String,
      name: m['name'] as String?,
      size: (m['size'] as num?)?.toInt(),
      modified: modified is num && modified > 0
          ? DateTime.fromMillisecondsSinceEpoch(modified.toInt())
          : null,
      writable: m['writable'] == true,
      error: m['error'] as String?,
    );
  }

  final String uri;

  /// Anzeigename laut Anbieter (kann fehlen).
  final String? name;
  final int? size;

  /// Letzte Änderung laut Anbieter (nicht jeder Anbieter liefert sie).
  final DateTime? modified;

  /// Darf Areole in diese URI zurückschreiben?
  final bool writable;

  /// Fehler beim Abfragen (z. B. Berechtigung schon wieder entzogen).
  final String? error;
}

/// Zugriff auf Dateien über das Storage Access Framework.
class AndroidFiles {
  AndroidFiles({MethodChannel? channel})
    : channel = channel ?? const MethodChannel(channelName);

  static const channelName = 'areole/android_files';
  final MethodChannel channel;

  /// System-Dialog „Datei öffnen"; [initialUri] = Startordner (z. B. die
  /// zuletzt geöffnete Datei). null = abgebrochen.
  Future<SafDocument?> pickOpen({String? initialUri}) async {
    final r = await channel.invokeMapMethod<Object?, Object?>('pickOpen', {
      'initialUri': initialUri,
    });
    return r == null ? null : SafDocument.fromMap(r);
  }

  /// System-Dialog „Speichern unter" (legt die Datei an). null = abgebrochen.
  Future<SafDocument?> pickSave(String name) async {
    final r = await channel.invokeMapMethod<Object?, Object?>('pickSave', {
      'name': name,
    });
    return r == null ? null : SafDocument.fromMap(r);
  }

  Future<Uint8List> read(String uri) async {
    final r = await channel.invokeMethod<Uint8List>('read', {'uri': uri});
    if (r == null) throw StateError('Datei ist leer oder nicht lesbar: $uri');
    return r;
  }

  /// Überschreibt den Inhalt von [uri] (Anbieter-Modus „wt").
  Future<void> write(String uri, Uint8List bytes) =>
      channel.invokeMethod<void>('write', {'uri': uri, 'bytes': bytes});

  Future<SafDocument> describe(String uri) async {
    final r = await channel.invokeMapMethod<Object?, Object?>('describe', {
      'uri': uri,
    });
    return SafDocument.fromMap(r ?? {'uri': uri});
  }

  /// Dateien, die per „Öffnen mit"/Teilen an die App gingen (einmalig).
  Future<List<SafDocument>> takeIncoming() async {
    final r = await channel.invokeListMethod<Object?>('takeIncoming');
    return [
      for (final e in r ?? const <Object?>[])
        if (e is Map) SafDocument.fromMap(e),
    ];
  }

  /// Gibt dauerhafte Berechtigungen frei, außer für [keep] (Android erlaubt
  /// nur eine begrenzte Zahl je App).
  Future<void> releaseExcept(List<String> keep) =>
      channel.invokeMethod<void>('releaseExcept', {'keep': keep});

  /// [onIncoming] wird aufgerufen, wenn zur Laufzeit neue Dateien eintreffen
  /// (App lief schon). Dann [takeIncoming] aufrufen.
  void listen(VoidCallback onIncoming) {
    channel.setMethodCallHandler((call) async {
      if (call.method == 'incoming') onIncoming();
      return null;
    });
  }
}
