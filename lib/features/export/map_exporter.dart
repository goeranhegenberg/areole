// Export-Dienst: erzeugt aus einer Map die Bytes aller Exportformate.
// UI-frei (Dialog, Befehle und Tests nutzen ihn gleichermaßen).

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;

import '../../design/areole_theme.dart';
import '../../format/formats.dart';
import '../../format/markdown/ai_markdown.dart';
import '../../format/project/mpx.dart';
import '../../format/project/mspdi.dart';
import '../../format/project/project_map.dart';
import '../../layout/map_layout.dart';
import '../../model/mind_map.dart';
import '../../render/raster_encode.dart';
import '../../render/vector/emf_writer.dart';
import '../../render/vector/pdf_scene.dart';
import '../../render/vector/print_colors.dart';
import '../../render/vector/scene_builder.dart';
import '../../render/vector/scene_raster.dart';
import '../../render/vector/svg_writer.dart';
import '../../render/vector/vector_scene.dart';
import 'csv_export.dart';
import 'docx_export.dart';
import 'html_export.dart';
import 'html_interactive.dart';
import 'pack_and_go.dart';
import 'pdf_export.dart';
import 'pptx_export.dart';
import 'print_settings.dart';
import 'xlsx_export.dart';

/// Formatgruppen: im Dialog eine Kachel, der Dateityp ist eine Option.
enum ExportFamily { image, svg, pdf, pptx, docx, xlsx, html, project, markdown, opml, text, csv, packAndGo }

/// Alle Exportziele des Export-Dialogs.
enum ExportFormat {
  png('Bild (PNG)', 'png', 'image/png', ExportFamily.image, isImage: true),
  jpeg('Bild (JPEG)', 'jpg', 'image/jpeg', ExportFamily.image, isImage: true),
  bmp('Bild (BMP)', 'bmp', 'image/bmp', ExportFamily.image, isImage: true),
  gif('Bild (GIF)', 'gif', 'image/gif', ExportFamily.image, isImage: true),
  emf('Vektorbild (EMF)', 'emf', 'image/emf', ExportFamily.image, isImage: true),
  svg('Vektorgrafik (SVG)', 'svg', 'image/svg+xml', ExportFamily.svg, isImage: true),
  pdf('PDF', 'pdf', 'application/pdf', ExportFamily.pdf, isImage: true),
  pptx('PowerPoint (.pptx)', 'pptx',
      'application/vnd.openxmlformats-officedocument.presentationml.presentation', ExportFamily.pptx),
  docx('Word (.docx)', 'docx',
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document', ExportFamily.docx),
  xlsx('Excel (.xlsx)', 'xlsx',
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet', ExportFamily.xlsx),
  html('Webseite (HTML)', 'html', 'text/html', ExportFamily.html),
  mspdi('Project (XML)', 'xml', 'application/xml', ExportFamily.project),
  mpx('Project (MPX)', 'mpx', 'application/x-project', ExportFamily.project),
  markdown('Markdown', 'md', 'text/markdown', ExportFamily.markdown),
  opml('OPML', 'opml', 'text/x-opml', ExportFamily.opml),
  text('Text (eingerückt)', 'txt', 'text/plain', ExportFamily.text),
  csv('Aufgaben (CSV)', 'csv', 'text/csv', ExportFamily.csv),
  packAndGo('Pack & Go (ZIP)', 'zip', 'application/zip', ExportFamily.packAndGo);

  const ExportFormat(this.label, this.extension, this.mimeType, this.family,
      {this.isImage = false});
  final String label;
  final String extension;
  final String mimeType;
  final ExportFamily family;

  /// Zeigt die Map (Bildvorschau) statt Text.
  final bool isImage;

  /// Pixelbild (PNG/JPEG/BMP/GIF) – über `renderMapPng`.
  bool get isRaster => this == png || this == jpeg || this == bmp || this == gif;

  /// Kennt einen durchsichtigen Hintergrund (PNG, GIF, SVG).
  bool get supportsTransparency => this == png || this == gif || this == svg;

  /// Alle Formate der Gruppe (z. B. PNG, JPEG, BMP, GIF, EMF).
  List<ExportFormat> get siblings => [for (final f in values) if (f.family == family) f];
}

/// Vorlagen des HTML-Exports (Referenz: Web-Vorlagen).
enum HtmlTemplate {
  outline('Gliederung', 'Dynamische Gliederung: aufklappbare Liste, darüber die Map als Bild'),
  interactive('Interaktive Map', 'Die Map selbst: Zweige auf- und zuklappen, ziehen, zoomen, Notizen ansehen');

  const HtmlTemplate(this.label, this.hint);
  final String label;
  final String hint;
}

/// Einstellungen aller Formate an einer Stelle (der Dialog hält eine Instanz).
class ExportOptions {
  ExportOptions({
    PrintSettings? print,
    this.background = SceneBackground.map,
    this.pngScale = 2,
    this.jpegQuality = 90,
    this.includeNotes = true,
    this.includeMarkers = true,
    this.numbering = true,
    this.htmlWithMap = true,
    this.htmlTemplate = HtmlTemplate.outline,
    this.csvOnlyTasks = true,
    this.markdownForAi = false,
    this.markdownHierarchy = AiMarkdownHierarchy.mainHeadings,
    this.markdownIds = false,
    this.pptxSlideDepth = 1,
    this.pptxBulletDepth = 2,
    this.pptxMapOverview = true,
    this.pptxBranchImages = false,
    this.pptxSpeakerNotes = true,
    this.pptxSlideNumbers = true,
    this.xlsxLayout = XlsxLayout.outline,
    this.xlsxHeader = true,
    this.xlsxFloating = true,
    this.xlsxTaskInfo = true,
    this.xlsxProperties = true,
    this.projectOnlyTasks = false,
    this.projectSkipDone = false,
    this.projectIncludeRoot = false,
    this.packPassword = '',
    this.packComment = '',
  }) : print = print ?? PrintSettings();

  /// Seiteneinrichtung (PDF).
  PrintSettings print;

  /// Farbmodus aller Bild-/Vektor-Exporte und des Drucks (liegt in [print]).
  PrintColorMode get colorMode => print.colorMode;
  set colorMode(PrintColorMode m) => print.colorMode = m;
  SceneBackground background;

  /// Auflösungsfaktor für Pixelbilder (1 = 96 dpi).
  double pngScale;
  int jpegQuality;
  bool includeNotes;
  bool includeMarkers;
  bool numbering;
  bool htmlWithMap;
  HtmlTemplate htmlTemplate;
  bool csvOnlyTasks;

  /// Markdown „für KI": vollständig (Termine, Symbole als Text, Beziehungen …).
  bool markdownForAi;
  AiMarkdownHierarchy markdownHierarchy;

  /// Zweig-IDs als `<!-- id:… -->` (nur „für KI").
  bool markdownIds;

  int pptxSlideDepth;
  int pptxBulletDepth;
  bool pptxMapOverview;
  bool pptxBranchImages;
  bool pptxSpeakerNotes;
  bool pptxSlideNumbers;

  XlsxLayout xlsxLayout;
  bool xlsxHeader;
  bool xlsxFloating;
  bool xlsxTaskInfo;
  bool xlsxProperties;

  bool projectOnlyTasks;
  bool projectSkipDone;
  bool projectIncludeRoot;

  /// Pack & Go: Kennwort (leer = ohne) und Kommentar.
  String packPassword;
  String packComment;

  PptxOptions get pptx => PptxOptions(
        slideDepth: pptxSlideDepth,
        bulletDepth: pptxBulletDepth,
        mapOverview: pptxMapOverview,
        branchImages: pptxBranchImages,
        speakerNotes: pptxSpeakerNotes,
        slideNumbers: pptxSlideNumbers,
        markers: includeMarkers,
      );

  XlsxOptions get xlsx => XlsxOptions(
        layout: xlsxLayout,
        header: xlsxHeader,
        floatingTopics: xlsxFloating,
        taskInfo: xlsxTaskInfo,
        properties: xlsxProperties,
        markers: includeMarkers,
        notes: includeNotes,
      );

  ProjectExportOptions get project => ProjectExportOptions(
        onlyTasks: projectOnlyTasks,
        skipDone: projectSkipDone,
        includeRoot: projectIncludeRoot,
      );
}

/// Rendert eine Map als PNG (Anschluss an `lib/render/map_image.dart`).
typedef PngRenderer = Future<Uint8List> Function(
    MindMap map, double pixelRatio, bool transparent);

class MapExporter {
  MapExporter(
    this.map, {
    this.mapName,
    this.mapPath,
    this.palette = AreolePalette.light,
    Future<ByteData> Function(String asset)? loadAsset,
    this.pngRenderer,
  }) : _loadAsset = loadAsset ?? rootBundle.load;

  final MindMap map;
  final String? mapName;

  /// Pfad der Map-Datei (relative Links, Pack & Go), null = ungespeichert/Web.
  final String? mapPath;

  /// Export ist Papier: standardmäßig helle Palette, auch im Dunkelmodus.
  final AreolePalette palette;
  final Future<ByteData> Function(String asset) _loadAsset;
  final PngRenderer? pngRenderer;

  /// Standard-Renderer für PNG; wird gesetzt, sobald `renderMapPng`
  /// verfügbar ist (siehe `registerExportFeature`).
  static PngRenderer? defaultPngRenderer;

  MapLayout? _layout;
  PdfFontSet? _fonts;

  String get name => mapName ?? map.root.text;

  /// Layout wie auf der Map-Fläche (Formen/Linien des Map-Designs).
  MapLayout get layout => _layout ??= layoutMap(map);

  Uint8List? _imageBytes(Topic t) {
    final img = t.image;
    if (img == null) return null;
    return map.media?.read(img.binId);
  }

  VectorScene scene({
    SceneBackground background = SceneBackground.map,
    PrintColorMode colorMode = PrintColorMode.color,
  }) =>
      SceneBuilder(
        palette: palette,
        background: background,
        imageBytes: _imageBytes,
        colorMode: colorMode,
      ).build(layout, map, title: name);

  /// Pixelbild: farbig wie die Map-Fläche (`renderMapPng`), sonst die
  /// umgerechnete Szene gerastert (Graustufen/Schwarzweiß).
  Future<Uint8List> _raster(ExportOptions o, bool transparent) {
    if (o.colorMode == PrintColorMode.color) {
      return _png()(map, o.pngScale, transparent);
    }
    return rasterizeScene(
      scene(
        background: transparent
            ? SceneBackground.transparent
            : (o.background == SceneBackground.transparent
                ? SceneBackground.white
                : o.background),
        colorMode: o.colorMode,
      ),
      o.pngScale,
    );
  }

  Future<PdfFontSet> fonts() async => _fonts ??= await PdfFontSet.load(_loadAsset);

  PngRenderer _png() {
    final r = pngRenderer ?? defaultPngRenderer;
    if (r == null) {
      throw UnsupportedError(
          'Bildexport ist noch nicht angeschlossen (lib/render/map_image.dart). '
          'Bitte vorerst SVG oder PDF wählen.');
    }
    return r;
  }

  /// Format der Map-Datei für Pack & Go (Originalformat, sonst .areole).
  MapFormat get packFormat =>
      MapFormats.instance.writableFor(mapPath) ?? MapFormats.instance.native;

  Future<Uint8List> export(ExportFormat format, ExportOptions o) async {
    switch (format) {
      case ExportFormat.png:
        return _raster(o, o.background == SceneBackground.transparent);
      case ExportFormat.jpeg:
      case ExportFormat.bmp:
      case ExportFormat.gif:
        final transparent = format == ExportFormat.gif && o.background == SceneBackground.transparent;
        final png = await _raster(o, transparent);
        final type = switch (format) {
          ExportFormat.jpeg => RasterType.jpeg,
          ExportFormat.bmp => RasterType.bmp,
          _ => RasterType.gif,
        };
        final bg = o.background == SceneBackground.white ? 0xFFFFFFFF : (scene().background?.toARGB32() ?? 0xFFFFFFFF);
        return encodeRaster(png, type, jpegQuality: o.jpegQuality, background: bg);
      case ExportFormat.emf:
        return EmfWriter.write(scene(
            background: o.background == SceneBackground.transparent
                ? SceneBackground.white
                : o.background,
            colorMode: o.colorMode));
      case ExportFormat.svg:
        return _utf8(SvgWriter.write(
            scene(background: o.background, colorMode: o.colorMode)));
      case ExportFormat.pdf:
        final bg = o.print.printBackground
            ? SceneBackground.map
            : SceneBackground.white;
        return PdfExport.build(
          map: map,
          scene: scene(background: bg, colorMode: o.colorMode),
          settings: o.print,
          fonts: await fonts(),
          mapName: name,
        );
      case ExportFormat.pptx:
        final r = pngRenderer ?? defaultPngRenderer;
        return PptxExport.export(map,
            options: o.pptx,
            title: name,
            render: r == null ? null : (m) => r(m(), 2, false));
      case ExportFormat.docx:
        return DocxExport.export(map,
            options: DocxOptions(
              numbering: o.numbering,
              includeNotes: o.includeNotes,
              includeMarkers: o.includeMarkers,
              title: name,
            ));
      case ExportFormat.xlsx:
        return XlsxExport.export(map, options: o.xlsx, title: name);
      case ExportFormat.html:
        if (o.htmlTemplate == HtmlTemplate.interactive) {
          return _utf8(HtmlInteractiveExport.export(map,
              title: name,
              includeNotes: o.includeNotes,
              palette: palette,
              imageBytes: _imageBytes));
        }
        return _utf8(HtmlExport.export(map,
            options: HtmlOptions(
              includeNotes: o.includeNotes,
              includeMarkers: o.includeMarkers,
              mapSvg: o.htmlWithMap
                  ? SvgWriter.write(scene(background: SceneBackground.transparent))
                  : null,
            )));
      case ExportFormat.mspdi:
        return _utf8(Mspdi.write(projectFromMap(map, options: o.project),
            fileName: fileName(ExportFormat.mspdi)));
      case ExportFormat.mpx:
        return Mpx.write(projectFromMap(map, options: o.project));
      case ExportFormat.markdown:
        if (o.markdownForAi) {
          return _utf8(AiMarkdownExport.export(map,
              title: name,
              options: AiMarkdownOptions(
                  hierarchy: o.markdownHierarchy, includeIds: o.markdownIds)));
        }
        return exportBytes(map, MapFileFormat.markdown);
      case ExportFormat.opml:
        return exportBytes(map, MapFileFormat.opml);
      case ExportFormat.text:
        return exportBytes(map, MapFileFormat.text);
      case ExportFormat.csv:
        return CsvExport.export(map, options: CsvOptions(onlyTasks: o.csvOnlyTasks));
      case ExportFormat.packAndGo:
        final f = packFormat;
        final base = mapPath == null ? _safe(name) : p.basenameWithoutExtension(mapPath!);
        return PackAndGo.build(
          map,
          mapFileName: '$base.${f.extensions.first}',
          writeMap: (m) => f.write(m),
          mapPath: mapPath,
          password: o.packPassword,
          comment: o.packComment,
        );
    }
  }

  static String _safe(String s) {
    final base = s.replaceAll(RegExp(r'[\\/:*?"<>|\r\n]+'), '_').trim();
    return base.isEmpty ? 'Map' : base;
  }

  /// Vorgeschlagener Dateiname.
  String fileName(ExportFormat f) => '${_safe(name)}.${f.extension}';

  static Uint8List _utf8(String s) => Uint8List.fromList(utf8.encode(s));
}
