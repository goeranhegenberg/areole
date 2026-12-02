// Gemeinsame Helfer für Widget-Tests der Shell und der Map-Fläche.

import 'package:areole/canvas/map_canvas.dart';
import 'package:areole/features/shell/workspace.dart';
import 'package:areole/main.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Startet die App in [size] (logische Pixel) und liefert den Arbeitsbereich.
Future<Workspace> pumpAreole(
  WidgetTester tester, {
  Size size = const Size(1440, 900),
  bool openSample = true,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final ws = createWorkspace();
  ws.themeMode = ThemeMode.light;
  if (openSample) ws.openSample();
  await tester.pumpWidget(AreoleApp(workspace: ws));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  return ws;
}

/// Inline-Editor auf der Map-Fläche (die Seitenleiste hat eigene Textfelder,
/// z. B. den Notiz-Editor).
Finder inlineEditor() => find.descendant(
  of: find.byType(MapCanvas),
  matching: find.byType(TextField),
);

Topic topicByText(Workspace ws, String text) =>
    ws.current!.document.map.allTopics.firstWhere((t) => t.text == text);

/// Bildschirmposition (global) der Mitte des Thementextes. Bewusst der Text
/// und nicht die Box-Mitte: dort kann ein Marker-Symbol liegen, dessen Klick
/// in der Gruppe weiterschaltet (wie die Referenz) statt auszuwählen.
Offset topicCenter(WidgetTester tester, Workspace ws, String text) {
  final tab = ws.current!;
  final box = tab.canvas.layout[topicByText(ws, text).id]!;
  final origin = tester.getTopLeft(find.byType(MapCanvas));
  return origin +
      tab.canvas.viewport.toScreen(box.abs(box.content.textRect).center);
}

Offset toggleCenter(WidgetTester tester, Workspace ws, String text) {
  final tab = ws.current!;
  final box = tab.canvas.layout[topicByText(ws, text).id]!;
  final origin = tester.getTopLeft(find.byType(MapCanvas));
  return origin + tab.canvas.viewport.toScreen(box.toggleCenter);
}

/// Tastenkombination mit Modifikatoren.
Future<void> pressKeys(
  WidgetTester tester,
  LogicalKeyboardKey key, {
  bool ctrl = false,
  bool shift = false,
  bool alt = false,
}) async {
  if (ctrl) await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  if (alt) await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
  await tester.sendKeyEvent(key);
  if (alt) await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
  if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  if (ctrl) await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pump();
}

/// Lässt die Austreiben-Animation auslaufen.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 80));
  }
}
