// Mac-Fensterrahmen (lib/design/mac_chrome.dart): Platz für die Ampelknöpfe,
// Ziehfläche hinter den Knöpfen, durchscheinende Leisten nur auf dem Mac.

import 'package:areole/design/areole_theme.dart';
import 'package:areole/design/mac_chrome.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

var _taps = 0;

Widget _bar() => Directionality(
      textDirection: TextDirection.ltr,
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 600,
          height: 48,
          child: MacTitleBarArea(
            child: Row(
              children: [
                GestureDetector(
                  key: const Key('knopf'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _taps++,
                  child: const SizedBox(width: 40, height: 40),
                ),
              ],
            ),
          ),
        ),
      ),
    );

void main() {
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    macFullscreen.value = false;
  });

  testWidgets('außerhalb des Mac: nur der Inhalt', (tester) async {
    await tester.pumpWidget(_bar());
    expect(find.byKey(const Key('mac-title-drag')), findsNothing);
    expect(tester.getTopLeft(find.byKey(const Key('knopf'))).dx, 0);
    final p = buildAreoleTheme(Brightness.light).extension<AreolePalette>()!;
    expect(chromeFill(p), p.chrome);
  });

  testWidgets('Mac: Platz für die Ampelknöpfe, im Vollbild nicht',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    await tester.pumpWidget(_bar());
    expect(find.byKey(const Key('mac-title-drag')), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(const Key('knopf'))).dx,
      kMacTrafficLightsInset,
    );
    // Der Knopf liegt über der Ziehfläche und bekommt den Klick.
    _taps = 0;
    await tester.tap(find.byKey(const Key('knopf')));
    expect(_taps, 1);
    macFullscreen.value = true;
    await tester.pump();
    expect(tester.getTopLeft(find.byKey(const Key('knopf'))).dx, 0);
    final p = buildAreoleTheme(Brightness.light).extension<AreolePalette>()!;
    expect(chromeFill(p).a, lessThan(1));
    debugDefaultTargetPlatformOverride = null;
  });
}
