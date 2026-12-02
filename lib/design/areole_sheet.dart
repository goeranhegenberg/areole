// Bottom-Sheets im Areole-Rahmen (Handy).
//
// Flutter legt ein modales Bottom-Sheet bis an den Bildschirmrand – unter die
// Android-Navigationsleiste (3 Tasten oder Gestenleiste) und unter die
// Bildschirmtastatur. [showAreoleSheet] hält beides frei: Der Sheet-Hintergrund
// reicht bis zum Rand, der Inhalt endet über der System-Einrückung
// (`MediaQuery.viewPadding`) bzw. über der Tastatur (`viewInsets`). Oben bleibt
// die Statusleiste frei, seitlich die Aussparungen im Querformat.

import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Öffnet ein modales Bottom-Sheet, dessen Inhalt nie unter System-Leisten
/// oder Tastatur rutscht.
///
/// [heightFactor] = feste Höhe (Anteil der Bildschirmhöhe, z. B. für
/// Register mit eigener Scrollfläche), sonst wächst das Sheet mit dem Inhalt
/// bis [maxHeightFactor]. Beide werden auf die tatsächlich freie Höhe
/// (ohne Statusleiste, Tastatur, Navigationsleiste) begrenzt.
Future<T?> showAreoleSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  double? heightFactor,
  double maxHeightFactor = 0.85,
  bool showDragHandle = true,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: showDragHandle,
    builder: (sheet) => AreoleSheetBody(
      heightFactor: heightFactor,
      maxHeightFactor: maxHeightFactor,
      child: Builder(builder: builder),
    ),
  );
}

/// Inhalt eines Bottom-Sheets mit freigehaltener Navigationsleiste und
/// Tastatur (auch für eigene `showModalBottomSheet`-Aufrufe).
class AreoleSheetBody extends StatelessWidget {
  const AreoleSheetBody({
    super.key,
    required this.child,
    this.heightFactor,
    this.maxHeightFactor = 0.85,
  });

  final Widget child;
  final double? heightFactor;
  final double maxHeightFactor;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final keyboard = mq.viewInsets.bottom;
    // Navigationsleiste (3 Tasten/Gesten); bei offener Tastatur liegt sie
    // darunter (`padding.bottom` ist dann 0).
    final system = mq.padding.bottom;
    final screen = mq.size.height;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard + system),
      child: LayoutBuilder(
        builder: (context, box) {
          // Freie Höhe unter Statusleiste und Griff (zieht das Sheet ab).
          final free = box.hasBoundedHeight
              ? math.max(120.0, box.maxHeight)
              : screen;
          final maxH = math.min(free, screen * maxHeightFactor);
          final h = heightFactor;
          final body = MediaQuery.removeViewInsets(
            context: context,
            removeBottom: true,
            child: MediaQuery.removePadding(
              context: context,
              removeBottom: true,
              child: child,
            ),
          );
          return h != null
              ? SizedBox(height: math.min(maxH, screen * h), child: body)
              : ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: maxH),
                  child: body,
                );
        },
      ),
    );
  }
}
