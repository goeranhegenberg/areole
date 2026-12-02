// Anschlüsse der Map-Fläche für Features (wie `MapFileHooks`): Die Fläche
// kennt die Features nicht, die Features setzen beim Start ihre Hooks.

import 'package:flutter/widgets.dart';

import '../document/map_document.dart';
import '../layout/map_layout.dart';
import 'canvas_controller.dart';

/// Rechtsklick (bzw. Langdruck) auf ein Marker-Symbol am Zweig.
typedef MarkerMenuHook = void Function(
  BuildContext context,
  MapCanvasController controller,
  Offset globalPosition,
  TopicBox box,
  MarkerKind kind,
  String? urn,
);

abstract final class CanvasHooks {
  /// Kontextmenü für Marker-Symbole (Referenz: „Ersetzen durch",
  /// „Entfernen" …). null = normales Kontextmenü des Zweigs.
  static MarkerMenuHook? onMarkerMenu;
}
