// Brücke zum nativen Fenster (Windows-Runner `windows/runner/flutter_window.cpp`,
// Linux-Runner `linux/runner/my_application.cc`, macOS-Runner
// `macos/Runner/MainFlutterWindow.swift`).
//
// Kanal `areole/window`:
//   Dart → nativ: `setTitle(String)` – Fenstertitel „<Datei> – Areole".
//                 `setAppearance('light'|'dark'|'system')` – nur macOS: Hell/Dunkel
//                 der Titelleiste folgt der App ([syncWindowAppearance]).
//   nativ → Dart: `fullscreenChanged(bool)` – nur macOS ([macFullscreen]).
//   nativ → Dart: `openFiles(List<String>)` – ein zweiter Programmstart hat
//                 Dateien übergeben (Explorer/Dateimanager „Öffnen mit"), das laufende
//                 Fenster öffnet sie.
// Auf anderen Plattformen ohne Gegenstelle passiert einfach nichts.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/services.dart';

import '../../design/mac_chrome.dart';

class WindowBridge {
  WindowBridge({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('areole/window');

  final MethodChannel _channel;
  String? _lastTitle;

  /// Empfängt Dateien aus weiteren Programmstarts.
  void listen(void Function(List<String> paths) onOpenFiles) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'openFiles') {
        final args = call.arguments;
        if (args is List) onOpenFiles([for (final a in args) '$a']);
      } else if (call.method == 'fullscreenChanged') {
        // macOS: im Vollbild keine Ampelknöpfe (mac_chrome.dart).
        macFullscreen.value = call.arguments == true;
      }
      return null;
    });
    // macOS hebt Dateien aus dem Finder auf, bis Dart zuhört (sonst blieben
    // sie auf der Startseite liegen, solange sich der Titel nicht ändert).
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.macOS) {
      _channel.invokeMethod<void>('ready').catchError((Object _) {});
    }
  }

  /// Setzt den Fenstertitel (nur bei Änderung).
  Future<void> setTitle(String title) async {
    if (title == _lastTitle) return;
    _lastTitle = title;
    try {
      await _channel.invokeMethod<void>('setTitle', title);
    } on MissingPluginException {
      // Keine native Gegenstelle (Tests, Web, Android).
    } on PlatformException {
      // Titel ist Kosmetik – nie die App stören.
    }
  }
}

/// Fenstertitel wie in der Referenz: „Datei – Areole", ungespeichert mit „*".
String windowTitleFor(String? docTitle, {bool dirty = false}) {
  if (docTitle == null || docTitle.isEmpty) return 'Areole';
  return '$docTitle${dirty ? '*' : ''} – Areole';
}

ThemeMode? _lastAppearance;

/// macOS: Titelleiste (transparent über der Areole-Leiste) hell/dunkel wie die
/// App, auch wenn Areole selbst vom System abweicht. Anderswo nichts.
void syncWindowAppearance(ThemeMode mode) {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.macOS) return;
  if (mode == _lastAppearance) return;
  _lastAppearance = mode;
  const MethodChannel('areole/window')
      .invokeMethod<void>('setAppearance', mode.name)
      .then<void>((_) {}, onError: (Object _) {});
}
