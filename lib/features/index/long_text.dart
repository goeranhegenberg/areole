// Lange Zweigtexte kürzen (Referenz 24: Text endet mit „…", der volle
// Text erscheint als Karte beim Darüberfahren). Das Kürzen macht die
// Layout-Engine (`LayoutEngine.maxTextLines`), hier sitzen Schalter und
// Hover-Karte. Auf dem Handy (kein Hover) zeigt der einzeln gewählte,
// gekürzte Zweig die Karte. Bearbeiten (F2) zeigt immer den vollen Text.

import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../shell/commands.dart';
import '../shell/workspace.dart';

/// Zeilen, ab denen gekürzt wird (Referenz 24 kürzt nach wenigen Zeilen).
const kLongTextLines = 4;

abstract final class LongText {
  static final _off = Expando<bool>('longTextOff');

  static bool enabled(OpenMap tab) => _off[tab] != true;

  /// Schaltet das Kürzen für [tab] (Standard: an).
  static void setEnabled(OpenMap tab, bool on) {
    _off[tab] = !on;
    apply(tab);
  }

  static void apply(OpenMap tab) {
    final engine = tab.canvas.engine;
    final want = enabled(tab) ? kLongTextLines : null;
    // Beim Bearbeiten steht der volle Text im Editor (und im Layout).
    final full = tab.document.editingId;
    if (engine.maxTextLines == want && engine.fullTextId == full) return;
    engine
      ..maxTextLines = want
      ..fullTextId = full;
    tab.canvas.invalidateLayout();
  }
}

Widget longTextOverlay(
  BuildContext context,
  CommandContext ctx,
  OpenMap tab,
  bool mobile,
) => Positioned.fill(
  child: IgnorePointer(
    child: ListenableBuilder(
      listenable: tab.canvas,
      builder: (context, _) => _HoverCard(tab: tab, mobile: mobile),
    ),
  ),
);

class _HoverCard extends StatelessWidget {
  const _HoverCard({required this.tab, required this.mobile});
  final OpenMap tab;
  final bool mobile;

  @override
  Widget build(BuildContext context) {
    final c = tab.canvas;
    final doc = tab.document;
    if (c.dragging.isNotEmpty || doc.editingId != null) {
      return const SizedBox.shrink();
    }
    var id = c.hoverId;
    if (id == null && mobile && doc.selection.length == 1) {
      id = doc.selection.single;
    }
    if (id == null) return const SizedBox.shrink();
    final box = c.layout[id];
    if (box == null || box.content.displayText == null) {
      return const SizedBox.shrink();
    }
    final p = context.palette;
    final rect = c.viewport.toScreenRect(box.rect);
    final size = c.viewport.size;
    const w = 320.0;
    var left = rect.left + 24;
    if (left + w > size.width - 8) left = size.width - 8 - w;
    if (left < 8) left = 8;
    return Stack(
      children: [
        Positioned(
          left: left,
          top: rect.bottom + 6,
          width: w,
          child: Container(
            key: const Key('long-text-card'),
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            decoration: BoxDecoration(
              color: p.chrome,
              borderRadius: BorderRadius.circular(AreoleRadius.l),
              border: Border.all(color: p.chromeLine),
              boxShadow: AreoleShadows.float(p.brightness),
            ),
            child: Text(
              box.topic.text,
              style: TextStyle(
                fontFamily: kAreoleFont,
                fontSize: 13.5,
                height: 1.4,
                color: p.text,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

void registerLongTextFeature(Workspace ws) {
  ws.canvasOverlays.add(longTextOverlay);
  ws.commands.register(
    AreoleCommand(
      id: 'view.longText',
      label: 'Lange Zweigtexte kürzen',
      menu: CommandMenu.view,
      group: 'Anzeigen',
      order: 95,
      keywords: 'kürzen abschneiden lang text hover karte',
      description: 'Texte über $kLongTextLines Zeilen enden mit „…"; der '
          'volle Text erscheint beim Darüberfahren.',
      isEnabled: (c) => c.tab != null && !c.workspace.showingStart,
      isChecked: (c) => c.tab != null && LongText.enabled(c.tab!),
      run: (c) {
        LongText.setEnabled(c.tab!, !LongText.enabled(c.tab!));
        c.workspace.refresh();
      },
    ),
  );
  final attached = Expando<bool>('longTextAttached');
  void attach() {
    for (final tab in ws.tabs) {
      if (attached[tab] == true) continue;
      attached[tab] = true;
      LongText.apply(tab);
      tab.document.addListener(() => LongText.apply(tab));
    }
  }

  ws.addListener(attach);
  attach();
}
