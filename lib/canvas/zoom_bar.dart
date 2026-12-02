// Schwebende Zoom-Leiste: −, Zoomwert (Klick = 100 %), +, Einpassen.

import 'package:flutter/material.dart';

import '../design/areole_theme.dart';
import '../design/platform_keys.dart';
import '../design/tokens.dart';
import 'canvas_controller.dart';

class ZoomBar extends StatelessWidget {
  const ZoomBar({super.key, required this.controller, this.compact = false});

  final MapCanvasController controller;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ListenableBuilder(
      listenable: controller.viewport,
      builder: (context, _) {
        final pct = (controller.viewport.scale * 100).round();
        Widget btn(IconData icon, String tip, VoidCallback onTap, {Key? key}) =>
            Tooltip(
              message: tip,
              child: InkResponse(
                key: key,
                onTap: onTap,
                radius: 18,
                child: SizedBox(
                  width: 32,
                  height: 32,
                  child: Icon(icon, size: 18, color: p.textBody),
                ),
              ),
            );
        return Container(
          decoration: BoxDecoration(
            color: p.chrome,
            borderRadius: BorderRadius.circular(AreoleRadius.pill),
            border: Border.all(color: p.chromeLine),
            boxShadow: AreoleShadows.float(p.brightness),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  btn(
                    Icons.remove_rounded,
                    keysText('Verkleinern (Strg+−)'),
                    controller.zoomOut,
                    key: const Key('zoom-out'),
                  ),
                  if (!compact)
                    Tooltip(
                      message: 'Auf 100 % setzen',
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: controller.zoomReset,
                        child: SizedBox(
                          width: 50,
                          height: 32,
                          child: Center(
                            child: Text(
                              '$pct %',
                              style: TextStyle(
                                fontFamily: kAreoleFont,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: p.text,
                                fontFeatures: kTabularFigures,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  btn(
                    Icons.add_rounded,
                    keysText('Vergrößern (Strg+=)'),
                    controller.zoomIn,
                    key: const Key('zoom-in'),
                  ),
                  Container(
                    width: 1,
                    height: 18,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    color: p.chromeLine,
                  ),
                  btn(
                    Icons.fit_screen_rounded,
                    keysText('Einpassen (Strg+F5)'),
                    controller.fitToView,
                    key: const Key('zoom-fit'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
