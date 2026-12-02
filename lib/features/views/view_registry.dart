// Registry der Dokumentansichten (Map, Gliederung …) und der Leisten, die
// über einer Ansicht schweben (Filterleiste, Suche, Brotkrumen).
//
// Die Shell fragt nur die Registry: `ws.views.buildBody(…)` setzt die aktive
// Ansicht samt Leisten zusammen, `ws.views.buildStatusItems(…)` liefert
// zusätzliche Statusleisten-Elemente. Neue Ansichten (Gantt, Kanban …)
// registrieren sich hier, ohne die Shell umzubauen:
//
//   ws.views.register(DocumentView(id: 'outline', label: 'Gliederung',
//       icon: Icons.format_list_bulleted, builder: (context, ctx, tab) => …));

import 'package:flutter/material.dart';

import '../../canvas/canvas_obstacle.dart';
import '../shell/commands.dart';
import '../shell/workspace.dart';

typedef TabWidgetBuilder = Widget Function(
  BuildContext context,
  CommandContext ctx,
  OpenMap tab,
);

/// Ansicht, die die Map-Fläche mit anzeigt (z. B. Gantt unter der Map wie
/// in der Referenz); [mapView] ist die fertige Map-Fläche der Shell.
typedef MapTabWidgetBuilder = Widget Function(
  BuildContext context,
  CommandContext ctx,
  OpenMap tab,
  Widget mapView,
);

/// Wie [TabWidgetBuilder], darf aber nichts liefern (null = nicht anzeigen).
typedef OptionalTabWidgetBuilder = Widget? Function(
  BuildContext context,
  CommandContext ctx,
  OpenMap tab,
);

/// Eine Dokumentansicht. Die Map-Ansicht ist eingebaut ([ViewRegistry.mapId]).
class DocumentView {
  const DocumentView({
    required this.id,
    required this.label,
    required this.icon,
    this.builder,
    this.withMap,
    this.order = 100,
    this.shortcut,
  });

  final String id;
  final String label;
  final IconData icon;

  /// null nur bei der eingebauten Map-Ansicht (die Shell liefert sie).
  final TabWidgetBuilder? builder;

  /// Statt [builder]: Ansicht, die die Map-Fläche einbettet (geteilte Ansicht).
  final MapTabWidgetBuilder? withMap;
  final int order;

  /// Anzeige-Text des Kürzels (Tooltip).
  final String? shortcut;
}

/// Platz einer schwebenden Leiste über der Ansicht.
enum OverlaySlot { topStart, topCenter, topEnd }

class ViewOverlay {
  const ViewOverlay({
    required this.id,
    required this.slot,
    required this.builder,
    this.order = 100,
    this.listenable,
  });

  final String id;
  final OverlaySlot slot;
  final OptionalTabWidgetBuilder builder;
  final int order;

  /// Bei Änderungen dieser Quelle wird die Leiste neu aufgebaut (z. B. der
  /// Such-Controller der Map).
  final Listenable Function(OpenMap tab)? listenable;
}

class StatusItem {
  const StatusItem({required this.id, required this.builder, this.order = 100});
  final String id;
  final OptionalTabWidgetBuilder builder;
  final int order;
}

/// Hülle um den Rumpf des Fensters ([ViewRegistry.bodyWrappers]).
typedef BodyWrapper = Widget Function(
  BuildContext context,
  CommandContext ctx,
  OpenMap tab,
  Widget body,
);

class ViewRegistry extends ChangeNotifier {
  ViewRegistry() {
    _views[mapId] = const DocumentView(
      id: mapId,
      label: 'Map',
      icon: Icons.hub_outlined,
      order: 0,
    );
  }

  static const mapId = 'map';

  final Map<String, DocumentView> _views = {};
  final Map<String, ViewOverlay> _overlays = {};
  final Map<String, StatusItem> _status = {};
  final Expando<String> _active = Expando('activeView');

  List<DocumentView> get views =>
      _views.values.toList()..sort((a, b) => a.order.compareTo(b.order));

  DocumentView? operator [](String id) => _views[id];

  void register(DocumentView v) {
    _views[v.id] = v;
    notifyListeners();
  }

  void registerOverlay(ViewOverlay o) {
    _overlays[o.id] = o;
    notifyListeners();
  }

  void registerStatusItem(StatusItem s) {
    _status[s.id] = s;
    notifyListeners();
  }

  /// Aktive Ansicht einer Map (jede Map merkt sich ihre – wie in der Referenz).
  String activeId(OpenMap tab) {
    final id = _active[tab];
    return id != null && _views.containsKey(id) ? id : mapId;
  }

  DocumentView activeView(OpenMap tab) => _views[activeId(tab)]!;

  /// Hüllen um den Rumpf (z. B. „Fenster teilen"), in der Reihenfolge der
  /// Anmeldung von innen nach außen.
  final List<BodyWrapper> bodyWrappers = [];

  void activate(OpenMap tab, String id) {
    if (!_views.containsKey(id) || activeId(tab) == id) return;
    _active[tab] = id;
    notifyListeners();
  }

  /// Rumpf des Fensters: aktive Ansicht (bzw. [mapView]) plus Leisten.
  Widget buildBody(
    BuildContext context,
    CommandContext ctx,
    OpenMap tab, {
    required Widget mapView,
  }) {
    final view = activeView(tab);
    final body = view.withMap != null
        ? KeyedSubtree(
            key: ValueKey('view-${view.id}'),
            child: view.withMap!(context, ctx, tab, mapView),
          )
        : view.builder == null
        ? mapView
        : KeyedSubtree(
            key: ValueKey('view-${view.id}'),
            child: view.builder!(context, ctx, tab),
          );
    final sources = [
      for (final o in _overlays.values)
        if (o.listenable != null) o.listenable!(tab),
    ];
    var wrapped = body;
    for (final w in bodyWrappers) {
      wrapped = w(context, ctx, tab, wrapped);
    }
    return Stack(
      children: [
        Positioned.fill(child: wrapped),
        Positioned(
          top: 10,
          left: 10,
          right: 10,
          // Einpassen hält die Leisten frei (nur über der Map-Ansicht).
          child: CanvasObstacle(
            controller: tab.canvas,
            child: ListenableBuilder(
              listenable: Listenable.merge(sources),
              builder: (context, _) => _overlayLayer(context, ctx, tab),
            ),
          ),
        ),
      ],
    );
  }

  Widget _overlayLayer(BuildContext context, CommandContext ctx, OpenMap tab) {
    List<Widget> slot(OverlaySlot s) {
      final list = _overlays.values.where((o) => o.slot == s).toList()
        ..sort((a, b) => a.order.compareTo(b.order));
      return [for (final o in list) ?o.builder(context, ctx, tab)];
    }

    final start = slot(OverlaySlot.topStart);
    final center = slot(OverlaySlot.topCenter);
    final end = slot(OverlaySlot.topEnd);
    if (start.isEmpty && center.isEmpty && end.isEmpty) {
      return const SizedBox.shrink();
    }
    return LayoutBuilder(
      builder: (context, c) {
        // Schmal (Handy): untereinander, volle Breite.
        if (c.maxWidth < 760) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final w in [...end, ...center, ...start])
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Align(alignment: Alignment.centerLeft, child: w),
                ),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.topLeft,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: _gap(start),
                ),
              ),
            ),
            if (center.isNotEmpty)
              Column(mainAxisSize: MainAxisSize.min, children: _gap(center)),
            Expanded(
              child: Align(
                alignment: Alignment.topRight,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: _gap(end),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// Leisten neu aufbauen lassen (z. B. nach Öffnen der Suche).
  void refresh() => notifyListeners();

  static List<Widget> _gap(List<Widget> ws) => [
    for (var i = 0; i < ws.length; i++) ...[
      if (i > 0) const SizedBox(height: 8),
      ws[i],
    ],
  ];

  /// Zusätzliche Elemente der Statusleiste (rechts, vor dem Zoom).
  List<Widget> buildStatusItems(
    BuildContext context,
    CommandContext ctx,
    OpenMap tab,
  ) {
    final list = _status.values.toList()
      ..sort((a, b) => a.order.compareTo(b.order));
    return [for (final s in list) ?s.builder(context, ctx, tab)];
  }
}
