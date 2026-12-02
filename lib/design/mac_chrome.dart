// Fensterrahmen auf dem Mac wie bei Mac-Programmen mit Werkzeugleiste
// (Gegenstück: macos/Runner/MainFlutterWindow.swift):
// - die Ampelknöpfe sitzen links in der Befehlsleiste ([MacTitleBarArea] hält
//   ihnen Platz frei, außer im Vollbild),
// - die Befehlsleiste ist die Titelleiste: Ziehen bewegt das Fenster,
//   Doppelklick zoomt (Systemeinstellung),
// - Leisten (Befehlsleiste, Seitenleiste, Tabs, Statusleiste) sind
//   durchscheinend ([chromeFill]); dahinter liegt eine Vibrancy-Fläche, der
//   Schreibtisch schimmert durch. Die Map und Dialoge bleiben deckend.
// Schalter ist `defaultTargetPlatform` wie bei den Tastenkürzeln
// (platform_keys.dart): Tests laufen als Android, außer sie stellen macOS ein.

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'areole_theme.dart';

/// Mac-Fensterrahmen aktiv (echter macOS-Desktop, nicht im Browser).
bool get macChrome => !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;

/// Fenster im Vollbild (meldet der Runner: `fullscreenChanged`).
final ValueNotifier<bool> macFullscreen = ValueNotifier(false);

/// Platz links in der Befehlsleiste für Schließen/Minimieren/Zoomen.
const double kMacTrafficLightsInset = 80;

/// Füllung der Leisten: auf dem Mac durchscheinend über der Vibrancy.
Color chromeFill(AreolePalette p) =>
    macChrome ? p.chrome.withValues(alpha: p.isDark ? 0.55 : 0.5) : p.chrome;

void _call(String method) {
  const MethodChannel('areole/window')
      .invokeMethod<void>(method)
      .then<void>((_) {}, onError: (Object _) {});
}

/// Befehlsleiste als Titelleiste: leere Stellen ziehen das Fenster,
/// Doppelklick zoomt; links Platz für die Ampelknöpfe. Knöpfe in [child]
/// bekommen ihre Klicks wie bisher (die Ziehfläche liegt dahinter). Außerhalb
/// des Mac nur [child].
class MacTitleBarArea extends StatelessWidget {
  const MacTitleBarArea({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!macChrome) return child;
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: GestureDetector(
            key: const Key('mac-title-drag'),
            behavior: HitTestBehavior.opaque,
            onPanStart: (_) => _call('startDrag'),
            onDoubleTap: () => _call('titleBarDoubleClick'),
          ),
        ),
        ValueListenableBuilder<bool>(
          valueListenable: macFullscreen,
          builder: (context, fullscreen, child) => Padding(
            padding: EdgeInsets.only(
              left: fullscreen ? 0 : kMacTrafficLightsInset,
            ),
            child: child,
          ),
          child: child,
        ),
      ],
    );
  }
}
