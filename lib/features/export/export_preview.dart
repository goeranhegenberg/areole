// Vorschauen für Export- und Druckdialog: die Map als Vektorszene, PDF-/
// Druckseiten mit Kacheln, Kopf-/Fußzeile, und Text-Ausgaben.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../../model/mind_map.dart';
import '../../render/vector/scene_painter.dart';
import '../../render/vector/vector_scene.dart';
import 'outline_model.dart';
import 'print_settings.dart';

/// Schachbrett hinter transparenten Vorschauen.
class _Checker extends CustomPainter {
  _Checker(this.a, this.b);
  final Color a, b;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = a);
    const s = 10.0;
    final pb = Paint()..color = b;
    for (var y = 0.0; y < size.height; y += s) {
      for (var x = ((y / s).floor().isEven ? 0.0 : s); x < size.width; x += 2 * s) {
        canvas.drawRect(Rect.fromLTWH(x, y, s, s), pb);
      }
    }
  }

  @override
  bool shouldRepaint(_Checker old) => old.a != a || old.b != b;
}

/// Map als Bild (PNG/SVG-Vorschau) mit Größenangabe.
class MapScenePreview extends StatelessWidget {
  const MapScenePreview({super.key, required this.scene, this.caption});
  final VectorScene scene;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final transparent = scene.background == null;
    return Column(children: [
      Expanded(
        child: Center(
          child: AspectRatio(
            aspectRatio: scene.bounds.width / scene.bounds.height,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AreoleRadius.m),
                border: Border.all(color: p.chromeLine),
                boxShadow: AreoleShadows.topic(p.brightness),
              ),
              clipBehavior: Clip.antiAlias,
              child: CustomPaint(
                painter: transparent
                    ? _Checker(p.chrome, p.chromeRaised)
                    : null,
                foregroundPainter: VectorScenePainter(scene),
              ),
            ),
          ),
        ),
      ),
      if (caption != null)
        Padding(
          padding: const EdgeInsets.only(top: AreoleSpace.s),
          child: Text(caption!,
              style: TextStyle(
                  fontSize: 12, color: p.textMuted, fontFeatures: kTabularFigures)),
        ),
    ]);
  }
}

/// Druck-/PDF-Vorschau: alle Kachelseiten (und Gliederungsseiten) als
/// Papierbögen nebeneinander, scrollbar.
class PagesPreview extends StatelessWidget {
  const PagesPreview({
    super.key,
    required this.scene,
    required this.settings,
    required this.map,
    required this.mapName,
  });

  final VectorScene scene;
  final PrintSettings settings;
  final MindMap map;
  final String mapName;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final layout = PageLayout(scene, settings);
    final (wMm, hMm) = layout.pageMm;
    final windows = settings.includeMap ? layout.windows() : const <Rect>[];
    final outlinePages = settings.includeOutline
        ? math.max(1, (buildOutline(map).length / 38).ceil())
        : 0;
    final total = windows.length + outlinePages;
    return LayoutBuilder(builder: (context, c) {
      // Seiten so groß, dass bei Kacheln das Raster erkennbar bleibt.
      final cols = settings.includeMap ? settings.pagesWide : 1;
      final availW = c.maxWidth - 2 * AreoleSpace.l;
      final availH = c.maxHeight - 2 * AreoleSpace.l - 22;
      final gap = AreoleSpace.m;
      var pageW = math.min((availW - gap * (cols - 1)) / cols, availH * wMm / hMm);
      pageW = math.max(pageW, 120);
      final pageH = pageW * hMm / wMm;
      final scale = pageW / wMm; // px je mm

      Widget page(int index, Widget content) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: pageW,
                height: pageH,
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFFFF),
                  borderRadius: BorderRadius.circular(2),
                  boxShadow: AreoleShadows.float(p.brightness),
                ),
                padding: EdgeInsets.all(settings.marginMm * scale),
                child: content,
              ),
              const SizedBox(height: 4),
              Text('Seite ${index + 1} von $total',
                  style: TextStyle(fontSize: 11, color: p.textMuted)),
            ],
          );

      Widget band(String text, TextAlign3 align, {String right = ''}) =>
          SizedBox(
            height: 6.35 * scale,
            child: Row(children: [
              Expanded(
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: switch (align) {
                    TextAlign3.left => TextAlign.left,
                    TextAlign3.center => TextAlign.center,
                    TextAlign3.right => TextAlign.right,
                  },
                  style: TextStyle(
                      fontSize: math.max(5, 2.8 * scale),
                      color: AreoleColors.muted),
                ),
              ),
              if (right.isNotEmpty)
                Text(right,
                    style: TextStyle(
                        fontSize: math.max(5, 2.8 * scale),
                        color: AreoleColors.muted)),
            ]),
          );

      Widget chrome(int i, Widget child) => Column(children: [
            if (settings.header && settings.headerText.trim().isNotEmpty)
              band(
                  expandPlaceholders(settings.headerText, map,
                      mapName: mapName, page: i + 1, pages: total),
                  settings.headerAlign),
            Expanded(child: child),
            if (settings.footer || settings.pageNumbers)
              band(
                  settings.footer
                      ? expandPlaceholders(settings.footerText, map,
                          mapName: mapName, page: i + 1, pages: total)
                      : '',
                  settings.footerAlign,
                  right: settings.pageNumbers ? 'Seite ${i + 1} von $total' : ''),
          ]);

      final pages = <Widget>[
        for (final (i, w) in windows.indexed)
          page(
            i,
            chrome(
              i,
              Container(
                decoration: settings.printBorder
                    ? BoxDecoration(
                        border: Border.all(color: AreoleColors.line, width: 0.8))
                    : null,
                child: CustomPaint(
                  size: Size.infinite,
                  painter: VectorScenePainter(
                    settings.printBackground
                        ? scene
                        : VectorScene(
                            bounds: scene.bounds,
                            items: scene.items,
                            background: null,
                          ),
                    window: w,
                  ),
                ),
              ),
            ),
          ),
        for (var j = 0; j < outlinePages; j++)
          page(windows.length + j,
              chrome(windows.length + j, _OutlineSketch(map: map, page: j, scale: scale))),
      ];
      return SingleChildScrollView(
        padding: const EdgeInsets.all(AreoleSpace.l),
        child: Center(
          child: Wrap(
            spacing: gap,
            runSpacing: gap,
            alignment: WrapAlignment.center,
            children: pages,
          ),
        ),
      );
    });
  }
}

/// Gliederungsseite in klein (Überschriften als Text).
class _OutlineSketch extends StatelessWidget {
  const _OutlineSketch({required this.map, required this.page, required this.scale});
  final MindMap map;
  final int page;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final entries = buildOutline(map).skip(page * 38).take(38).toList();
    final fs = math.max(4.0, 3.2 * scale);
    return ClipRect(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final e in entries)
            Padding(
              padding: EdgeInsets.only(
                  left: math.max(0, e.level - 1) * 4 * scale, top: e.level <= 1 ? fs * 0.5 : 0),
              child: Text(
                e.level == 0 ? e.text : '${e.number}  ${e.text}',
                maxLines: 1,
                overflow: TextOverflow.clip,
                style: TextStyle(
                  fontSize: e.level == 0 ? fs * 1.8 : (e.level == 1 ? fs * 1.15 : fs),
                  height: 1.25,
                  fontWeight: e.level <= 1 ? FontWeight.w600 : FontWeight.w400,
                  color: e.level <= 1 ? AreoleColors.ink : AreoleColors.body,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Textausgabe (Markdown, OPML, Text, CSV, HTML-Quelltext) als Vorschau.
class TextOutputPreview extends StatelessWidget {
  const TextOutputPreview({super.key, required this.text, this.monospace = true});
  final String text;
  final bool monospace;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final shown = text.length > 20000 ? '${text.substring(0, 20000)}\n…' : text;
    return Container(
      decoration: BoxDecoration(
        color: p.chromeRaised,
        borderRadius: BorderRadius.circular(AreoleRadius.m),
        border: Border.all(color: p.chromeLine),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AreoleSpace.l),
        child: SelectableText(
          shown,
          style: TextStyle(
            fontFamily: monospace ? 'Consolas' : kAreoleFont,
            fontFamilyFallback: const ['Courier New', 'monospace', kAreoleFont],
            fontSize: 12.5,
            height: 1.45,
            color: p.textBody,
          ),
        ),
      ),
    );
  }
}

/// Word-/HTML-Vorschau: Gliederung als Dokument (Überschriften, Markierungen,
/// Notizen) auf einem Papierbogen.
class DocumentPreview extends StatelessWidget {
  const DocumentPreview({
    super.key,
    required this.map,
    required this.numbering,
    required this.notes,
    required this.markers,
    this.web = false,
  });

  final MindMap map;
  final bool numbering;
  final bool notes;
  final bool markers;
  final bool web;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final outline = buildOutline(map).take(400).toList();
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFFFFFF),
        borderRadius: BorderRadius.circular(web ? AreoleRadius.m : 2),
        border: Border.all(color: p.chromeLine),
        boxShadow: AreoleShadows.topic(p.brightness),
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(36, 28, 28, 28),
        children: [
          for (final e in outline) ...[
            Padding(
              padding: EdgeInsets.only(
                left: math.max(0, e.level - 1) * 16.0,
                top: e.level == 1 ? 12 : 2,
              ),
              child: Text.rich(
                TextSpan(children: [
                  if (web && e.level > 0 && e.topic.children.isNotEmpty)
                    const WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: Padding(
                        padding: EdgeInsets.only(right: 4),
                        child: Icon(Icons.expand_more_rounded,
                            size: 14, color: AreoleColors.muted),
                      ),
                    ),
                  if (numbering && !web && e.number.isNotEmpty)
                    TextSpan(
                        text: '${e.number}  ',
                        style: const TextStyle(color: AreoleColors.muted)),
                  if (markers && e.topic.task.percentage != null)
                    WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 5),
                        child: _Check(e.topic.task.percentage!),
                      ),
                    ),
                  TextSpan(text: e.text),
                  if (markers && e.markersWithoutProgress.isNotEmpty)
                    TextSpan(
                      text: '   ${e.markersWithoutProgress.join(' · ')}',
                      style: const TextStyle(
                          fontSize: 11, color: AreoleColors.muted),
                    ),
                ]),
                style: TextStyle(
                  fontSize: switch (e.level) { 0 => 20, 1 => 15, 2 => 13.5, _ => 12.5 },
                  fontWeight: e.level <= 1 ? FontWeight.w600 : FontWeight.w400,
                  color: e.level == 1 && !web ? AreoleColors.signal : AreoleColors.ink,
                ),
              ),
            ),
            if (notes && e.notes != null)
              Container(
                margin: EdgeInsets.only(
                    left: math.max(0, e.level - 1) * 16.0 + 14, top: 2, bottom: 4),
                padding: const EdgeInsets.only(left: 8),
                decoration: const BoxDecoration(
                  border: Border(
                      left: BorderSide(color: AreoleColors.paleBlue, width: 3)),
                ),
                child: Text(e.notes!,
                    style: const TextStyle(
                        fontSize: 12,
                        fontStyle: FontStyle.italic,
                        color: AreoleColors.body)),
              ),
          ],
        ],
      ),
    );
  }
}

/// CSV-Vorschau als Tabelle (wie in Excel).
class CsvPreview extends StatelessWidget {
  const CsvPreview({super.key, required this.text, this.separator = ';'});
  final String text;
  final String separator;

  /// Einfacher CSV-Leser (Anführungszeichen, verdoppelte "").
  static List<List<String>> parse(String text, String sep) {
    final rows = <List<String>>[];
    var row = <String>[];
    final cell = StringBuffer();
    var quoted = false;
    for (var i = 0; i < text.length; i++) {
      final c = text[i];
      if (quoted) {
        if (c == '"') {
          if (i + 1 < text.length && text[i + 1] == '"') {
            cell.write('"');
            i++;
          } else {
            quoted = false;
          }
        } else {
          cell.write(c);
        }
      } else if (c == '"') {
        quoted = true;
      } else if (c == sep) {
        row.add(cell.toString());
        cell.clear();
      } else if (c == '\n') {
        row.add(cell.toString());
        cell.clear();
        rows.add(row);
        row = <String>[];
      } else if (c != '\r') {
        cell.write(c);
      }
    }
    if (cell.isNotEmpty || row.isNotEmpty) {
      row.add(cell.toString());
      rows.add(row);
    }
    return rows;
  }

  @override
  Widget build(BuildContext context) => RowsPreview(rows: parse(text, separator));
}

/// Tabelle (erste Zeile = Kopf) für CSV-, Excel- und Projekt-Vorschau.
/// Leere Spalten werden ausgeblendet; [indent] = Einzug je Zeile in der
/// ersten Spalte (Gliederung), null = keiner.
class RowsPreview extends StatelessWidget {
  const RowsPreview({super.key, required this.rows, this.indent});
  final List<List<String>> rows;
  final List<int>? indent;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final rows = this.rows.take(300).toList();
    if (rows.isEmpty) return const SizedBox();
    final header = rows.first;
    // Leere Spalten ausblenden (Packlisten haben selten Termine).
    final used = [
      for (var c = 0; c < header.length; c++)
        if (rows.skip(1).any((r) => c < r.length && r[c].trim().isNotEmpty)) c,
    ];
    TextStyle st(bool head) => TextStyle(
          fontSize: 12,
          fontWeight: head ? FontWeight.w600 : FontWeight.w400,
          color: head ? p.text : p.textBody,
          fontFeatures: kTabularFigures,
        );
    return Container(
      decoration: BoxDecoration(
        color: p.chrome,
        borderRadius: BorderRadius.circular(AreoleRadius.m),
        border: Border.all(color: p.chromeLine),
      ),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Table(
            defaultColumnWidth: const IntrinsicColumnWidth(),
            border: TableBorder(
              horizontalInside: BorderSide(color: p.chromeLine, width: 0.6),
            ),
            children: [
              for (final (i, r) in rows.indexed)
                TableRow(
                  decoration: i == 0 ? BoxDecoration(color: p.chromeRaised) : null,
                  children: [
                    for (final c in used)
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                            10 + (c == used.first && i > 0 && indent != null && i - 1 < indent!.length
                                ? 14.0 * indent![i - 1]
                                : 0),
                            6,
                            10,
                            6),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 260),
                          child: Text(c < r.length ? r[c] : '',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: st(i == 0)),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Kästchen wie in Word (☐/☑) bzw. Ring für Zwischenstände.
class _Check extends StatelessWidget {
  const _Check(this.percent);
  final int percent;

  @override
  Widget build(BuildContext context) {
    if (percent > 0 && percent < 100) {
      return Text('$percent %',
          style: const TextStyle(fontSize: 10.5, color: AreoleColors.signal));
    }
    final done = percent >= 100;
    return Icon(
      done ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
      size: 14,
      color: done ? AreoleColors.done : AreoleColors.muted,
    );
  }
}
