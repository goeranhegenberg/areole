// Export-Dialog (Menü Export, Palette): Format wählen, Optionen einstellen,
// Vorschau ansehen, Datei speichern.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../../format/office/pptx_writer.dart';
import '../../format/project/project_map.dart';
import '../../model/mind_map.dart';
import '../../render/vector/print_colors.dart';
import '../../render/vector/scene_builder.dart';
import '../../render/vector/vector_scene.dart';
import 'dialog_frame.dart';
import 'export_preview.dart';
import 'map_exporter.dart';
import 'markdown_options.dart';
import 'office_options.dart';
import 'office_preview.dart';
import 'pack_and_go.dart';
import 'pptx_export.dart';
import 'print_settings.dart';
import 'xlsx_export.dart';

IconData formatIcon(ExportFormat f) => switch (f.family) {
      ExportFamily.image => Icons.image_outlined,
      ExportFamily.svg => Icons.polyline_outlined,
      ExportFamily.pdf => Icons.picture_as_pdf_outlined,
      ExportFamily.pptx => Icons.slideshow_outlined,
      ExportFamily.docx => Icons.description_outlined,
      ExportFamily.xlsx => Icons.grid_on_rounded,
      ExportFamily.html => Icons.language_rounded,
      ExportFamily.project => Icons.view_timeline_outlined,
      ExportFamily.markdown => Icons.tag_rounded,
      ExportFamily.opml => Icons.account_tree_outlined,
      ExportFamily.text => Icons.notes_rounded,
      ExportFamily.csv => Icons.table_chart_outlined,
      ExportFamily.packAndGo => Icons.folder_zip_outlined,
    };

/// Name der Kachel einer Formatgruppe.
String familyLabel(ExportFormat f) => switch (f.family) {
      ExportFamily.image => 'Bild',
      ExportFamily.project => 'Microsoft Project',
      _ => f.label,
    };

String formatHint(ExportFormat f) => switch (f) {
      ExportFormat.png => 'Pixelbild der ganzen Map, auch durchsichtig',
      ExportFormat.jpeg => 'Pixelbild, klein – für Mail und Messenger',
      ExportFormat.bmp => 'Unkomprimiertes Pixelbild (Windows)',
      ExportFormat.gif => 'Pixelbild mit 256 Farben',
      ExportFormat.emf => 'Vektorbild für Word, PowerPoint und Visio',
      ExportFormat.svg => 'Vektorgrafik mit echtem Text, beliebig skalierbar',
      ExportFormat.pdf => 'Map als Vektor, optional mit Gliederung und Notizen',
      ExportFormat.pptx => 'Folien aus den Zweigen, ohne Office erzeugt',
      ExportFormat.docx => 'Gliederung als Überschriften, ohne Office erzeugt',
      ExportFormat.xlsx => 'Zweige, Aufgabeninfo und Eigenschaften als Tabelle',
      ExportFormat.html => 'Eine Datei: aufklappbare Gliederung oder interaktive Map',
      ExportFormat.mspdi => 'Vorgänge mit Terminen und Abhängigkeiten für Project',
      ExportFormat.mpx => 'Vorgänge für Project 98 und andere Planungsprogramme',
      ExportFormat.markdown => 'Gliederung als Liste',
      ExportFormat.opml => 'Gliederung für andere Mindmap-/Outline-Programme',
      ExportFormat.text => 'Eingerückter Text (Tabs)',
      ExportFormat.csv => 'Aufgaben als Tabelle für Excel',
      ExportFormat.packAndGo => 'ZIP mit der Map und allen verknüpften Dateien',
    };

/// Öffnet den Export-Dialog für [map].
Future<void> showExportDialog(
  BuildContext context, {
  required MindMap map,
  required String mapName,
  String? directory,
  String? mapPath,
  ExportFormat initial = ExportFormat.pdf,
  void Function(String message)? toast,
}) =>
    showDialog<void>(
      context: context,
      // Handy: Vollbild bis unter die Systemleisten (Rahmen hält sie frei).
      useSafeArea: !isCompact(context),
      builder: (_) => ExportDialog(
        map: map,
        mapName: mapName,
        directory: directory,
        mapPath: mapPath,
        initial: initial,
        toast: toast,
      ),
    );

class ExportDialog extends StatefulWidget {
  const ExportDialog({
    super.key,
    required this.map,
    required this.mapName,
    this.directory,
    this.mapPath,
    this.initial = ExportFormat.pdf,
    this.toast,
    this.exporter,
  });

  final MindMap map;
  final String mapName;
  final String? directory;

  /// Pfad der Map-Datei (Pack & Go, relative Links), null = ungespeichert.
  final String? mapPath;
  final ExportFormat initial;
  final void Function(String message)? toast;

  /// Für Tests (Schriften aus Dateien statt Asset-Bundle).
  final MapExporter? exporter;

  @override
  State<ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends State<ExportDialog> {
  late ExportFormat _format = widget.initial;
  late final MapExporter _ex =
      widget.exporter ?? MapExporter(widget.map, mapName: widget.mapName, mapPath: widget.mapPath);
  late final ExportOptions _o =
      ExportOptions(print: PrintSettings.forMap(widget.map));
  final Map<(SceneBackground, PrintColorMode), VectorScene> _scenes = {};
  Future<String>? _text;
  Future<List<PptxSlide>>? _slides;
  Future<List<PackLink>>? _pack;
  bool _busy = false;

  VectorScene _scene(SceneBackground bg) => _scenes[(bg, _o.colorMode)] ??=
      _ex.scene(background: bg, colorMode: _o.colorMode);

  void _set(VoidCallback f) {
    setState(() {
      f();
      _text = null;
      _slides = null;
    });
  }

  Future<String> _textFor(ExportFormat f) => _text ??= _ex
      .export(f, _o)
      .then((b) => utf8.decode(
          b.length > 3 && b[0] == 0xEF ? b.sublist(3) : b,
          allowMalformed: true));

  Future<void> _export() async {
    setState(() => _busy = true);
    try {
      final bytes = await _ex.export(_format, _o);
      final name = _ex.fileName(_format);
      final where = await saveBytesWithDialog(name, bytes, _format.mimeType,
          initialDirectory: widget.directory);
      if (!mounted) return;
      if (where != null) {
        widget.toast?.call('Exportiert: $where');
        Navigator.of(context).pop();
      }
    } catch (e) {
      widget.toast?.call('Export fehlgeschlagen: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copy() async {
    final text = await _textFor(_format);
    await Clipboard.setData(ClipboardData(text: text));
    widget.toast?.call('${_format.label} in die Zwischenablage kopiert.');
  }

  @override
  Widget build(BuildContext context) {
    final compact = isCompact(context);
    final p = context.palette;
    final isText = const {
      ExportFormat.markdown,
      ExportFormat.opml,
      ExportFormat.text,
      ExportFormat.csv,
    }.contains(_format);
    final actions = <Widget>[
      if (isText && !compact)
        OutlinedButton.icon(
          onPressed: _busy ? null : _copy,
          icon: const Icon(Icons.copy_rounded, size: 16),
          label: const Text('Kopieren'),
        ),
      if (!compact)
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Abbrechen'),
        ),
      FilledButton.icon(
        key: const ValueKey('export.save'),
        onPressed: _busy ? null : _export,
        icon: _busy
            ? const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.download_rounded, size: 18),
        label: Text('Als ${_format.extension.toUpperCase()} speichern'),
      ),
    ];
    final preview = Container(
      color: p.chromeRaised,
      padding: const EdgeInsets.all(AreoleSpace.l),
      child: _preview(),
    );
    final options = ListView(
      padding: const EdgeInsets.all(AreoleSpace.l),
      children: _options(),
    );
    final body = compact
        ? Column(children: [
            _formatStrip(),
            SizedBox(height: 280, child: preview),
            Expanded(child: options),
          ])
        : Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(width: 236, child: _formatList()),
            VerticalDivider(width: 1, color: p.chromeLine),
            Expanded(child: preview),
            VerticalDivider(width: 1, color: p.chromeLine),
            SizedBox(width: 300, child: options),
          ]);
    return AreoleDialogFrame(
      title: 'Exportieren',
      subtitle: widget.mapName,
      icon: Icons.ios_share_rounded,
      body: body,
      actions: actions,
      leadingFooter: compact
          ? null
          : Text(formatHint(_format),
              style: TextStyle(fontSize: 12, color: p.textMuted)),
    );
  }

  // ------------------------------------------------------------ Formatwahl

  /// Eine Kachel je Formatgruppe (gewählter Dateityp bzw. der erste).
  List<ExportFormat> get _tiles => [
        for (final fam in ExportFamily.values)
          _format.family == fam
              ? _format
              : ExportFormat.values.firstWhere((f) => f.family == fam),
      ];

  Widget _formatList() {
    final p = context.palette;
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: AreoleSpace.s, horizontal: AreoleSpace.s),
      children: [
        for (final f in _tiles) ...[
          if (f == ExportFormat.pptx || f.family == ExportFamily.project || f == ExportFormat.packAndGo)
            Divider(height: AreoleSpace.l, color: p.chromeLine, indent: 8, endIndent: 8),
          _FormatTile(
            format: f,
            selected: f == _format,
            onTap: () => _set(() => _format = f),
          ),
        ],
      ],
    );
  }

  Widget _formatStrip() => SizedBox(
        height: 52,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: AreoleSpace.m, vertical: AreoleSpace.s),
          children: [
            for (final f in _tiles)
              Padding(
                padding: const EdgeInsets.only(right: AreoleSpace.s),
                child: ChoiceChip(
                  avatar: Icon(formatIcon(f),
                      size: 16,
                      color: f == _format
                          ? context.palette.accent
                          : context.palette.textMuted),
                  label: Text(f.extension.toUpperCase()),
                  labelStyle: TextStyle(
                    fontWeight: f == _format ? FontWeight.w600 : FontWeight.w400,
                    color: f == _format
                        ? context.palette.accent
                        : context.palette.textBody,
                  ),
                  showCheckmark: false,
                  selectedColor: context.palette.accentSoft,
                  backgroundColor: context.palette.chrome,
                  side: BorderSide(
                      color: f == _format
                          ? context.palette.accent.withValues(alpha: 0.5)
                          : context.palette.chromeLine),
                  selected: f == _format,
                  onSelected: (_) => _set(() => _format = f),
                ),
              ),
          ],
        ),
      );

  // ------------------------------------------------------------ Vorschau

  Widget _preview() {
    switch (_format) {
      case ExportFormat.png:
      case ExportFormat.jpeg:
      case ExportFormat.bmp:
      case ExportFormat.gif:
      case ExportFormat.emf:
      case ExportFormat.svg:
        final bg = !_format.supportsTransparency &&
                _o.background == SceneBackground.transparent
            ? SceneBackground.white
            : _o.background;
        final scene = _scene(bg);
        final b = scene.bounds;
        final caption = _format.isRaster
            ? '${(b.width * _o.pngScale).round()} × ${(b.height * _o.pngScale).round()} px'
            : 'Vektor · ${b.width.round()} × ${b.height.round()} Einheiten · '
                '${scene.texts.length} Textzeilen';
        return MapScenePreview(scene: scene, caption: caption);
      case ExportFormat.pptx:
        return FutureBuilder<List<PptxSlide>>(
          future: _slides ??= PptxExport.slides(widget.map,
              options: _o.pptx,
              title: widget.mapName,
              render: (_) async => previewBranchMarker),
          builder: (context, s) => !s.hasData
              ? const Center(child: CircularProgressIndicator())
              : SlidesPreview(slides: s.data!, scene: _scene(SceneBackground.map)),
        );
      case ExportFormat.xlsx:
        final t = XlsxExport.table(widget.map, options: _o.xlsx);
        return RowsPreview(rows: t.asText());
      case ExportFormat.mspdi:
      case ExportFormat.mpx:
        final (rows, indent) = projectRows(projectFromMap(widget.map, options: _o.project));
        return RowsPreview(rows: rows, indent: indent);
      case ExportFormat.packAndGo:
        final links = _pack ??= () async {
          final l = PackAndGo.linkedFiles(widget.map, mapPath: widget.mapPath);
          await PackAndGo.probe(l);
          return l;
        }();
        final f = _ex.packFormat;
        final base = widget.mapPath == null
            ? _ex.fileName(_format).replaceFirst(RegExp(r'\.zip$'), '')
            : p.basenameWithoutExtension(widget.mapPath!);
        return PackPreview(mapFileName: '$base.${f.extensions.first}', links: links);
      case ExportFormat.pdf:
        return PagesPreview(
          scene: _scene(_o.print.printBackground
              ? SceneBackground.map
              : SceneBackground.white),
          settings: _o.print,
          map: widget.map,
          mapName: widget.mapName,
        );
      case ExportFormat.html when _o.htmlTemplate == HtmlTemplate.interactive:
        return MapScenePreview(
            scene: _scene(SceneBackground.map),
            caption: 'Interaktive Map · Zweige auf-/zuklappen, ziehen, zoomen');
      case ExportFormat.docx:
      case ExportFormat.html:
        return DocumentPreview(
          map: widget.map,
          numbering: _o.numbering,
          notes: _o.includeNotes,
          markers: _o.includeMarkers,
          web: _format == ExportFormat.html,
        );
      case ExportFormat.markdown:
      case ExportFormat.opml:
      case ExportFormat.text:
      case ExportFormat.csv:
        final csv = _format == ExportFormat.csv;
        return FutureBuilder<String>(
          future: _textFor(_format),
          builder: (context, s) => !s.hasData
              ? const Center(child: CircularProgressIndicator())
              : csv
                  ? CsvPreview(text: s.data!)
                  : TextOutputPreview(text: s.data!),
        );
    }
  }

  // ------------------------------------------------------------ Optionen

  List<Widget> _options() {
    final p = context.palette;
    final s = _o.print;
    void pick(ExportFormat f) => _set(() => _format = f);
    switch (_format) {
      case ExportFormat.emf:
        return [
          formatTypeChoice(_format, pick),
          colorModeSection(s, _set),
          _backgroundSection(withTransparent: _format.supportsTransparency),
          ...imageTypeOptions(context, _format, _o, _set),
        ];
      case ExportFormat.png:
      case ExportFormat.jpeg:
      case ExportFormat.bmp:
      case ExportFormat.gif:
        return [
          formatTypeChoice(_format, pick),
          OptionSection(title: 'Auflösung', children: [
            ChoiceRow<double>(
              values: const [1, 2, 3, 4],
              selected: _o.pngScale,
              label: (v) => '${(96 * v).round()} dpi',
              onChanged: (v) => _set(() => _o.pngScale = v),
            ),
          ]),
          colorModeSection(s, _set),
          _backgroundSection(withTransparent: _format.supportsTransparency),
          ...imageTypeOptions(context, _format, _o, _set),
        ];
      case ExportFormat.svg:
        return [
          colorModeSection(s, _set),
          _backgroundSection(withTransparent: _format.supportsTransparency),
          OptionSection(
            title: 'Hinweis',
            children: [
              Text(
                'Texte bleiben Text (durchsuchbar, übersetzbar). Ohne die '
                'Schrift Inter ersetzt der Betrachter sie, die Breiten bleiben '
                'erhalten.',
                style: TextStyle(fontSize: 12.5, color: p.textMuted, height: 1.4),
              ),
            ],
          ),
        ];
      case ExportFormat.pdf:
        return [
          ...pageSetupOptions(context, s, (f) => _set(f)),
        ];
      case ExportFormat.docx:
        return [
          OptionSection(title: 'Inhalt', children: [
            SwitchRow(
                label: 'Gliederungsnummern',
                subtitle: '1, 1.1, 1.1.1 …',
                value: _o.numbering,
                onChanged: (v) => _set(() => _o.numbering = v)),
            SwitchRow(
                label: 'Notizen',
                value: _o.includeNotes,
                onChanged: (v) => _set(() => _o.includeNotes = v)),
            SwitchRow(
                label: 'Markierungen als Text',
                subtitle: 'Fortschritt, Priorität, Symbole, Tags, Termine',
                value: _o.includeMarkers,
                onChanged: (v) => _set(() => _o.includeMarkers = v)),
          ]),
        ];
      case ExportFormat.pptx:
        return pptxOptions(context, _o, _set);
      case ExportFormat.xlsx:
        return xlsxOptions(context, _o, _set);
      case ExportFormat.mspdi:
      case ExportFormat.mpx:
        return [formatTypeChoice(_format, pick), ...projectOptions(context, _format, _o, _set)];
      case ExportFormat.packAndGo:
        return packOptions(context, _o, _set, widget.mapPath);
      case ExportFormat.html:
        return [
          ...htmlTemplateOptions(context, _o, _set),
          OptionSection(title: 'Inhalt', children: [
            if (_o.htmlTemplate == HtmlTemplate.outline)
              SwitchRow(
                  label: 'Map als Bild oben',
                  subtitle: 'als eingebettetes SVG',
                  value: _o.htmlWithMap,
                  onChanged: (v) => _set(() => _o.htmlWithMap = v)),
            SwitchRow(
                label: 'Notizen',
                value: _o.includeNotes,
                onChanged: (v) => _set(() => _o.includeNotes = v)),
            if (_o.htmlTemplate == HtmlTemplate.outline)
              SwitchRow(
                  label: 'Markierungen',
                  value: _o.includeMarkers,
                  onChanged: (v) => _set(() => _o.includeMarkers = v)),
          ]),
        ];
      case ExportFormat.csv:
        return [
          OptionSection(title: 'Zeilen', children: [
            SwitchRow(
                label: 'Nur Zweige mit Aufgabendaten',
                subtitle: 'Fortschritt, Priorität, Termine, Ressourcen',
                value: _o.csvOnlyTasks,
                onChanged: (v) => _set(() => _o.csvOnlyTasks = v)),
          ]),
          OptionSection(title: 'Format', children: [
            Text('UTF-8 mit Semikolon – öffnet in Excel direkt richtig.',
                style: TextStyle(fontSize: 12.5, color: p.textMuted)),
          ]),
        ];
      case ExportFormat.markdown:
        return markdownExportOptions(context, _o, (f) => _set(f));
      case ExportFormat.opml:
      case ExportFormat.text:
        return [
          OptionSection(title: 'Inhalt', children: [
            Text(
              _format == ExportFormat.opml
                  ? 'Gliederung mit Notizen; Symbole entfallen.'
                  : 'Alle Zweige als eingerückte Gliederung.',
              style: TextStyle(fontSize: 12.5, color: p.textMuted, height: 1.4),
            ),
          ]),
        ];
    }
  }

  Widget _backgroundSection({required bool withTransparent}) => OptionSection(
        title: 'Hintergrund',
        children: [
          ChoiceRow<SceneBackground>(
            values: [
              SceneBackground.map,
              SceneBackground.white,
              if (withTransparent) SceneBackground.transparent,
            ],
            selected: _o.background,
            label: (v) => switch (v) {
              SceneBackground.map => 'Map',
              SceneBackground.white => 'Weiß',
              SceneBackground.transparent => 'Durchsichtig',
            },
            onChanged: (v) => _set(() => _o.background = v),
          ),
        ],
      );
}

/// Farbmodus (Druck, PDF und Bild-Exporte): farbig, Graustufen oder
/// Schwarzweiß mit hohem Kontrast (render/vector/print_colors.dart).
Widget colorModeSection(PrintSettings s, void Function(VoidCallback) update) =>
    OptionSection(
      title: 'Farben',
      hint: switch (s.colorMode) {
        PrintColorMode.color => null,
        PrintColorMode.grayscale =>
          'Jede Farbe als Grauton – wie ein Schwarzweiß-Drucker.',
        PrintColorMode.highContrast =>
          'Gut lesbar auf Schwarzweiß-Druckern: Schrift und Linien schwarz, '
              'Flächen hell, Flaggen und Markierer mit Mustern, '
              'Aufgaben-Hervorhebungen als Rahmen – mit Legende.',
      },
      children: [
        ChoiceRow<PrintColorMode>(
          key: const ValueKey('export.colorMode'),
          values: PrintColorMode.values,
          selected: s.colorMode,
          label: (v) => switch (v) {
            PrintColorMode.color => 'Farbig',
            PrintColorMode.grayscale => 'Graustufen',
            PrintColorMode.highContrast => 'Schwarzweiß',
          },
          onChanged: (v) => update(() => s.colorMode = v),
        ),
      ],
    );

/// Optionen der Seiteneinrichtung (Export-PDF und Druckdialog).
List<Widget> pageSetupOptions(BuildContext context, PrintSettings s,
    void Function(VoidCallback) update) {
  final p = context.palette;
  return [
    if (s.fromFile)
      Padding(
        padding: const EdgeInsets.only(bottom: AreoleSpace.m),
        child: Row(children: [
          Icon(Icons.info_outline_rounded, size: 15, color: p.accent),
          const SizedBox(width: 6),
          Expanded(
            child: Text('Vorbelegt aus den Druckoptionen der Map.',
                style: TextStyle(fontSize: 12, color: p.textMuted)),
          ),
        ]),
      ),
    OptionSection(title: 'Inhalt', children: [
      SwitchRow(
          label: 'Map',
          value: s.includeMap,
          onChanged: (v) => update(() => s.includeMap = v || !s.includeOutline)),
      SwitchRow(
          label: 'Gliederung',
          subtitle: 'alle Zweige als Liste nach der Map',
          value: s.includeOutline,
          onChanged: (v) => update(() {
                s.includeOutline = v;
                if (!v) s.includeMap = true;
              })),
      if (s.includeOutline)
        SwitchRow(
            label: 'mit Notizen',
            value: s.includeNotes,
            onChanged: (v) => update(() => s.includeNotes = v)),
    ]),
    if (s.includeMap) colorModeSection(s, update),
    OptionSection(title: 'Seite', children: [
      ChoiceRow<PaperSize>(
        values: PaperSize.values,
        selected: s.paper,
        label: (v) => v.label,
        onChanged: (v) => update(() => s.paper = v),
      ),
      ChoiceRow<PageOrientation>(
        values: PageOrientation.values,
        selected: s.orientation,
        label: (v) => switch (v) {
          PageOrientation.auto => 'Auto',
          PageOrientation.portrait => 'Hoch',
          PageOrientation.landscape => 'Quer',
        },
        onChanged: (v) => update(() => s.orientation = v),
      ),
      StepperRow(
        label: 'Rand',
        value: s.marginMm.round(),
        min: 3,
        max: 30,
        suffix: ' mm',
        onChanged: (v) => update(() => s.marginMm = v.toDouble()),
      ),
    ]),
    if (s.includeMap)
      OptionSection(
        title: 'Map einpassen',
        hint: s.tiled
            ? 'Auf ${s.pagesWide * s.pagesTall} Seiten verteilt – zum Zusammenkleben.'
            : 'Die ganze Map auf eine Seite.',
        children: [
          StepperRow(
              label: 'Seiten nebeneinander',
              value: s.pagesWide,
              max: 8,
              onChanged: (v) => update(() => s.pagesWide = v)),
          StepperRow(
              label: 'Seiten untereinander',
              value: s.pagesTall,
              max: 8,
              onChanged: (v) => update(() => s.pagesTall = v)),
          SwitchRow(
              label: 'Hintergrund drucken',
              value: s.printBackground,
              onChanged: (v) => update(() => s.printBackground = v)),
          SwitchRow(
              label: 'Rahmen',
              value: s.printBorder,
              onChanged: (v) => update(() => s.printBorder = v)),
        ],
      ),
    OptionSection(
      title: 'Kopf- und Fußzeile',
      hint: 'Platzhalter: &{MAP_NAME}, &{MODIFICATION_DATE}, &{AUTHOR_NAME}, &{PRINT_DATE}',
      children: [
        SwitchRow(
            label: 'Kopfzeile',
            value: s.header,
            onChanged: (v) => update(() => s.header = v)),
        if (s.header)
          _PlaceholderField(
              value: s.headerText,
              onChanged: (v) => update(() => s.headerText = v)),
        SwitchRow(
            label: 'Fußzeile',
            value: s.footer,
            onChanged: (v) => update(() => s.footer = v)),
        if (s.footer)
          _PlaceholderField(
              value: s.footerText,
              onChanged: (v) => update(() => s.footerText = v)),
        SwitchRow(
            label: 'Seitenzahlen',
            value: s.pageNumbers,
            onChanged: (v) => update(() => s.pageNumbers = v)),
      ],
    ),
  ];
}

class _PlaceholderField extends StatefulWidget {
  const _PlaceholderField({required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;

  @override
  State<_PlaceholderField> createState() => _PlaceholderFieldState();
}

class _PlaceholderFieldState extends State<_PlaceholderField> {
  late final _c = TextEditingController(text: widget.value);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: AreoleSpace.s),
        child: TextField(
          controller: _c,
          onChanged: widget.onChanged,
          style: const TextStyle(fontSize: 12.5),
          decoration: InputDecoration(
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AreoleRadius.m)),
          ),
        ),
      );
}

class _FormatTile extends StatelessWidget {
  const _FormatTile({required this.format, required this.selected, required this.onTap});
  final ExportFormat format;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Material(
        color: selected ? p.accentSoft : Colors.transparent,
        borderRadius: BorderRadius.circular(AreoleRadius.m),
        child: InkWell(
          key: ValueKey('export.format.${format.name}'),
          borderRadius: BorderRadius.circular(AreoleRadius.m),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(children: [
              Icon(formatIcon(format),
                  size: 18, color: selected ? p.accent : p.textMuted),
              const SizedBox(width: 10),
              Expanded(
                child: Text(familyLabel(format),
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                      color: selected ? p.text : p.textBody,
                    )),
              ),
              Text('.${format.extension}',
                  style: TextStyle(fontSize: 11, color: p.textMuted)),
            ]),
          ),
        ),
      ),
    );
  }
}

