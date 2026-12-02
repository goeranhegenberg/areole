// Map-Verlauf (Alt+← / Alt+→): geschlossene Maps werden nicht festgehalten
// (sonst blieben Map und Undo-Verlauf jeder geschlossenen Map im Speicher).

import 'package:areole/document/map_document.dart';
import 'package:areole/features/input/input_feature.dart';
import 'package:areole/features/input/input_ids.dart';
import 'package:areole/features/shell/commands.dart';
import 'package:areole/main.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('geschlossene Maps fallen aus dem Verlauf, Navigation bleibt',
      (tester) async {
    late BuildContext context;
    await tester.pumpWidget(Builder(builder: (c) {
      context = c;
      return const SizedBox();
    }));
    final ws = createWorkspace();
    MapDocument doc(String t) => MapDocument.blank(title: t);
    final a = doc('A'), b = doc('B'), c = doc('C');
    ws
      ..openDocument(a)
      ..openDocument(b)
      ..openDocument(c);
    expect(mapHistoryOf(ws), [a, b, c]);

    // Mittlere Map schließen.
    ws.closeTab(ws.tabs.indexWhere((t) => t.document == b));
    expect(mapHistoryOf(ws), [a, c]);
    expect(identical(ws.current!.document, c), isTrue);

    // Alt+← springt von C zurück zu A (B ist weg).
    ws.commands[InputIds.mapBack]!.run(CommandContext(ws, context));
    expect(identical(ws.current!.document, a), isTrue);

    // Alle schließen (Startseite): nichts bleibt im Verlauf.
    while (ws.tabs.isNotEmpty) {
      ws.closeTab(0);
    }
    expect(ws.showingStart, isTrue);
    expect(mapHistoryOf(ws), isEmpty);
    ws.dispose();
  });
}
