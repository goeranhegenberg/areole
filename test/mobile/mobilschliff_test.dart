// Feinschliff am Handy: Bottom-Sheets halten Navigationsleiste und Tastatur
// frei, Befehls-Sheets gruppiert mit passenden Symbolen, lesbare
// Startansicht, Einpassen füllt die Fläche, Selawik statt Segoe UI,
// dichteabhängige Haarlinien, Abhak-Kopf.

import 'dart:io';

import 'package:areole/canvas/canvas_controller.dart';
import 'package:areole/canvas/map_canvas.dart';
import 'package:areole/design/areole_sheet.dart';
import 'package:areole/design/areole_theme.dart';
import 'package:areole/features/packing/packing_view.dart';
import 'package:areole/features/shell/command_icons.dart';
import 'package:areole/features/shell/commands.dart';
import 'package:areole/features/shell/mobile_command_sheet.dart';
import 'package:areole/layout/text_measurer.dart';
import 'package:areole/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/app_harness.dart';
import '../support/test_fonts.dart';

const _phone = Size(432, 936);

/// Simuliert die Android-3-Tasten-Leiste (48 dp) und die Statusleiste.
void _systemBars(WidgetTester tester, {double bottom = 48}) {
  tester.view.viewPadding = FakeViewPadding(top: 40, bottom: bottom);
  tester.view.padding = FakeViewPadding(top: 40, bottom: bottom);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 80));
  }
}

void main() {
  setUpAll(loadAppFonts);

  group('Bottom-Sheets und Systemleisten', () {
    for (final menu in CommandMenu.bar) {
      testWidgets(
        'Menü ${menu.label}: letzter Eintrag über der Navigationsleiste',
        (tester) async {
          final ws = await pumpAreole(tester, size: _phone);
          _systemBars(tester);
          await tester.pump();
          await tester.tap(find.byKey(Key('mobile-menu-${menu.name}')));
          await _settle(tester);
          final list = find.byKey(Key('mobile-sheet-${menu.name}'));
          expect(list, findsOneWidget);
          // Ganz nach unten scrollen (bis die Liste steht): der letzte Eintrag
          // muss vollständig über der Navigationsleiste stehen.
          final scroll = tester.state<ScrollableState>(
            find.descendant(of: list, matching: find.byType(Scrollable)),
          );
          for (var i = 0; i < 20; i++) {
            final before = scroll.position.pixels;
            await tester.drag(list, const Offset(0, -3000));
            await _settle(tester);
            if (scroll.position.pixels == before) break;
          }
          final last = ws.commands.forMenu(menu).last;
          final item = find.byKey(Key('mobile-cmd-${last.id}'));
          expect(item, findsOneWidget, reason: last.id);
          expect(
            tester.getRect(item).bottom,
            lessThanOrEqualTo(_phone.height - 48 + 0.5),
            reason: '${last.label} liegt unter der Navigationsleiste',
          );
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets('Seitenleiste als Sheet endet über der Navigationsleiste', (
      tester,
    ) async {
      await pumpAreole(tester, size: _phone);
      _systemBars(tester);
      await tester.pump();
      await tester.tap(find.byKey(const Key('mobile-properties')));
      await _settle(tester);
      final body = find.byType(AreoleSheetBody);
      expect(body, findsOneWidget);
      final content = find.descendant(
        of: body,
        matching: find.byType(SizedBox),
      );
      expect(
        tester.getRect(content.first).bottom,
        lessThanOrEqualTo(_phone.height - 48 + 0.5),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('Sheet weicht der Tastatur aus (Gestennavigation)', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => showAreoleSheet<void>(
                    context: context,
                    heightFactor: 0.8,
                    builder: (_) =>
                        const ColoredBox(key: Key('inhalt'), color: Colors.red),
                  ),
                  child: const Text('auf'),
                ),
              ),
            ),
          ),
        ),
      );
      tester.view.physicalSize = _phone;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.view.viewPadding = const FakeViewPadding(top: 40, bottom: 20);
      tester.view.padding = const FakeViewPadding(top: 40, bottom: 20);
      await tester.pump();
      await tester.tap(find.text('auf'));
      await _settle(tester);
      expect(
        tester.getRect(find.byKey(const Key('inhalt'))).bottom,
        lessThanOrEqualTo(_phone.height - 20 + 0.5),
      );
      // Tastatur geht auf: Inhalt endet über der Tastatur, kein Überlauf.
      tester.view.viewInsets = const FakeViewPadding(bottom: 320);
      tester.view.padding = const FakeViewPadding(top: 40);
      await _settle(tester);
      final r = tester.getRect(find.byKey(const Key('inhalt')));
      expect(r.bottom, lessThanOrEqualTo(_phone.height - 320 + 0.5));
      expect(r.top, greaterThanOrEqualTo(40));
      expect(tester.takeException(), isNull);
    });
  });

  group('Befehls-Sheets', () {
    testWidgets('Format: Gruppen-Überschriften, Layout-Kacheln mit aktiver '
        'Wahl, keine wiederholte Kategorie', (tester) async {
      final ws = await pumpAreole(tester, size: _phone);
      await tester.tap(find.byKey(const Key('mobile-menu-format')));
      await _settle(tester);
      expect(find.text('LAYOUT'), findsOneWidget);
      // Die Kategorie steht nicht mehr unter jedem Eintrag.
      expect(find.text('Layout'), findsNothing);
      final sheet = tester.widget<MobileCommandSheet>(
        find.byType(MobileCommandSheet),
      );
      expect(sheet.menu, CommandMenu.format);
      // Aktives Layout (Hauptthema: Map) ist als Kachel erkennbar.
      final tile = find.byKey(const Key('mobile-cmd-format.layout.map'));
      expect(tile, findsOneWidget);
      final material = tester.widget<Material>(
        find.ancestor(of: tile, matching: find.byType(Material)).first,
      );
      final shape = material.shape! as RoundedRectangleBorder;
      expect(shape.side.width, 1.5, reason: 'aktive Kachel hervorgehoben');
      // Nicht aktive Kachel normal umrandet.
      final other = tester.widget<Material>(
        find
            .ancestor(
              of: find.byKey(const Key('mobile-cmd-format.layout.timeline')),
              matching: find.byType(Material),
            )
            .first,
      );
      expect((other.shape! as RoundedRectangleBorder).side.width, 1);
      // „Sortieren: Alphabetisch" steht unter SORTIEREN als „Alphabetisch".
      await tester.drag(
        find.byKey(const Key('mobile-sheet-format')),
        const Offset(0, -3000),
      );
      await _settle(tester);
      expect(find.text('Alphabetisch'), findsOneWidget);
      expect(ws.commands['format.balance'], isNotNull);
    });

    test('jeder Menübefehl hat ein eigenes Symbol (nie das Menü-Symbol)', () {
      final ws = createWorkspace();
      final missing = <String>[];
      for (final m in CommandMenu.bar) {
        for (final c in ws.commands.forMenu(m)) {
          if (commandGlyph(c) != null) continue;
          final icon = c.icon ?? commandIconFallback(c);
          if (icon == Icons.circle_outlined ||
              icon == m.icon && c.icon == null) {
            missing.add(c.id);
          }
        }
      }
      expect(missing, isEmpty);
      expect(
        commandIconFallback(ws.commands['format.balance']!),
        Icons.balance_rounded,
      );
    });

    test('Bezeichnungen ohne wiederholten Gruppennamen', () {
      AreoleCommand c(String label, String? group) => AreoleCommand(
        id: 'x',
        label: label,
        menu: CommandMenu.format,
        group: group,
        run: (_) {},
      );
      expect(
        shortCommandLabel(c('Sortieren: Nach Priorität', 'Sortieren')),
        'Nach Priorität',
      );
      expect(shortCommandLabel(c('Fortschritt 25 %', 'Fortschritt')), '25 %');
      expect(
        shortCommandLabel(c('Fortschritt berechnen', 'Fortschritt')),
        'Berechnen',
      );
      expect(shortCommandLabel(c('Map-Designs …', 'Map')), 'Map-Designs …');
      expect(shortCommandLabel(c('Gliederung', null)), 'Gliederung');
    });
  });

  group('Startansicht und Einpassen am Handy', () {
    testWidgets('Beispiel-Map öffnet lesbar mit allen Hauptzweigen im Blick', (
      tester,
    ) async {
      final ws = await pumpAreole(tester, size: _phone);
      await _settle(tester);
      final c = ws.current!.canvas;
      expect(
        c.viewport.scale,
        greaterThanOrEqualTo(MapCanvasController.phoneReadableScale - 1e-9),
      );
      final area = Offset.zero & tester.getSize(find.byType(MapCanvas));
      final root = ws.current!.document.map.root;
      for (final t in [root, ...root.children]) {
        final r = c.viewport.toScreenRect(c.layout[t.id]!.rect);
        expect(
          area.intersect(r).width,
          greaterThan(r.width * 0.6),
          reason: '${t.text} ist nicht im Blick',
        );
      }
    });

    testWidgets('Einpassen füllt die Fläche fast ganz', (tester) async {
      final ws = await pumpAreole(tester, size: _phone);
      await _settle(tester);
      final c = ws.current!.canvas;
      c.fitToView();
      await tester.pump();
      final shown = c.viewport.toScreenRect(c.layout.bounds);
      final size = tester.getSize(find.byType(MapCanvas));
      // Die beschränkende Achse nutzt ≥ 92 % der Fläche.
      final usedW = shown.width / size.width;
      final usedH =
          shown.height /
          (size.height -
              c.fitPadding.vertical +
              2 * MapCanvasController.phoneFitMargin);
      expect(
        usedW > 0.92 || usedH > 0.92,
        isTrue,
        reason:
            'Breite ${usedW.toStringAsFixed(2)}, '
            'Höhe ${usedH.toStringAsFixed(2)}',
      );
      expect(shown.left, greaterThanOrEqualTo(0));
      expect(shown.right, lessThanOrEqualTo(size.width));
    });
  });

  group('Schrift und Linien', () {
    test('Segoe UI wird außerhalb von Windows zu Selawik', () {
      addTearDown(() => debugSubstituteSegoeUi = null);
      debugSubstituteSegoeUi = true; // wie Android/Linux/macOS
      expect(renderFamily('Segoe UI'), kSegoeSubstitute);
      expect(renderFamily('segoe ui semibold'), kSegoeSubstitute);
      expect(renderFamily('Segoe UI Symbol'), 'Segoe UI Symbol');
      expect(renderFamily('Georgia'), 'Georgia');
      expect(renderFamily('Inter'), isNull);
      debugSubstituteSegoeUi = false; // Windows
      expect(renderFamily('Segoe UI'), 'Segoe UI');
      // Ohne Vorgabe entscheidet das echte Betriebssystem, nicht die
      // (in Tests auf Android stehende) Zielplattform.
      debugSubstituteSegoeUi = null;
      expect(
        renderFamily('Segoe UI'),
        Platform.isWindows ? 'Segoe UI' : kSegoeSubstitute,
      );
    });

    testWidgets('Selawik misst wie Segoe UI (Zweigbreiten wie am PC)', (
      tester,
    ) async {
      if (!Platform.isWindows) return; // Segoe UI nur unter Windows da
      double width(String family, String text, FontWeight w) {
        final tp = TextPainter(
          text: TextSpan(
            text: text,
            style: TextStyle(
              fontFamily: family,
              fontSize: 13.33,
              fontWeight: w,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final r = tp.width;
        tp.dispose();
        return r;
      }

      for (final t in [
        'Winter Schweden 2025',
        'Fährticket Rostock–Trelleborg',
        'Zahnbürste + Zahnpasta',
        'Krankenversicherungskarte',
      ]) {
        for (final w in [FontWeight.w400, FontWeight.w700]) {
          final a = width('Segoe UI', t, w);
          final b = width(kSegoeSubstitute, t, w);
          expect((b - a).abs() / a, lessThan(0.03), reason: '$t $w: $a vs $b');
        }
      }
    });

    testWidgets('Haarlinie: 1 px bei 100 %, mit dem Zoom dünner, nie unter '
        '1 Bildpunkt', (tester) async {
      final ws = await pumpAreole(tester, size: _phone);
      final c = ws.current!.canvas;
      // PC (1 Bildpunkt je Pixel): immer genau 1 Bildpunkt.
      c.screenPixelRatio = 1;
      for (final s in [0.25, 0.5, 1.0, 2.0]) {
        expect(c.hairlineWidth(s) * s, closeTo(1, 1e-9));
      }
      // Handy mit Dichte 2,5.
      c.screenPixelRatio = 2.5;
      expect(c.hairlineWidth(1) * 1, closeTo(1, 1e-9));
      expect(c.hairlineWidth(0.6) * 0.6, closeTo(0.6, 1e-9));
      expect(c.hairlineWidth(0.2) * 0.2 * 2.5, closeTo(1, 1e-9));
      expect(c.hairlineWidth(2) * 2, closeTo(1, 1e-9));
    });
  });

  testWidgets('Abhak-Ring zeigt die Prozentzahl mit %', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAreoleTheme(Brightness.light),
        home: const Center(child: ProgressRing(percent: 33, size: 38)),
      ),
    );
    expect(find.text('33%', findRichText: true), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
