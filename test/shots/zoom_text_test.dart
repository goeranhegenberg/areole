// Gezoomter Vergleich der Zweige (Text, Formen, Symbole) mit dem
// Referenzprogramm.
//
// 1. Schreibt Test-Maps mit allem, was ein Zweig zeigen kann (Fortschritt,
//    Priorität, Symbole, Notiz/Link/Anhang, Bild, Aufgabeninfo, Tags,
//    Zeichenformat, mehrzeiliger Text, eingeklappter Zweig, Hauptthema ohne
//    Text) nach build/shots/zoom_text/maps/.
// 2. Rendert diese Maps und alle `.mmap` aus `ZOOM_SRC` (Ordner mit KOPIEN
//    echter Packlisten) bei 200 % und 400 % nach
//    build/shots/zoom_text/areole_<TAG>/<name>@<zoom>.png und schreibt die
//    Zweig-Rechtecke (mm ab Mitte Hauptthema, wie `GetBoundingRect` der
//    Referenz) nach …/<name>.geo.txt.
//
// Gegenstücke: die COM-Skripte der Referenz unter tool/ (*_render.ps1 mit
// -Zoom 2 bzw. 4, *_geometry.ps1); Ausschnitte: python tool/zoom_vergleich.py.
//
//   flutter test test/shots/zoom_text_test.dart --dart-define=SHOTS=true
//     [--dart-define=ZOOM_SRC=<ordner>] [--dart-define=TAG=nachher]

import 'dart:io';
import 'dart:typed_data';

import 'package:areole/design/icons/stock_icons.dart';
import 'package:areole/features/files/bin_images.dart';
import 'package:areole/format/mmap/mmap_ids.dart';
import 'package:areole/format/mmap/mmap_package.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_template.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/layout/layout_config.dart';
import 'package:areole/model/mind_map.dart';
import 'package:areole/render/map_image.dart';
import 'package:areole/render/vector/scene_builder.dart' show layoutMap;
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../support/test_fonts.dart';

const _shots = bool.fromEnvironment('SHOTS');
const _src = String.fromEnvironment('ZOOM_SRC');
const _tag = String.fromEnvironment('TAG', defaultValue: 'vorher');

const _out = 'build/shots/zoom_text';

Topic _t(String text, [List<Topic>? children]) =>
    Topic(id: '', text: text, children: children);

/// Map mit allen Zweig-Elementen (Standard-Design der Referenz).
MindMap zoomTextAll() {
  final map = MmapTemplate.newMap(rootText: 'Zoom-Test Zweige');
  final pkg = map.package as MmapPackage;
  final png = File('assets/icon/areole_icon_256.png').readAsBytesSync();
  const note =
      '<html xmlns="http://www.w3.org/1999/xhtml"><p>Notiz am Zweig</p></html>';

  final marker = _t('Marker', [
    _t('Fortschritt 0 %')..task.percentage = 0,
    _t('Fortschritt 25 %')..task.percentage = 25,
    _t('Fortschritt 50 %')..task.percentage = 50,
    _t('Fortschritt 75 %')..task.percentage = 75,
    _t('Erledigt')..task.percentage = 100,
    _t('Priorität 1')..task.priority = 1,
    _t('Priorität 2 + 50 %')
      ..task.priority = 2
      ..task.percentage = 50,
    _t('Flagge + Smiley')
      ..icons = [StockIcons.flagRed, StockIcons.smileyHappy],
  ])..task.percentage = 0;

  final inhalte = _t('Inhalte', [
    _t('Mit Notiz')..notesXhtml = note,
    _t('Mit Link')..hyperlink = Hyperlink(url: 'https://intsode.com'),
    _t('Mit Anhang')
      ..attachments = [
        Attachment(name: 'liste.png', binId: pkg.addBin(png)),
      ],
    _t('Notiz, Link, Anhang')
      ..notesXhtml = note
      ..hyperlink = Hyperlink(url: 'https://intsode.com')
      ..attachments = [
        Attachment(name: 'liste2.png', binId: pkg.addBin(png)),
      ],
    _t('Bild am Zweig')
      ..image = TopicImage(binId: pkg.addBin(png), width: 12, height: 12),
  ]);

  final aufgaben = _t('Aufgaben', [
    _t('Termin überfällig')
      ..task.startDate = DateTime(2026, 3, 2, 8)
      ..task.dueDate = DateTime(2026, 3, 6, 17)
      ..task.durationMinutes = 5 * 8 * 60
      ..task.percentage = 0,
    _t('Termin später')
      ..task.startDate = DateTime(2027, 3, 1, 8)
      ..task.dueDate = DateTime(2027, 3, 5, 17)
      ..task.durationMinutes = 5 * 8 * 60
      ..task.resources = ['Göran', 'Jaspal'],
    _t('Nur fällig')..task.dueDate = DateTime(2027, 6, 1, 17),
  ]);

  final text = _t('Text', [
    _t('Fett kursiv und Übergröße')
      ..fontRanges = [
        FontRange(from: 0, to: 3, font: FontSpec(bold: true)),
        FontRange(
            from: 5, to: 10, font: FontSpec(italic: true, color: 0xffc00000)),
        FontRange(from: 16, to: 24, font: FontSpec(size: 14, underline: true)),
      ],
    _t('Erste Zeile\nzweite Zeile'),
    _t('Ein sehr langer Zweigtext, der in der Referenz bei der automatischen '
        'Breite umbricht und mehrere Zeilen braucht'),
    _t('Mit Tags')..tags = ['Göran', 'Küche'],
    _t('Unterzweig', [
      _t('Linie Ebene 3'),
      _t('Linie mit Füllung')..fillColor = 0xffedf6f0,
      _t('Ebene 3 Haken')..task.percentage = 100,
    ]),
  ]);

  final eingeklappt = _t('Eingeklappt', [
    _t('Zugeklappt', [
      for (var i = 1; i <= 5; i++) _t('Kind $i'),
    ])..collapsed = true,
    _t('Offen', [_t('Kind A'), _t('Kind B')]),
  ]);

  final callout = _t('Anmerkung');
  final kurz = _t('Kurz')..callouts = [callout];

  map.root.children
    ..clear()
    ..addAll([marker, inhalte, aufgaben, text, eingeklappt, kurz]);
  // Datei-IDs für alle neuen Zweige.
  void ids(Topic t) {
    if (t.id.isEmpty) t.id = newMmapId();
    t.children.forEach(ids);
    t.callouts.forEach(ids);
  }

  ids(map.root);
  return map;
}

/// Termine rund um heute (überfällig, heute fällig, morgen) und linke Seite
/// mit Notiz/Link/Anhang, Symbolen, Aufgabeninfo und Tags.
MindMap zoomTextDates(DateTime now) {
  final map = MmapTemplate.newMap(rootText: 'Termine');
  final pkg = map.package as MmapPackage;
  final png = File('assets/icon/areole_icon_256.png').readAsBytesSync();
  final today = DateTime(now.year, now.month, now.day);
  DateTime day(int d, int h) => today.add(Duration(days: d, hours: h));
  const note =
      '<html xmlns="http://www.w3.org/1999/xhtml"><p>Notiz am Zweig</p></html>';
  final rechts = _t('Termine rechts', [
    _t('Gestern fällig')
      ..task.dueDate = day(-1, 17)
      ..task.percentage = 0,
    _t('Heute 8 Uhr fällig')
      ..task.dueDate = day(0, 8)
      ..task.percentage = 0,
    _t('Heute 23 Uhr fällig')..task.dueDate = day(0, 23),
    _t('Morgen fällig')..task.dueDate = day(1, 17),
    _t('Vorige Woche, halb')
      ..task.startDate = day(-9, 8)
      ..task.dueDate = day(-7, 17)
      ..task.durationMinutes = 3 * 8 * 60
      ..task.percentage = 50,
    _t('Vorige Woche, erledigt')
      ..task.dueDate = day(-7, 17)
      ..task.percentage = 100,
    _t('Nur Start')..task.startDate = day(3, 8),
    _t('Gestern ohne Fortschritt')..task.dueDate = day(-1, 17),
    _t('Vorige Woche ohne Fortschritt')
      ..task.startDate = day(-9, 8)
      ..task.dueDate = day(-7, 17)
      ..task.durationMinutes = 3 * 8 * 60,
    _t('Überfällig mit Priorität')
      ..task.dueDate = day(-2, 17)
      ..task.priority = 1,
  ]);
  final links = _t('Links', [
    _t('Notiz, Link, Anhang')
      ..notesXhtml = note
      ..hyperlink = Hyperlink(url: 'https://intsode.com')
      ..attachments = [Attachment(name: 'a.png', binId: pkg.addBin(png))],
    _t('Haken und Tags')
      ..task.percentage = 100
      ..tags = ['Küche'],
    _t('Priorität und Termin')
      ..task.priority = 3
      ..task.startDate = DateTime(2027, 3, 1, 8)
      ..task.dueDate = DateTime(2027, 3, 3, 17)
      ..task.durationMinutes = 3 * 8 * 60,
  ])..offsetX = -30;
  map.root.children
    ..clear()
    ..addAll([rechts..offsetX = 30, links]);
  void ids(Topic t) {
    if (t.id.isEmpty) t.id = newMmapId();
    t.children.forEach(ids);
  }

  ids(map.root);
  return map;
}

/// Fälligkeiten als Hauptzweige und darunter (wann warnt die Referenz?).
MindMap zoomTextDueLevels(DateTime now) {
  final map = MmapTemplate.newMap(rootText: 'Fällig Ebenen');
  final today = DateTime(now.year, now.month, now.day);
  DateTime day(int d, int h) => today.add(Duration(days: d, hours: h));
  Topic due(String s, int d, int h, {int? startDay}) {
    final t = _t(s)..task.dueDate = day(d, h);
    if (startDay != null) t.task.startDate = day(startDay, 0);
    return t;
  }

  map.root.children
    ..clear()
    ..addAll([
      due('H gestern', -1, 17),
      due('H heute 8', 0, 8),
      due('H heute 8 mit Start', 0, 8, startDay: -2),
      due('H gestern mit Start', -1, 17, startDay: -3),
      _t('Unterebene', [
        due('U heute 8 mit Start', 0, 8, startDay: -2),
        due('U gestern mit Start', -1, 17, startDay: -3),
      ]),
    ]);
  void ids(Topic t) {
    if (t.id.isEmpty) t.id = newMmapId();
    t.children.forEach(ids);
  }

  ids(map.root);
  return map;
}

/// Lange Texte verschiedener Länge (automatische Breite, Umbruch).
MindMap zoomTextWrap() {
  final map = MmapTemplate.newMap(rootText: 'Umbruch');
  const base = 'Ein langer Zweigtext mit vielen Wörtern, damit er umbricht und '
      'man die Breite der Form sehen kann, auch bei sehr langen Texten wie '
      'diesem hier';
  final words = base.split(' ');
  String take(int n) => words.take(n).join(' ');
  map.root.children
    ..clear()
    ..addAll([
      _t('Unterzweige', [
        for (final n in [8, 10, 12, 15, 20, 26]) _t(take(n)),
      ])..offsetX = 30,
      _t(take(12))..offsetX = -30,
      _t(take(20))..offsetX = -30,
    ]);
  void ids(Topic t) {
    if (t.id.isEmpty) t.id = newMmapId();
    t.children.forEach(ids);
  }

  ids(map.root);
  return map;
}

/// Kalibrier-Map: viele Blätter je Ebene mit und ohne Symbol.
MindMap zoomTextCalibration() {
  final map = MmapTemplate.newMap(rootText: 'Kalibrierung Breiten');
  const words = [
    'Zahnbürste', 'Wanderschuhe', 'Ladegerät für Handy', 'Iso-Matte',
    'Schlafsack (warm)', 'Taschenlampe', 'WWW', 'iiii', 'Mütze', 'Pflaster',
    'Kopfkissen', 'Regenjacke + Hose', 'Tee', 'Quittungen 2025',
  ];
  Topic leaf(String s, bool icon) {
    final t = _t(s);
    if (icon) t.task.percentage = 0;
    return t;
  }

  Topic main(String name, bool icon, int shift) => _t(name, [
        for (var i = 0; i < 7; i++) leaf(words[(i + shift) % words.length], icon),
        _t(icon ? 'Tief mit Symbol' : 'Tief', [
          for (var i = 0; i < 7; i++)
            leaf(words[(i + shift + 7) % words.length], icon),
        ]),
      ]);
  map.root.children
    ..clear()
    ..addAll([
      main('Ohne Symbol', false, 0)..offsetX = 30,
      main('Mit Symbol', true, 3)..offsetX = 30,
      main('Lang ohne Symbol, Hauptzweig', false, 5)..offsetX = -30,
      main('Kurz', true, 9)
        ..offsetX = -30
        ..task.percentage = 0,
    ]);
  void ids(Topic t) {
    if (t.id.isEmpty) t.id = newMmapId();
    t.children.forEach(ids);
  }

  ids(map.root);
  return map;
}

/// Hauptthema ohne Text (die Referenz zeigt „Hauptthema“).
MindMap zoomTextEmptyRoot() {
  final map = MmapTemplate.newMap(rootText: '');
  map.root.text = '';
  map.root.children
    ..clear()
    ..add(Topic(id: newMmapId(), text: 'Hauptzweig'));
  return map;
}

String _f(double v) => v.toStringAsFixed(2).padLeft(8);

/// Rechtecke aller Zweige in mm ab Mitte Hauptthema (wie die Referenz).
String geometry(MindMap map) {
  final layout = layoutMap(map);
  final mm = const LayoutConfig().mmToPx;
  final rootBox = layout.boxes[map.root.id]!;
  final root = rootBox.shapeRect.center;
  // Füllfarbe des Hauptthemas: daran findet tool/zoom_vergleich.py die
  // Mitte des Hauptthemas in beiden Bildern.
  final fill = rootBox.style?.fill ?? 0xfff4f4f4;
  final b = StringBuffer('#rootfill ${fill.toRadixString(16)}\n');
  void walk(Topic t, int level) {
    final box = layout.boxes[t.id];
    if (box != null) {
      final r = box.shapeRect.shift(-root);
      b.writeln('${'  ' * level}${t.text.replaceAll('\n', ' ').padRight(40)} '
          '${_f(r.top / mm)} ${_f(r.left / mm)} ${_f(r.width / mm)} '
          '${_f(r.height / mm)}');
    }
    for (final c in t.callouts) {
      walk(c, level + 1);
    }
    if (!t.collapsed) {
      for (final c in t.children) {
        walk(c, level + 1);
      }
    }
  }

  walk(map.root, 0);
  return b.toString();
}

/// Je Zweig: Schriftgröße (px), Textbreite ohne Rundung, Textfeld- und
/// Formbreite (px) – Grundlage für den Breitenabgleich mit der Referenz.
String textWidths(MindMap map) {
  final layout = layoutMap(map);
  final b = StringBuffer();
  for (final box in layout.boxes.values) {
    final c = box.content;
    final tp = TextPainter(
      text: TextSpan(
          text: box.topic.text,
          style: c.textStyle.toTextStyle(const Color(0xff000000))),
      textDirection: TextDirection.ltr,
    )..layout();
    b.writeln('${box.topic.text.replaceAll('\n', ' ')}\t'
        '${c.textStyle.fontSize.toStringAsFixed(2)}\t'
        '${tp.width.toStringAsFixed(3)}\t${c.textRect.width.toStringAsFixed(3)}\t'
        '${box.shapeRect.width.toStringAsFixed(3)}\t'
        '${box.topic.text.length}\t${box.level}\t${box.kind.name}\t'
        '${box.topic.children.length}\t'
        '${(c.progressRect != null ? 1 : 0) + (c.priorityRect != null ? 1 : 0) + c.iconRects.length}\t'
        '${c.indicatorRects.length}\t${box.shape.name}\t'
        '${box.topic.text.contains('\n') || c.textRect.height > c.textStyle.fontSize * 1.6 ? 1 : 0}');
    tp.dispose();
  }
  return b.toString();
}

void main() {
  setUpAll(loadAppFonts);

  testWidgets('Zweige gezoomt rendern', (tester) async {
    await tester.runAsync(() async {
      final maps = Directory('$_out/maps')..createSync(recursive: true);
      File('${maps.path}/zt_alles.mmap')
          .writeAsBytesSync(MmapWriter.write(zoomTextAll()));
      File('${maps.path}/zt_leer.mmap')
          .writeAsBytesSync(MmapWriter.write(zoomTextEmptyRoot()));
      File('${maps.path}/zt_umbruch.mmap')
          .writeAsBytesSync(MmapWriter.write(zoomTextWrap()));
      File('${maps.path}/zt_kalib.mmap')
          .writeAsBytesSync(MmapWriter.write(zoomTextCalibration()));
      // Termine relativ zu heute: nur neu schreiben, wenn es die Datei noch
      // nicht gibt (Referenz-Render und Areole sehen dieselben Daten).
      final levels = File('${maps.path}/zt_faellig.mmap');
      if (!levels.existsSync()) {
        levels.writeAsBytesSync(
            MmapWriter.write(zoomTextDueLevels(DateTime.now())));
      }
      final dates = File('${maps.path}/zt_termine.mmap');
      if (!dates.existsSync()) {
        dates.writeAsBytesSync(MmapWriter.write(zoomTextDates(DateTime.now())));
      }

      final files = <String, Uint8List>{};
      for (final dir in [maps.path, if (_src.isNotEmpty) _src]) {
        for (final f in Directory(dir).listSync().whereType<File>()) {
          if (f.path.toLowerCase().endsWith('.mmap')) {
            files[p.basenameWithoutExtension(f.path)] = f.readAsBytesSync();
          }
        }
      }
      final out = Directory('$_out/areole_$_tag')..createSync(recursive: true);
      for (final e in files.entries) {
        final map = MmapReader.read(e.value);
        await BinImageCache.preload(map);
        File('${out.path}/${e.key}.geo.txt').writeAsStringSync(geometry(map));
        File('${out.path}/${e.key}.text.txt')
            .writeAsStringSync(textWidths(map));
        for (final zoom in [2.0, 4.0]) {
          final png = await renderMapPng(
            map,
            maxSize: const Size(6000, 6000),
            padding: 8,
            pixelRatio: zoom,
            imageResolver: binImageResolver(() => map, () {}),
          );
          File('${out.path}/${e.key}@${zoom.round()}.png').writeAsBytesSync(png);
        }
      }
    });
  }, skip: !_shots, timeout: const Timeout(Duration(minutes: 10)));
}
