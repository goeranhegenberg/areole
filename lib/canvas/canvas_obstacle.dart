// Schwebende Leiste über der Map-Fläche (Filterleiste, Suche, Kopfzeile des
// Abhak-Modus, Zoom-Leiste …): meldet ihr Rechteck an den
// [MapCanvasController], damit „Einpassen" diesen Bereich freihält.

import 'package:flutter/widgets.dart';

import 'canvas_controller.dart';

class CanvasObstacle extends StatefulWidget {
  const CanvasObstacle({
    super.key,
    required this.controller,
    required this.child,
  });

  final MapCanvasController controller;
  final Widget child;

  @override
  State<CanvasObstacle> createState() => _CanvasObstacleState();
}

class _CanvasObstacleState extends State<CanvasObstacle> {
  final _key = GlobalKey();

  @override
  void didUpdateWidget(CanvasObstacle old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.setObstacle(this, null);
    }
  }

  @override
  void dispose() {
    widget.controller.setObstacle(this, null);
    super.dispose();
  }

  void _report() {
    if (!mounted) return;
    final box = _key.currentContext?.findRenderObject();
    final canvas = widget.controller.canvasBox?.call();
    if (box is! RenderBox ||
        !box.hasSize ||
        canvas == null ||
        !canvas.attached) {
      return;
    }
    final topLeft = canvas.globalToLocal(box.localToGlobal(Offset.zero));
    // Leere Leisten (z. B. ohne Inhalt) belegen nichts.
    final rect = box.size.isEmpty ? null : topLeft & box.size;
    widget.controller.setObstacle(this, rect);
  }

  @override
  Widget build(BuildContext context) {
    // Nach dem Layout messen (Größe und Lage stehen erst dann fest).
    WidgetsBinding.instance.addPostFrameCallback((_) => _report());
    return NotificationListener<SizeChangedLayoutNotification>(
      onNotification: (_) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _report());
        return true;
      },
      child: SizeChangedLayoutNotifier(
        child: KeyedSubtree(key: _key, child: widget.child),
      ),
    );
  }
}
