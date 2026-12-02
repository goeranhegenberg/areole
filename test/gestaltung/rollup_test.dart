// Fortschritt pro Ast im klassischen Design: Schalter „Berechneten
// Fortschritt anzeigen" wirkt auch klassisch, aufgerollte Zweige der Referenz
// („Aufgabeninfo bis hierhin aufrollen") zeigen den berechneten Wert immer.
// Mit SHOTS=true Bilder nach build/shots/gestaltung_rollup_*.png.

import 'dart:io';

import 'package:areole/format/mmap/mmap_ids.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_template.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/layout/layout_engine.dart';
import 'package:areole/layout/text_measurer.dart';
import 'package:areole/canvas/map_design.dart';
import 'package:areole/model/mind_map.dart';
import 'package:areole/model/task_rollup.dart';
import 'package:areole/render/map_image.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/test_fonts.dart';

const _shots = bool.fromEnvironment('SHOTS');

Topic _t(String text, [int? p]) =>
    Topic(id: newMmapId(), text: text)..task.percentage = p;

MindMap packliste() {
  final m = MmapTemplate.newMap(rootText: 'Packliste');
  final kleidung = _t('Kleidung', 0)
    ..children.addAll([_t('Jacke', 100), _t('Mütze', 100), _t('Socken', 0)]);
  final kueche = _t('Küche', 0)
    ..children.addAll([_t('Kocher', 100), _t('Topf', 100)]);
  final zelt = _t('Zelt')
    ..task.rollup = true
    ..children.addAll([_t('Heringe', 100), _t('Plane', 0)]);
  m.root.children.addAll([kleidung, kueche, zelt]);
  return m;
}

void main() {
  setUpAll(loadAppFonts);

  test('Aufroll-Kennzeichen übersteht die .mmap-Runde wie die Referenz', () {
    final m = packliste();
    final zelt = m.root.children[2];
    applyTaskRollups(m);
    expect(zelt.task.percentage, 50);
    final xml = MmapWriter.writeDocumentXml(m);
    expect(xml, contains('TaskPercentageReadOnly="true"'));
    expect(xml, contains('DeadlineDateReadOnly="true"'));
    // Gantt-Kennung wie die Referenz (sonst gilt der Zweig dort nicht als
    // aufgerollt).
    expect(xml, contains(':Filtered="FALSE"'));
    final back = MmapReader.read(MmapWriter.write(m));
    expect(back.root.children[2].task.rollup, isTrue);
    expect(back.root.children[0].task.rollup, isFalse);
    // Ausschalten gibt die Felder wieder frei.
    back.root.children[2].task.rollup = false;
    final againBytes = MmapWriter.write(back);
    final again = MmapReader.read(againBytes);
    expect(again.root.children[2].task.rollup, isFalse);
    expect(MmapWriter.writeDocumentXml(again), isNot(contains('Filtered=')));
  });

  test('Angezeigter Fortschritt: Schalter und aufgerollte Zweige', () {
    final m = packliste();
    final r = TaskRollup.of(m);
    final kleidung = m.root.children[0], zelt = m.root.children[2];
    expect(r.displayed(kleidung, show: true), (67, true));
    expect(r.displayed(kleidung, show: false), (0, false));
    expect(r.displayed(zelt, show: false), (50, false));
  });

  test('Klassisch: Schalter legt Symbolplatz an Oberzweigen an', () {
    final m = packliste();
    final zelt = m.root.children[2];
    zelt.task.rollup = false;
    LayoutEngine engine() => LayoutEngine(measurer: PainterTextMeasurer())
      ..style = resolveDesign(m).layout;
    final on = engine().layout(m);
    expect(on.boxes[zelt.id]!.content.progressRect, isNotNull);
    final off = (engine()..showRollup = false).layout(m);
    expect(off.boxes[zelt.id]!.content.progressRect, isNull);
    zelt.task.rollup = true;
    final rolled = (engine()..showRollup = false).layout(m);
    expect(rolled.boxes[zelt.id]!.content.progressRect, isNotNull);
    expect(rolled.boxes[zelt.id]!.content.rollupRect, isNotNull);
  });

  testWidgets('Bild: klassische Packliste mit berechnetem Fortschritt',
      (tester) async {
    if (!_shots) return;
    await tester.runAsync(() async {
      final m = packliste();
      applyTaskRollups(m);
      for (final (name, dark) in [('hell', false), ('dunkel', true)]) {
        final png = await renderMapPng(m,
            maxSize: const Size(1400, 900), pixelRatio: 2, dark: dark);
        final f = File('build/shots/gestaltung_rollup_$name.png');
        await f.parent.create(recursive: true);
        await f.writeAsBytes(png);
      }
    });
  });
}
