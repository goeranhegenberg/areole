// PDF-Export und Druckvorlage: Map als Vektorgrafik (eine Seite oder auf
// mehrere Seiten gekachelt), optional gefolgt von der Gliederung mit Notizen.
// Kopf-/Fußzeilen und Seitenzahlen wie in der Seiteneinrichtung.

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../design/tokens.dart';
import '../../model/mind_map.dart';
import '../../render/vector/pdf_scene.dart';
import '../../render/vector/vector_scene.dart';
import 'outline_model.dart';
import 'print_settings.dart';

PdfColor _pc(int argb) => PdfColor.fromInt(argb);

final _ink = _pc(AreoleColors.ink.toARGB32());
final _body = _pc(AreoleColors.body.toARGB32());
final _muted = _pc(AreoleColors.muted.toARGB32());
final _line = _pc(AreoleColors.line.toARGB32());
final _signal = _pc(AreoleColors.signal.toARGB32());
final _pale = _pc(AreoleColors.paleBlue.toARGB32());

class PdfExport {
  PdfExport._();

  /// Baut das PDF. [scene] ist die Map als Vektorszene (aus dem Layout);
  /// [mapName] erscheint in Kopf-/Fußzeile und Metadaten.
  static Future<Uint8List> build({
    required MindMap map,
    required VectorScene scene,
    required PrintSettings settings,
    required PdfFontSet fonts,
    String? mapName,
    DateTime? now,
  }) async {
    final name = mapName ?? map.root.text;
    // Schriften der Zweige (Segoe UI …) vorab laden – `paint` ist synchron.
    await fonts.prepare([scene]);
    final doc = pw.Document(
      title: name,
      author: map.metadata.displayAuthor,
      creator: 'Areole Mindmap',
      producer: 'Areole Mindmap',
      theme: fonts.theme,
    );
    final mm = PdfPageFormat.mm;
    final margin = settings.marginMm * mm;

    pw.Widget? header(pw.Context c) =>
        settings.header && settings.headerText.trim().isNotEmpty
        ? _band(
            expandPlaceholders(
              settings.headerText,
              map,
              mapName: name,
              page: c.pageNumber,
              pages: c.pagesCount,
              now: now,
            ),
            settings.headerAlign,
            fonts,
            top: true,
          )
        : null;

    pw.Widget? footer(pw.Context c) {
      final text = settings.footer
          ? expandPlaceholders(
              settings.footerText,
              map,
              mapName: name,
              page: c.pageNumber,
              pages: c.pagesCount,
              now: now,
            )
          : '';
      final pageNo = settings.pageNumbers
          ? 'Seite ${c.pageNumber} von ${c.pagesCount}'
          : '';
      if (text.isEmpty && pageNo.isEmpty) return null;
      return _band(text, settings.footerAlign, fonts, right: pageNo);
    }

    if (settings.includeMap) {
      final pages = PageLayout(scene, settings);
      final (wMm, hMm) = pages.pageMm;
      final format = PdfPageFormat(wMm * mm, hMm * mm, marginAll: margin);
      // Gleiche Ausschnitte wie in der Vorschau (Druckdialog).
      for (final window in pages.windows()) {
        doc.addPage(
          pw.Page(
            pageFormat: format,
            build: (ctx) {
              final map = PdfSceneWidget(
                scene: scene,
                fonts: fonts,
                window: window,
                drawBackground: settings.printBackground,
              );
              return pw.Column(
                children: [
                  if (header(ctx) != null) header(ctx)!,
                  pw.Expanded(
                    child: settings.printBorder
                        ? pw.Container(
                            decoration: pw.BoxDecoration(
                              border: pw.Border.all(color: _line, width: 0.8),
                            ),
                            child: map,
                          )
                        : map,
                  ),
                  if (footer(ctx) != null) footer(ctx)!,
                ],
              );
            },
          ),
        );
      }
    }

    if (settings.includeOutline) {
      final outline = buildOutline(map);
      final (wMm, hMm) = (settings.paper.widthMm, settings.paper.heightMm);
      doc.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat(
            wMm * mm,
            hMm * mm,
            marginAll: margin < 12 * mm ? 15 * mm : margin,
          ),
          maxPages: 2000,
          header: (c) => header(c) ?? pw.SizedBox(),
          footer: (c) => footer(c) ?? pw.SizedBox(),
          build: (c) => [
            for (final e in outline) ..._entry(e, settings.includeNotes, fonts),
          ],
        ),
      );
    }
    return doc.save();
  }

  static List<pw.Widget> _entry(OutlineEntry e, bool notes, PdfFontSet fonts) {
    final indent = (e.level - 1).clamp(0, 8) * 14.0;
    final widgets = <pw.Widget>[];
    if (e.level == 0) {
      widgets.add(
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 10),
          child: pw.Text(
            e.text,
            style: pw.TextStyle(font: fonts.bold, fontSize: 20, color: _ink),
          ),
        ),
      );
    } else {
      final size = switch (e.level) {
        1 => 14.0,
        2 => 12.0,
        _ => 10.5,
      };
      final pct = e.topic.task.percentage;
      widgets.add(
        pw.Padding(
          padding: pw.EdgeInsets.only(left: indent, top: e.level == 1 ? 10 : 3),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              if (pct != null)
                pw.Padding(
                  padding: const pw.EdgeInsets.only(right: 5, top: 2),
                  child: _ring(pct, size * 0.8),
                ),
              pw.Expanded(
                child: pw.RichText(
                  text: pw.TextSpan(
                    style: pw.TextStyle(fontSize: size),
                    children: [
                      if (e.number.isNotEmpty)
                        pw.TextSpan(
                          text: '${e.number}  ',
                          style: pw.TextStyle(
                            font: fonts.medium,
                            color: _muted,
                          ),
                        ),
                      pw.TextSpan(
                        text: e.text,
                        style: pw.TextStyle(
                          font: e.level == 1 ? fonts.semiBold : fonts.regular,
                          color: pct == 100
                              ? _muted
                              : (e.level == 1 ? _ink : _body),
                        ),
                      ),
                      for (final m in e.markersWithoutProgress.where(
                        (m) => !m.endsWith('%') && m != 'erledigt',
                      ))
                        pw.TextSpan(
                          text: '   $m',
                          style: pw.TextStyle(
                            font: fonts.regular,
                            fontSize: size * 0.75,
                            color: _signal,
                          ),
                        ),
                    ],
                  ),
                  textAlign: pw.TextAlign.left,
                ),
              ),
            ],
          ),
        ),
      );
    }
    final n = notes ? e.notes : null;
    if (n != null) {
      widgets.add(
        pw.Container(
          margin: pw.EdgeInsets.only(left: indent + 14, top: 2, bottom: 4),
          padding: const pw.EdgeInsets.fromLTRB(8, 3, 6, 3),
          decoration: pw.BoxDecoration(
            border: pw.Border(left: pw.BorderSide(color: _pale, width: 2.5)),
          ),
          child: pw.Text(
            n,
            style: pw.TextStyle(
              font: fonts.italic,
              fontSize: 9.5,
              color: _body,
            ),
          ),
        ),
      );
    }
    return widgets;
  }

  static pw.Widget _ring(int pct, double size) => pw.CustomPaint(
    size: PdfPoint(size, size),
    painter: (g, s) {
      final r = s.x / 2;
      if (pct >= 100) {
        g
          ..setFillColor(_pc(AreoleColors.done.toARGB32()))
          ..drawEllipse(r, r, r, r)
          ..fillPath();
        return;
      }
      g
        ..setStrokeColor(_line)
        ..setLineWidth(r * 0.3)
        ..drawEllipse(r, r, r * 0.8, r * 0.8)
        ..strokePath();
      if (pct > 0) {
        // Tortenstück ab 12 Uhr im Uhrzeigersinn (PDF: y nach oben).
        final end = pct / 100 * 2 * math.pi;
        g
          ..setFillColor(_signal)
          ..moveTo(r, r);
        for (var i = 0; i <= 48; i++) {
          final a = end * i / 48;
          g.lineTo(r + r * math.sin(a), r + r * math.cos(a));
        }
        g
          ..closePath()
          ..fillPath();
      }
    },
  );

  static pw.Widget _band(
    String text,
    TextAlign3 align,
    PdfFontSet fonts, {
    bool top = false,
    String right = '',
  }) {
    final style = pw.TextStyle(font: fonts.regular, fontSize: 8, color: _muted);
    final main = pw.Text(text, style: style, maxLines: 1);
    return pw.Container(
      height: 18,
      alignment: top ? pw.Alignment.topCenter : pw.Alignment.bottomCenter,
      child: pw.Row(
        children: [
          pw.Expanded(
            child: pw.Align(
              alignment: switch (align) {
                TextAlign3.left => pw.Alignment.centerLeft,
                TextAlign3.center => pw.Alignment.center,
                TextAlign3.right => pw.Alignment.centerRight,
              },
              child: main,
            ),
          ),
          if (right.isNotEmpty) pw.Text(right, style: style),
        ],
      ),
    );
  }
}
