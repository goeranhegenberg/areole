// „Über Areole“: Version passt zur pubspec, Links stimmen mit der Website,
// Lizenz der gebündelten Schrift ist registriert.

import 'dart:async';
import 'dart:io';

import 'package:areole/features/about/about_feature.dart';
import 'package:areole/features/about/app_version.dart';
import 'package:areole/features/shell/commands.dart';
import 'package:areole/main.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/test_fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  test('Version entspricht pubspec.yaml', () {
    final line = File('pubspec.yaml')
        .readAsLinesSync()
        .firstWhere((l) => l.startsWith('version:'));
    expect(line.trim(), 'version: $kAreoleVersion+$kAreoleBuild');
  });

  test('Links zeigen auf vorhandene Seiten der Website', () {
    expect(AreoleLinks.privacy, endsWith('/datenschutz/'));
    expect(AreoleLinks.privacyEn, endsWith('/privacy/'));
    expect(File('tool/website/site/datenschutz.html').existsSync(), isTrue);
    expect(File('tool/website/site/privacy.html').existsSync(), isTrue);
    final index = File('tool/website/site/index.html').readAsStringSync();
    expect(index, contains('href="${AreoleLinks.imprint}"'));
    expect(index, contains('href="/datenschutz/"'));
  });

  test('Lizenz der Schrift Inter ist registriert', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    registerBundledLicenses();
    final entries = await LicenseRegistry.licenses.toList();
    final inter = entries.where((e) => e.packages.contains('Inter (Schrift)'));
    expect(inter, hasLength(1));
    final text = inter.single.paragraphs.map((p) => p.text).join('\n');
    expect(text, contains('SIL OPEN FONT LICENSE'));
    expect(
      entries.where((e) => e.packages.contains('Material Icons (Schrift)')),
      hasLength(1),
    );
  });

  testWidgets('Dialog zeigt Version und öffnet Datenschutz extern', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final opened = <Uri>[];
    final previous = openExternalUrl;
    openExternalUrl = (uri) async {
      opened.add(uri);
      return true;
    };
    addTearDown(() => openExternalUrl = previous);

    final ws = createWorkspace();
    final cmd = ws.commands['help.about'];
    expect(cmd, isNotNull);
    expect(cmd!.menu, CommandMenu.file);
    await tester.pumpWidget(AreoleApp(workspace: ws));
    await tester.pump();

    final ctx = CommandContext(ws, tester.element(find.byType(Scaffold).first));
    unawaited(cmd.run(ctx));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('about-dialog')), findsOneWidget);
    expect(
      find.text('Version $kAreoleVersion (Build $kAreoleBuild)'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('about-privacy')));
    await tester.pump();
    expect(opened, [Uri.parse(AreoleLinks.privacy)]);

    // LicensePage lädt die Lizenzen mit Fortschrittsanzeige (kein Settle).
    await tester.tap(find.byKey(const Key('about-licenses')));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.byType(LicensePage), findsOneWidget);
  });
}
