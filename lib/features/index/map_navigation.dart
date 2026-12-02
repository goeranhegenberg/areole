// Springen zu Zweigen und zwischen verknüpften Maps: Zweig sichtbar machen
// (eingeklappte Eltern aufklappen, Map-Ansicht, auswählen, zentrieren) und
// verknüpfte Map in Areole öffnen – mit „Zurück zu …" im Ziel-Tab.

import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../../model/mind_map.dart';
import '../content/link_target.dart';
import '../shell/commands.dart';
import '../shell/workspace.dart';
import '../views/view_registry.dart';
import 'linked_maps.dart';

/// Rücksprung-Ziel eines über einen Link geöffneten Tabs.
class LinkBack {
  LinkBack(this.from, this.topicId);
  final OpenMap from;
  final String? topicId;
}

abstract final class MapNavigation {
  static final _back = Expando<LinkBack>('LinkBack');

  /// Meldet Änderungen der Rücksprünge (für die „Zurück"-Leiste).
  static final changes = ValueNotifier<int>(0);

  static LinkBack? backOf(OpenMap tab) => _back[tab];

  /// Macht [id] in [tab] sichtbar und wählt ihn aus.
  static void reveal(Workspace ws, OpenMap tab, String id) {
    final doc = tab.document;
    final t = doc.findById(id);
    if (t == null) return;
    final closed = <Topic>[];
    Topic? p = doc.parentOf(t) ?? doc.calloutOwnerOf(t);
    while (p != null) {
      if (p.collapsed) closed.add(p);
      p = doc.parentOf(p) ?? doc.calloutOwnerOf(p);
    }
    if (closed.isNotEmpty) {
      doc.mutate('Zum Zweig aufklappen', () {
        for (final c in closed) {
          c.collapsed = false;
        }
      });
    }
    ws.views.activate(tab, ViewRegistry.mapId);
    doc.select(id);
    // Nach dem nächsten Layout zentrieren (Ansichtswechsel, neue Map).
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => tab.canvas.centerOnTopic(id),
    );
    tab.canvas.centerOnTopic(id);
  }

  /// Öffnet die verknüpfte Map [url] (Pfad relativ zur aktuellen Map) in
  /// einem Tab; [fromTopicId] = Zweig mit dem Link (Rücksprung).
  static Future<bool> openLink(
    CommandContext ctx,
    String url,
    String? fromTopicId,
  ) async {
    if (!isMapUrl(url)) return false;
    final from = ctx.tab;
    final (file, targetId) = splitMapUrl(url);
    final link = MapLink(
      topicId: fromTopicId ?? '',
      topicText: '',
      path: _resolve(file, from?.document.path),
      targetTopicId: targetId,
    );
    await openMap(ctx.workspace, link, from: from);
    return true;
  }

  static String _resolve(String file, String? mapPath) =>
      LinkTarget.resolvePath(file, mapPath: mapPath);

  /// Öffnet [link] (neuer Tab oder vorhandener) und merkt den Rücksprung.
  static Future<OpenMap?> openMap(
    Workspace ws,
    MapLink link, {
    OpenMap? from,
  }) async {
    if (!link.exists) {
      ws.toast(
        'Verknüpfte Map „${link.path}" gibt es nicht (verschoben oder '
        'umbenannt?). Link am Zweig bearbeiten (${keysText('Strg+K')}).',
      );
      return null;
    }
    final tab = await ws.openPath(link.path);
    if (tab == null) return null;
    if (from != null && !identical(from, tab)) {
      _back[tab] = LinkBack(from, link.topicId.isEmpty ? null : link.topicId);
      changes.value++;
    }
    final target = link.targetTopicId;
    if (target != null) reveal(ws, tab, target);
    return tab;
  }

  /// Zurück zur Map, aus der [tab] per Link geöffnet wurde.
  static void goBack(Workspace ws, OpenMap tab) {
    final back = _back[tab];
    if (back == null) return;
    final i = ws.tabs.indexOf(back.from);
    if (i < 0) {
      ws.toast('Die Ausgangs-Map ist nicht mehr geöffnet.');
      _back[tab] = null;
      changes.value++;
      return;
    }
    ws.activate(i);
    final id = back.topicId;
    if (id != null) reveal(ws, back.from, id);
  }
}

/// „← Zurück zu …" oben links über der Ansicht eines per Link geöffneten Tabs.
class LinkBackChip extends StatelessWidget {
  const LinkBackChip({super.key, required this.ctx, required this.tab});
  final CommandContext ctx;
  final OpenMap tab;

  @override
  Widget build(BuildContext context) {
    final back = MapNavigation.backOf(tab)!;
    final p = context.palette;
    return Material(
      color: p.chrome,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AreoleRadius.pill),
        side: BorderSide(color: p.chromeLine),
      ),
      child: InkWell(
        key: const Key('link-back'),
        borderRadius: BorderRadius.circular(AreoleRadius.pill),
        onTap: () => MapNavigation.goBack(ctx.workspace, tab),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.arrow_back_rounded, size: 16, color: p.accent),
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 260),
                child: Text(
                  'Zurück zu „${back.from.document.title}"',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: kAreoleFont,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: p.accent,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
