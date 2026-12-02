// Ebenen über der Map-Fläche (z. B. Kopfzeile des Abhak-Modus).
//
// Features hängen sich ein mit
//   workspace.canvasOverlays.add((context, ctx, tab, mobile) => …);
// Der Builder liefert ein Kind für den Stack über der Fläche (meist
// `Positioned`/`Positioned.fill`) und hört selbst auf seinen Zustand.

import 'package:flutter/widgets.dart';

import 'commands.dart';
import 'workspace.dart';

typedef CanvasOverlayBuilder = Widget Function(
  BuildContext context,
  CommandContext ctx,
  OpenMap tab,
  bool mobile,
);
