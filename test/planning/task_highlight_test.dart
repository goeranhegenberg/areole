// Aufgaben-Hervorhebung wie die Referenz 17 (Fehler: erledigte Zweige wurden
// in Areole nicht grün, auf 0 % zurückgesetzte blieben grün).
//
// Fixture `hervorhebung_ref17.mmap`: synthetische Packliste, per COM in der
// Referenz angelegt (neue Map → `HighlightRollupOnly="0"`, die Referenz hat
// die Grün-/Rosa-Füllungen selbst gespeichert); danach wie in einer echten
// Packliste eine veraltete Grün-Füllung an „Duschgel" (0 %) ergänzt.
// Regeln: lib/model/task_highlight.dart (per COM gemessen).
//
// Mit AREOLE_HIGHLIGHT_CHECK_DIR schreibt der letzte Test Dateien für die
// COM-Gegenprobe (tool/ref_highlight_check.ps1).

import 'dart:io';
import 'dart:typed_data';

import 'package:areole/canvas/canvas_controller.dart';
import 'package:areole/canvas/topic_look.dart';
import 'package:areole/design/areole_theme.dart';
import 'package:areole/document/map_document.dart';
import 'package:areole/features/format/format_ops.dart';
import 'package:areole/features/planning/highlight_actions.dart';
import 'package:areole/format/areole/areole_format.dart';
import 'package:areole/format/mmap/mmap_planning.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_template.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/layout/map_layout.dart';
import 'package:areole/layout/task_card.dart';
import 'package:areole/model/mind_map.dart';
import 'package:areole/model/task_highlight.dart';
import 'package:areole/render/map_image.dart';
import 'package:areole/render/vector/scene_builder.dart';
import 'package:areole/render/vector/svg_writer.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import '../support/test_fonts.dart';

const _fixture = 'test/planning/fixtures/hervorhebung_ref17.mmap';
const _green = TaskHighlightColors.defaultCompleted;
const _pink = TaskHighlightColors.defaultPastDue;

/// Standardfüllung der Unterzweige im Standard-Design der Referenz.
const _subFill = 0xffedf6f0;

MindMap _read() => MmapReader.read(File(_fixture).readAsBytesSync());

Topic _t(MindMap m, String text) => m.allTopics.firstWhere((t) => t.text == text);

/// Gezeichnete Füllung (klassisch) und Box eines Zweigs.
(int?, TopicBox) _fill(MapCanvasController c, String text) {
  final t = _t(c.document.map, text);
  final b = c.layout[t.id]!;
  return (classicLook(b, b.style!).fill?.toARGB32(), b);
}

void main() {
  setUpAll(loadAppFonts);

  group('Regeln (per COM gemessen)', () {
    // Gemessen am Do 19.11.2026 abends: höchster Fortschritt, der noch als
    // gefährdet gilt (-1 = nie), je Start/Fällig.
    final now = DateTime(2026, 11, 19, 18, 30);
    DateTime d(int day) => DateTime(2026, 11, day);
    final grid = <(int, int, int)>[
      (18, 19, -1), (18, 27, -1), //
      (17, 19, 33), (17, 20, 25), (17, 23, 20), (17, 25, 14), (17, 27, 11),
      (16, 19, 50), (16, 20, 40), (16, 23, 33), (16, 25, 25), (16, 27, 20),
      (13, 19, 60), (13, 20, 50), (13, 23, 42), (13, 25, 33), (13, 27, 27),
      (12, 19, 66), (12, 20, 57), (12, 23, 50), (12, 25, 40), (12, 27, 33),
      (9, 19, 77), (9, 20, 70), (9, 23, 63), (9, 25, 53), (9, 27, 46),
    ];

    test('gefährdet: Fortschritt ≤ vergangene / alle Werktage', () {
      for (final (s, due, max) in grid) {
        var got = -1;
        for (var p = 0; p < 100; p++) {
          final k = taskHighlightKind(
            TaskInfo(startDate: d(s), dueDate: d(due), percentage: p),
            now,
          );
          if (k == TaskHighlightKind.atRisk) got = p;
        }
        expect(got, max, reason: 'Start $s., fällig $due.');
      }
    });

    test('überfällig, erledigt, ohne Start nie gefährdet', () {
      TaskHighlightKind? k(TaskInfo t) => taskHighlightKind(t, now);
      expect(k(TaskInfo(percentage: 100)), TaskHighlightKind.completed);
      // Erledigt schlägt überfällig.
      expect(k(TaskInfo(percentage: 100, dueDate: d(17))),
          TaskHighlightKind.completed);
      expect(k(TaskInfo(percentage: 50, dueDate: d(17))),
          TaskHighlightKind.pastDue);
      // Ohne Fortschritt zählt 0 % (Referenz: Teil 4 im Aufroll-Beispiel).
      expect(k(TaskInfo(dueDate: d(18))), TaskHighlightKind.pastDue);
      // Heute fällig ist nicht überfällig, ohne Start nicht gefährdet.
      expect(k(TaskInfo(percentage: 0, dueDate: DateTime(2026, 11, 19, 8))),
          isNull);
      expect(k(TaskInfo(percentage: 0, startDate: d(16))), isNull);
      expect(k(TaskInfo()), isNull);
    });
  });

  group('Datei und Schalter', () {
    test('liest Schalter und Farben wie die Referenz', () {
      final m = _read();
      expect(m.taskHighlights, isTrue);
      expect(m.taskHighlightColors, TaskHighlightColors.standard);
      // Ohne Schalter bzw. mit „1": nur aufgerollte Zweige.
      final aufrollen = MmapReader.read(
          File('test/planning/fixtures/aufrollen_ref17.mmap').readAsBytesSync());
      expect(aufrollen.taskHighlights, isTrue);
      // Schalter „Nur aufgerollte Zweige" an (HighlightRollupOnly="1").
      final ohne = MmapReader.read(MmapWriter.write(_read()..taskHighlights = false));
      expect(ohne.taskHighlights, isFalse);
    });

    test('Farben im Windows-Format (0x00BBGGRR, dezimal)', () {
      expect(argbFromColorRef('255'), 0xffff0000);
      expect(argbFromColorRef('4278190335'), 0xffff0000);
      expect(argbFromColorRef('-16776961'), 0xffff0000);
      // Hex/„#…" liest die Referenz als Schwarz.
      expect(argbFromColorRef('ff0000ff'), 0xff000000);
      expect(colorRefFromArgb(0xffabe595), '${0x95e5ab}');
      expect(argbFromColorRef(colorRefFromArgb(0xff123456)), 0xff123456);
    });

    test('Schalter und Farben überstehen .mmap und .areole', () {
      final m = _read()
        ..taskHighlights = false
        ..taskHighlightColors = const TaskHighlightColors(
          pastDue: null,
          completed: 0xff99ccff,
        );
      final bytes = MmapWriter.write(m);
      final xml = MmapWriter.writeDocumentXml(m);
      expect(xml, contains('HighlightRollupOnly="1"'));
      expect(xml, contains('PtmHasPastDueFillColor="0"'));
      expect(xml, contains('PtmHasCompletedFillColor="1"'));
      expect(xml, contains('PtmCompletedFillColor="${0xffcc99}"'));
      expect(xml, isNot(contains('PtmHasAtRiskFillColor')));
      final back = MmapReader.read(bytes);
      expect(back.taskHighlights, isFalse);
      expect(back.taskHighlightColors, m.taskHighlightColors);
      const areole = AreoleFormat();
      final viaAreole = areole.read(areole.write(m));
      expect(viaAreole.taskHighlightColors, m.taskHighlightColors);
      expect(viaAreole.taskHighlights, isFalse);
      // Zurück auf Standard: Attribute verschwinden wieder.
      back
        ..taskHighlights = true
        ..taskHighlightColors = TaskHighlightColors.standard;
      final xml2 = MmapWriter.writeDocumentXml(back);
      expect(xml2, contains('HighlightRollupOnly="0"'));
      expect(xml2, isNot(contains('PtmHas')));
    });

    test('neue Maps: alle Zweige, der Writer schreibt den Schalter', () {
      final m = MmapTemplate.newMap();
      expect(m.taskHighlights, isTrue);
      expect(MapDocument.blank().map.taskHighlights, isTrue);
      final xml = MmapWriter.writeDocumentXml(m);
      expect(xml, contains('HighlightRollupOnly="0"'));
      expect(MmapReader.read(MmapWriter.write(m)).taskHighlights, isTrue);
    });

    test('Areole schreibt die Hervorhebung nicht als Füllfarbe', () {
      final doc = MapDocument(map: _read(), title: 'p');
      _t(doc.map, 'Hut').task.percentage = 100;
      final back = MmapReader.read(MmapWriter.write(doc.map));
      expect(_t(back, 'Hut').fillColor, isNull);
    });
  });

  group('Darstellung', () {
    test('100 % grün, 0 % automatisch, alte Grün-Füllung ausgeblendet', () {
      final c = MapCanvasController(document: MapDocument(map: _read(), title: 'p'));
      expect(_fill(c, 'Socken').$1, _green);
      expect(_fill(c, 'Hut').$1, _subFill);
      expect(_fill(c, 'T-Shirts').$1, _subFill);
      // Duschgel: 0 % mit gespeichertem Grün (wie Görans Packliste).
      expect(_t(c.document.map, 'Duschgel').fillColor, _green);
      expect(_fill(c, 'Duschgel').$1, _subFill);
      // Eigene Farbe ohne Zustand bleibt.
      expect(_fill(c, 'Ausweis').$1, 0xffff9999);
      // Überfällig rosa mit rotem Warnsymbol.
      final (visum, vb) = _fill(c, 'Visum');
      expect(visum, _pink);
      expect(vb.content.alert, TaskAlert.overdue);
      expect(vb.content.overdueRect, isNotNull);
      // Erledigt: kein Warnsymbol.
      expect(_fill(c, 'Socken').$2.content.overdueRect, isNull);
      // Linien-Form (Unterzweig 3. Ebene): grüne Fläche hinter dem Text.
      final (huelle, hb) = _fill(c, 'Hülle');
      expect(hb.style!.isLine, isTrue);
      expect(hb.style!.explicitFill, isTrue);
      expect(huelle, _green);
    });

    test('100 % ↔ 0 % sofort, eigene Füllfarbe kommt zurück', () {
      final doc = MapDocument(map: _read(), title: 'p');
      final c = MapCanvasController(document: doc);
      final hut = _t(doc.map, 'Hut');
      final ausweis = _t(doc.map, 'Ausweis');
      doc.select(hut.id);
      doc.mutate('Fortschritt', () => hut.task.percentage = 100);
      expect(_fill(c, 'Hut').$1, _green);
      doc.mutate('Fortschritt', () => hut.task.percentage = 0);
      expect(_fill(c, 'Hut').$1, _subFill);
      // Socken (gespeichertes Grün der Referenz) zurück auf 0 %.
      doc.mutate('Fortschritt', () => _t(doc.map, 'Socken').task.percentage = 0);
      expect(_fill(c, 'Socken').$1, _subFill);
      // Eigene Farbe: grün solange erledigt, danach wieder die eigene.
      doc.mutate('Fortschritt', () => ausweis.task.percentage = 100);
      expect(_fill(c, 'Ausweis').$1, _green);
      expect(ausweis.fillColor, 0xffff9999);
      doc.mutate('Fortschritt', () => ausweis.task.percentage = 0);
      expect(_fill(c, 'Ausweis').$1, 0xffff9999);
      doc.undo();
      expect(_fill(c, 'Ausweis').$1, _green);
    });

    test('Schalter aus: nur gespeicherte Füllungen wie in der Referenz', () {
      final doc = MapDocument(map: _read(), title: 'p');
      final c = MapCanvasController(document: doc);
      setTaskHighlights(doc, all: false);
      expect(doc.map.taskHighlights, isFalse);
      // Die Referenz rechnet dann nicht: gespeichertes Grün bleibt sichtbar,
      // neu erledigte Zweige werden nicht grün, kein Warnsymbol.
      expect(_fill(c, 'Duschgel').$1, _green);
      doc.mutate('Fortschritt', () => _t(doc.map, 'Hut').task.percentage = 100);
      expect(_fill(c, 'Hut').$1, _subFill);
      expect(_fill(c, 'Visum').$2.content.overdueRect, isNull);
      doc.undo();
      doc.undo();
      expect(doc.map.taskHighlights, isTrue);
    });

    test('nur aufgerollte Zweige: Hervorhebung nur im Aufroll-Zweig', () {
      final m = MmapReader.read(
          File('test/planning/fixtures/aufrollen_ref17.mmap').readAsBytesSync())
        ..taskHighlights = false;
      final h = TaskHighlighter.of(m, now: DateTime(2026, 11, 19))!;
      // Referenz (COM, HighlightRollupOnly fehlt): Projekt/Teil 1 rosa,
      // Teil 2 grün, Aufgabe A außerhalb nichts.
      expect(h.highlightOf(_t(m, 'Projekt'))?.fill, _pink);
      expect(h.highlightOf(_t(m, 'Teil 1'))?.fill, _pink);
      expect(h.highlightOf(_t(m, 'Teil 2'))?.fill, _green);
      expect(h.highlightOf(_t(m, 'Aufgabe A')), isNull);
      // Ohne Aufroll-Zweige gibt es nichts hervorzuheben.
      expect(TaskHighlighter.of(_read()..taskHighlights = false), isNull);
    });

    test('abgeschaltete Farbe: automatische Füllung, kein Warnsymbol', () {
      final doc = MapDocument(map: _read(), title: 'p');
      final c = MapCanvasController(document: doc);
      setTaskHighlights(doc,
          all: true,
          colors: const TaskHighlightColors(pastDue: null, completed: 0xff99ccff));
      expect(_fill(c, 'Socken').$1, 0xff99ccff);
      final (visum, vb) = _fill(c, 'Visum');
      expect(visum, _subFill);
      expect(vb.content.overdueRect, isNull);
      // Nach dem Farbwechsel ist das alte Grün (Duschgel, 0 %) eine eigene
      // Farbe wie jede andere (Referenz per COM: areole_farben.mmap).
      expect(_fill(c, 'Duschgel').$1, _green);
    });

    test('Smart Fill geht weiter vor', () {
      final m = _read();
      final socken = _t(m, 'Socken')
        ..smartFill = [SmartFillRule.parse('[Anzahl]>1', 0xff0000ff)!]
        ..properties = [CustomProperty(name: 'Anzahl', value: '3', type: 'number')];
      final c = MapCanvasController(document: MapDocument(map: m, title: 'p'));
      expect(smartFillColor(socken), 0xff0000ff);
      expect(_fill(c, 'Socken').$1, 0xff0000ff);
    });
  });

  group('Bereinigen', () {
    test('Füllfarbe zurücksetzen wirkt auf die ganze Mehrfachauswahl', () {
      final doc = MapDocument(map: _read(), title: 'p');
      final greens = storedHighlightFills(doc.map);
      expect(greens.map((t) => t.text), unorderedEquals([
        'Socken', 'Zahnbürste', 'Duschgel', 'Handtuch', 'Hülle', //
        'Reisepass', 'Visum',
      ]));
      doc.setSelection(greens.map((t) => t.id));
      setFillColor(doc, null);
      expect(greens.every((t) => t.fillColor == null), isTrue);
      expect(_t(doc.map, 'Ausweis').fillColor, 0xffff9999);
      doc.undo();
      expect(_t(doc.map, 'Duschgel').fillColor, _green);
    });

    test('„Gespeicherte Hervorhebungsfarben entfernen": ein Undo-Schritt', () {
      final doc = MapDocument(map: _read(), title: 'p');
      final c = MapCanvasController(document: doc);
      expect(clearStoredHighlightFills(doc), 7);
      expect(storedHighlightFills(doc.map), isEmpty);
      // Sichtbar bleibt alles gleich (die Hervorhebung ist abgeleitet) …
      expect(_fill(c, 'Socken').$1, _green);
      expect(_fill(c, 'Ausweis').$1, 0xffff9999);
      // … aber die Datei trägt keine alten Farben mehr.
      final xml = MmapWriter.writeDocumentXml(doc.map);
      expect(xml, isNot(contains('FillColor="ffabe595"')));
      expect(xml, isNot(contains('FillColor="ffffcccc"')));
      doc.undo();
      expect(storedHighlightFills(doc.map), hasLength(7));
    });
  });

  group('Exporte', () {
    int greenPixels(Uint8List png) {
      final im = img.decodePng(png)!;
      var n = 0;
      for (final p in im) {
        if (p.r == 0xab && p.g == 0xe5 && p.b == 0x95) n++;
      }
      return n;
    }

    testWidgets('PNG, SVG und Szene zeigen die Hervorhebung', (tester) async {
      final m = _read();
      for (final t in m.allTopics) {
        if (storedHighlightFills(m).contains(t)) t.fillColor = null;
      }
      // Ohne gespeicherte Farben: die Hervorhebung kommt nur aus der Ableitung.
      final scene = SceneBuilder(palette: AreolePalette.light)
          .build(layoutMap(m), m);
      final svg = SvgWriter.write(scene);
      expect('#abe595'.allMatches(svg.toLowerCase()).length, greaterThanOrEqualTo(5));
      expect(svg.toLowerCase(), contains('#ffcccc'));
      final png = await tester.runAsync(() => renderMapPng(m,
          maxSize: const Size(2000, 2000), maxScale: 1));
      final before = greenPixels(png!);
      expect(before, greaterThan(500));
      _t(m, 'Hut').task.percentage = 100;
      final png2 = await tester.runAsync(() => renderMapPng(m,
          maxSize: const Size(2000, 2000), maxScale: 1));
      expect(greenPixels(png2!), greaterThan(before + 200));
    });
  });

  test('Dateien für die COM-Gegenprobe', () {
    final dir = Platform.environment['AREOLE_HIGHLIGHT_CHECK_DIR'];
    if (dir == null) return;
    Directory(dir).createSync(recursive: true);
    // Runde zurück: von der Referenz gespeicherte Kopien (zweiter Lauf nach
    // tool/ref_highlight_check.ps1) tragen dieselben Einstellungen.
    final refFarben = File('$dir/ref_areole_farben.mmap');
    if (refFarben.existsSync()) {
      final m = MmapReader.read(refFarben.readAsBytesSync());
      expect(m.taskHighlightColors,
          const TaskHighlightColors(pastDue: null, completed: 0xff99ccff));
      expect(m.taskHighlights, isTrue);
      final aus = MmapReader.read(
          File('$dir/ref_areole_aus.mmap').readAsBytesSync());
      expect(aus.taskHighlights, isFalse);
      final um = MmapReader.read(
          File('$dir/ref_areole_umgeschaltet.mmap').readAsBytesSync());
      // Die Referenz hat das Grün selbst gespeichert, Areole zeigt dasselbe.
      expect(_t(um, 'Hut').fillColor, _green);
      expect(_t(um, 'Socken').fillColor, isNull);
      return;
    }
    void save(String name, MindMap m) =>
        File('$dir/$name').writeAsBytesSync(MmapWriter.write(m));
    // 1. Neue Map aus Areole: ein erledigter Zweig ohne Füllfarbe.
    final neu = MmapTemplate.newMap(rootText: 'Neu');
    neu.root.children.add(Topic(id: 'n1', text: 'Erledigt')
      ..task = TaskInfo(percentage: 100));
    save('areole_neu.mmap', neu);
    // 2. Packliste: Hut erledigt, Socken zurück auf 0 % (gespeichertes Grün).
    final p = _read();
    _t(p, 'Hut').task.percentage = 100;
    _t(p, 'Socken').task.percentage = 0;
    save('areole_umgeschaltet.mmap', p);
    // 3. Eigene Farben, überfällig aus.
    save('areole_farben.mmap', _read()
      ..taskHighlightColors =
          const TaskHighlightColors(pastDue: null, completed: 0xff99ccff));
    // 4. Nur aufgerollte Zweige, gespeicherte Farben entfernt.
    final aus = MapDocument(map: _read(), title: 'p');
    clearStoredHighlightFills(aus);
    save('areole_aus.mmap', aus.map..taskHighlights = false);
  });
}
