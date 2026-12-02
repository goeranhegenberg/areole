// Vergleich mit Referenz 17: Zusammenfassungen, eigene Symbole, Kommentare,
// Verbindungen zu Zusammenfassung/Umrandung. Rendert die von der Referenz
// erzeugte `struktur_ref17.mmap` bei 200 % (hell und dunkel) nach
// `build/shots/struktur2/`. Das Referenzbild entsteht mit
// `tool/ref_render.ps1 -Zoom 2` aus derselben Datei.
//
//   flutter test test/shots/struktur2_shots_test.dart --dart-define=SHOTS=true

import 'dart:io';

import 'package:areole/document/map_document.dart';
import 'package:areole/features/review/review_actions.dart';
import 'package:areole/features/shell/workspace.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/main.dart';
import 'package:areole/render/map_image.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/shot_capture.dart';
import '../support/test_fonts.dart';

const _shots = bool.fromEnvironment('SHOTS');

void main() {
  setUpAll(loadAppFonts);

  testWidgets('Strukturtest bei 200 %', (tester) async {
    await tester.runAsync(() async {
      for (final (name, dark) in [
        ('struktur', false),
        ('struktur', true),
        ('klammern', false),
      ]) {
        final map = MmapReader.read(
          File('test/fixtures/struktur2/${name}_ref17.mmap').readAsBytesSync(),
        );
        final png = await renderMapPng(
          map,
          maxSize: const Size(4000, 4000),
          padding: 8,
          pixelRatio: name == 'klammern' ? 4 : 2,
          dark: dark,
        );
        final out = File(
          'build/shots/struktur2/areole_$name${dark ? '_dunkel' : ''}.png',
        );
        await out.parent.create(recursive: true);
        await out.writeAsBytes(png);
      }
    });
  }, skip: !_shots);

  for (final (name, size, dark) in [
    ('kommentare_hell', const Size(1440, 900), false),
    ('kommentare_dunkel', const Size(1440, 900), true),
    ('handy', const Size(390, 844), false),
  ]) {
    testWidgets('App: $name', (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final ws = createWorkspace()
        ..themeMode = dark ? ThemeMode.dark : ThemeMode.light;
      final map = MmapReader.read(
        File('test/fixtures/struktur2/struktur_ref17.mmap').readAsBytesSync(),
      );
      final doc = MapDocument(map: map, title: 'Strukturtest');
      doc.select(map.allTopics.firstWhere((t) => t.text == 'Kommentiert').id);
      ws.openDocument(doc);
      CommentAuthor.name.value = 'Göran';
      await tester.pumpWidget(shotApp(ws));
      await tester.pump(const Duration(milliseconds: 50));
      if (size.width > 600) ws.sidebarPanel = 'comments';
      await tester.pump(const Duration(milliseconds: 600));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pump();
      await captureApp(tester, 'struktur2/app_$name');
      expect(ws, isA<Workspace>());
    }, skip: !_shots);
  }
}
