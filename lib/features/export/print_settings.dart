// Seiteneinrichtung für PDF-Export und Drucken.
//
// Vorbelegung aus den .mmap-Druckoptionen der Datei
// (`ap:PrintingOptions` in `ap:DocumentGroup`): Ausrichtung, Ränder,
// Seitenzahl waagerecht/senkrecht, Kopf-/Fußzeile mit Platzhaltern wie
// `&{MAP_NAME} - &{MODIFICATION_DATE} - &{AUTHOR_NAME}`.

import 'dart:math' as math;
import 'dart:ui' show Rect;

import 'package:xml/xml.dart';

import '../../format/mmap/format_ids.dart';
import '../../model/mind_map.dart';
import '../../render/vector/print_colors.dart';
import '../../render/vector/vector_scene.dart';
import 'outline_model.dart' show formatDate;

enum PaperSize {
  a4('A4', 210, 297),
  a3('A3', 297, 420),
  a5('A5', 148, 210),
  letter('Letter', 215.9, 279.4);

  const PaperSize(this.label, this.widthMm, this.heightMm);
  final String label;
  final double widthMm;
  final double heightMm;
}

enum PageOrientation {
  auto('Automatisch'),
  portrait('Hochformat'),
  landscape('Querformat');

  const PageOrientation(this.label);
  final String label;
}

enum TextAlign3 { left, center, right }

class PrintSettings {
  PrintSettings({
    this.paper = PaperSize.a4,
    this.orientation = PageOrientation.auto,
    this.marginMm = 10,
    this.pagesWide = 1,
    this.pagesTall = 1,
    this.printBackground = false,
    this.printBorder = false,
    this.header = false,
    this.headerText = '&{MAP_NAME}',
    this.headerAlign = TextAlign3.center,
    this.footer = true,
    this.footerText = '&{MAP_NAME} - &{MODIFICATION_DATE} - &{AUTHOR_NAME}',
    this.footerAlign = TextAlign3.left,
    this.pageNumbers = true,
    this.includeMap = true,
    this.includeOutline = false,
    this.includeNotes = true,
    this.fromFile = false,
    this.colorMode = PrintColorMode.color,
  });

  PaperSize paper;
  PageOrientation orientation;
  double marginMm;

  /// Map auf so viele Seiten nebeneinander/untereinander verteilen
  /// (1 × 1 = auf eine Seite einpassen).
  int pagesWide;
  int pagesTall;
  bool printBackground;
  bool printBorder;
  bool header;
  String headerText;
  TextAlign3 headerAlign;
  bool footer;
  String footerText;
  TextAlign3 footerAlign;
  bool pageNumbers;
  bool includeMap;
  bool includeOutline;
  bool includeNotes;

  /// Vorbelegung kam aus `ap:PrintingOptions` der Datei.
  bool fromFile;

  /// Farbig, Graustufen oder Schwarzweiß mit hohem Kontrast (nur Sitzung,
  /// nicht in der Datei) – gilt für Druck, PDF und die Bild-Exporte.
  PrintColorMode colorMode;

  bool get tiled => pagesWide * pagesTall > 1;

  PrintSettings copy() => PrintSettings(
    paper: paper,
    orientation: orientation,
    marginMm: marginMm,
    pagesWide: pagesWide,
    pagesTall: pagesTall,
    printBackground: printBackground,
    printBorder: printBorder,
    header: header,
    headerText: headerText,
    headerAlign: headerAlign,
    footer: footer,
    footerText: footerText,
    footerAlign: footerAlign,
    pageNumbers: pageNumbers,
    includeMap: includeMap,
    includeOutline: includeOutline,
    includeNotes: includeNotes,
    fromFile: fromFile,
    colorMode: colorMode,
  );

  /// Seitengröße in mm für eine Map mit Seitenverhältnis [mapAspect]
  /// (Breite/Höhe); „Automatisch" wählt Quer für breite Maps.
  (double, double) pageSizeMm({double mapAspect = 1.4}) {
    final w = paper.widthMm, h = paper.heightMm;
    final landscape = switch (orientation) {
      PageOrientation.landscape => true,
      PageOrientation.portrait => false,
      PageOrientation.auto => mapAspect * pagesTall / pagesWide >= 1,
    };
    return landscape ? (h, w) : (w, h);
  }

  /// Vorbelegung aus der Datei (falls vorhanden), sonst Areole-Standard.
  static PrintSettings forMap(MindMap map) {
    final s = PrintSettings();
    final src = map.source;
    if (src is! XmlElement) return s;
    final el = src.descendantElements.where(
      (e) => e.name.local == 'PrintingOptions' && e.name.namespaceUri == apNs,
    );
    if (el.isEmpty) return s;
    final o = el.first;
    String? a(String n) => o.getAttribute(n);
    bool flag(String n, bool def) => a(n) == null ? def : a(n) == 'true';
    int count(String n) =>
        (double.tryParse(a(n) ?? '') ?? 1).round().clamp(1, 20);
    TextAlign3 align(String n, TextAlign3 def) => switch (a(n)) {
      '${kUrn}Left' => TextAlign3.left,
      '${kUrn}Right' => TextAlign3.right,
      '${kUrn}Center' => TextAlign3.center,
      _ => def,
    };
    s
      ..fromFile = true
      ..orientation = switch (a('PageOrientation')) {
        '${kUrn}Portrait' => PageOrientation.portrait,
        '${kUrn}Landscape' => PageOrientation.landscape,
        _ => PageOrientation.auto,
      }
      ..marginMm = (double.tryParse(a('LeftMargin') ?? '') ?? 10).clamp(3, 40)
      ..pagesWide = count('HorizontalNumberOfPages')
      ..pagesTall = count('VerticalNumberOfPages')
      ..printBackground = flag('PrintBackground', false)
      ..printBorder = flag('PrintBorder', false)
      ..pageNumbers = flag('PrintPageNumbers', false)
      ..header = flag('PrintHeader', false)
      ..headerText = a('HeaderText') ?? ''
      ..headerAlign = align('HeaderTextAlignment', TextAlign3.center)
      ..footer = flag('PrintFooter', true)
      ..footerText = a('FooterText') ?? s.footerText
      ..footerAlign = align('FooterTextAlignment', TextAlign3.left);
    // Bei „An Seite anpassen" mit 1×1 ist eine Seite gemeint; ohne
    // FitToPage druckt die Referenz in Originalgröße – Areole passt dann
    // trotzdem auf die angegebenen Seiten ein.
    return s;
  }
}

/// Ersetzt Referenz-Platzhalter in Kopf-/Fußzeilen.
String expandPlaceholders(
  String text,
  MindMap map, {
  String? mapName,
  int page = 1,
  int pages = 1,
  DateTime? now,
}) {
  final md = map.metadata;
  final printDate = now ?? DateTime.now();
  final modified = md.modified ?? md.created;
  final values = <String, String>{
    'MAP_NAME': mapName ?? md.title ?? map.root.text,
    'FILE_NAME': mapName ?? map.root.text,
    'MODIFICATION_DATE': modified == null ? '' : formatDate(modified),
    'CREATION_DATE': md.created == null ? '' : formatDate(md.created!),
    'PRINT_DATE': formatDate(printDate),
    'DATE': formatDate(printDate),
    'AUTHOR_NAME': md.displayAuthor ?? '',
    'PAGE_NUMBER': '$page',
    'PAGE': '$page',
    'PAGE_COUNT': '$pages',
    'PAGES': '$pages',
  };
  var out = text.replaceAllMapped(
    RegExp(r'&\{([A-Z_]+)\}'),
    (m) => values[m.group(1)] ?? '',
  );
  // Leere Felder: „A -  - " → „A".
  out = out
      .replaceAll(RegExp(r'(\s+-\s+)+(?=\s+-|$)'), '')
      .replaceAll(RegExp(r'^\s*-\s+'), '')
      .replaceAll(RegExp(r'\s+-\s*$'), '')
      .trim();
  return out;
}

/// Seitenlayout eines PDF-/Druckauftrags (geteilt mit dem PDF-Export).
class PageLayout {
  PageLayout(this.scene, this.settings);
  final VectorScene scene;
  final PrintSettings settings;

  (double, double) get pageMm =>
      settings.pageSizeMm(mapAspect: scene.bounds.width / scene.bounds.height);

  /// Ausschnitte der Map je Seite (Zeilen × Spalten).
  List<Rect> windows() {
    final (wMm, hMm) = pageMm;
    final m = settings.marginMm;
    const band = 6.35; // 18 pt in mm
    final areaW = wMm - 2 * m;
    final areaH =
        hMm -
        2 * m -
        (settings.header ? band : 0) -
        ((settings.footer || settings.pageNumbers) ? band : 0);
    final cols = settings.pagesWide, rows = settings.pagesTall;
    final b = scene.bounds;
    final s = math.min(cols * areaW / b.width, rows * areaH / b.height);
    final winW = areaW / s, winH = areaH / s;
    final left = b.center.dx - cols * winW / 2;
    final top = b.center.dy - rows * winH / 2;
    return [
      for (var r = 0; r < rows; r++)
        for (var c = 0; c < cols; c++)
          Rect.fromLTWH(left + c * winW, top + r * winH, winW, winH),
    ];
  }
}
