// Vorschauen des Export-Dialogs für PowerPoint (Folien als Kacheln),
// Projektdateien (Vorgangsliste) und Pack & Go (Dateiliste).

import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../../format/office/pptx_writer.dart';
import '../../format/project/project_data.dart';
import '../../render/vector/scene_painter.dart';
import '../../render/vector/vector_scene.dart';
import 'outline_model.dart';
import 'pack_and_go.dart';

/// Platzhalter-Bild der Vorschau: die Folie zeigt dort eine Zweig-Grafik.
final previewBranchMarker = Uint8List.fromList(const [0]);

/// Folien als 16:9-Kacheln (Titel, Aufzählung, Bild-Platz), so eingepasst
/// wie in der Datei ([PptxWriter.plan]).
class SlidesPreview extends StatelessWidget {
  const SlidesPreview({super.key, required this.slides, required this.scene});
  final List<PptxSlide> slides;

  /// Ganze Map (für die Übersichtsfolie).
  final VectorScene scene;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final planned = PptxWriter.plan(slides);
    return Column(children: [
      Expanded(
        child: LayoutBuilder(builder: (context, c) {
          final cols = c.maxWidth > 700 ? 3 : (c.maxWidth > 420 ? 2 : 1);
          return GridView.builder(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: cols,
              childAspectRatio: 16 / 9,
              mainAxisSpacing: AreoleSpace.m,
              crossAxisSpacing: AreoleSpace.m,
            ),
            itemCount: planned.length,
            itemBuilder: (context, i) => _SlideCard(slide: planned[i], number: i + 1, scene: scene),
          );
        }),
      ),
      Padding(
        padding: const EdgeInsets.only(top: AreoleSpace.s),
        child: Text('${planned.length} Folien · 16:9',
            style: TextStyle(fontSize: 12, color: p.textMuted, fontFeatures: kTabularFigures)),
      ),
    ]);
  }
}

class _SlideCard extends StatelessWidget {
  const _SlideCard({required this.slide, required this.number, required this.scene});
  final PptxPlannedSlide slide;
  final int number;
  final VectorScene scene;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = slide.source;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: p.chromeLine),
        boxShadow: AreoleShadows.topic(p.brightness),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(builder: (context, c) {
        // Maße wie auf der Folie (13,33 Zoll breit) maßstäblich verkleinert.
        final k = c.maxWidth / 13.333;
        const ink = Color(0xFF101820), body = Color(0xFF2E3338), muted = Color(0xFF6B7378);
        Widget image(Uint8List bytes) => identical(bytes, previewBranchMarker) || s.imageOnly
            ? (s.imageOnly
                ? CustomPaint(painter: VectorScenePainter(scene), size: Size.infinite)
                : Container(
                    decoration: BoxDecoration(
                      color: AreoleColors.signal.withValues(alpha: 0.06),
                      border: Border.all(color: AreoleColors.signal.withValues(alpha: 0.3)),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Icon(Icons.account_tree_outlined, size: 6 * k, color: AreoleColors.signal),
                  ))
            : Image.memory(bytes, fit: BoxFit.contain, errorBuilder: (_, _, _) => const SizedBox());
        if (s.kind == PptxSlideKind.title) {
          return Padding(
            padding: EdgeInsets.fromLTRB(0.6 * k, 2.5 * k, 0.6 * k, 0.4 * k),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(width: 1.2 * k, height: 0.07 * k, color: AreoleColors.signal),
              SizedBox(height: 0.2 * k),
              Text(s.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 0.55 * k, fontWeight: FontWeight.w700, color: ink, height: 1.15)),
              SizedBox(height: 0.15 * k),
              Text(s.subtitle ?? '', style: TextStyle(fontSize: 0.25 * k, color: muted)),
            ]),
          );
        }
        final img = s.image;
        final cols = slide.columns;
        return Stack(children: [
          Positioned(
            left: 0.6 * k,
            right: 0.6 * k,
            top: 0.25 * k,
            height: 1.2 * k,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.end, children: [
              if (s.kicker != null) Text(s.kicker!, maxLines: 1, style: TextStyle(fontSize: 0.17 * k, color: muted)),
              Text(slide.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 0.42 * k, fontWeight: FontWeight.w700, color: ink)),
            ]),
          ),
          Positioned(
              left: 0.6 * k, top: 1.55 * k, width: 0.8 * k, height: 0.05 * k, child: Container(color: AreoleColors.signal)),
          Positioned(
            left: 0.6 * k,
            right: 0.6 * k,
            top: 1.75 * k,
            bottom: 0.65 * k,
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (cols.isNotEmpty)
                for (final col in cols)
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(right: 0.3 * k),
                      child: ClipRect(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          for (final b in col)
                            Padding(
                              padding: EdgeInsets.only(left: 0.35 * k * b.level, top: 0.04 * k),
                              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                // Kästchen als Symbol (☐/☑ fehlen in mancher App-Schrift).
                                b.prefix == null
                                    ? Text(b.level == 0 ? '•  ' : '–  ',
                                        style: TextStyle(
                                            fontSize: 0.28 * k * slide.fontScale, color: AreoleColors.signal))
                                    : Padding(
                                        padding: EdgeInsets.only(right: 0.08 * k, top: 0.02 * k),
                                        child: Icon(
                                            b.done ? Icons.check_box_outlined : Icons.check_box_outline_blank,
                                            size: 0.3 * k * slide.fontScale,
                                            color: b.done ? muted : AreoleColors.signal),
                                      ),
                                Expanded(
                                  child: Text(b.text,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: (b.level == 0 ? 0.3 : 0.26) * k * slide.fontScale,
                                        color: b.done ? muted : (b.level == 0 ? ink : body),
                                        decoration: b.done ? TextDecoration.lineThrough : null,
                                        height: 1.2,
                                      )),
                                ),
                              ]),
                            ),
                        ]),
                      ),
                    ),
                  )
              else if (s.body != null && img == null)
                Expanded(
                  child: Text(s.body!, overflow: TextOverflow.fade, style: TextStyle(fontSize: 0.25 * k, color: body)),
                ),
              if (img != null) Expanded(child: image(img)),
            ]),
          ),
          Positioned(
            right: 0.6 * k,
            bottom: 0.2 * k,
            child: Text('$number', style: TextStyle(fontSize: 0.16 * k, color: muted)),
          ),
        ]);
      }),
    );
  }
}

/// Zeilen der Projekt-Vorschau (Kopf + Vorgänge) und Einzug je Zeile.
(List<List<String>>, List<int>) projectRows(ProjectData data) {
  String dur(int? m) {
    if (m == null) return '';
    final d = m / 480;
    return d == d.roundToDouble() ? '${d.toInt()} T' : '${(m / 60).toStringAsFixed(1).replaceAll('.', ',')} h';
  }

  final ids = {for (var i = 0; i < data.tasks.length; i++) data.tasks[i].uid: i + 1};
  return (
    [
      ['Nr.', 'Vorgang', 'Anfang', 'Ende', 'Dauer', '% Abg.', 'Vorgänger', 'Ressourcen'],
      for (var i = 0; i < data.tasks.length; i++)
        () {
          final t = data.tasks[i];
          return [
            '${i + 1}',
            t.milestone ? '◆ ${t.name}' : t.name,
            t.start == null ? '' : formatDate(t.start!),
            t.finish == null ? '' : formatDate(t.finish!),
            dur(t.durationMinutes),
            t.percentComplete == null ? '' : '${t.percentComplete} %',
            t.predecessors
                .map((l) => '${ids[l.predecessorUid]}${l.type == ProjectLinkType.finishToStart ? '' : l.type.mpx}')
                .join('; '),
            t.resources.join(', '),
          ];
        }(),
    ],
    [for (final t in data.tasks) t.outlineLevel - 1],
  );
}

/// Pack & Go: was ins ZIP kommt.
class PackPreview extends StatelessWidget {
  const PackPreview({super.key, required this.mapFileName, required this.links});
  final String mapFileName;
  final Future<List<PackLink>> links;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    String size(int? b) => b == null
        ? 'nicht gefunden'
        : b < 1024
            ? '$b B'
            : b < 1024 * 1024
                ? '${(b / 1024).toStringAsFixed(0)} KB'
                : '${(b / 1024 / 1024).toStringAsFixed(1).replaceAll('.', ',')} MB';
    Widget row(IconData icon, String name, String detail, {bool warn = false, int indent = 0}) => Padding(
          padding: EdgeInsets.only(left: 20.0 * indent, top: 5, bottom: 5),
          child: Row(children: [
            Icon(icon, size: 17, color: warn ? AreoleColors.warning : p.textMuted),
            const SizedBox(width: 8),
            Expanded(child: Text(name, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: p.text))),
            Text(detail,
                style: TextStyle(fontSize: 12, color: warn ? AreoleColors.warning : p.textMuted, fontFeatures: kTabularFigures)),
          ]),
        );
    return Container(
      decoration: BoxDecoration(
        color: p.chrome,
        borderRadius: BorderRadius.circular(AreoleRadius.m),
        border: Border.all(color: p.chromeLine),
      ),
      padding: const EdgeInsets.all(AreoleSpace.l),
      child: FutureBuilder<List<PackLink>>(
        future: links,
        builder: (context, s) {
          if (!s.hasData) return const Center(child: CircularProgressIndicator());
          final list = s.data!;
          final missing = list.where((l) => l.size == null).length;
          return ListView(children: [
            row(Icons.folder_zip_outlined, '${mapFileName.replaceFirst(RegExp(r'\.[^.]+$'), '')}.zip', ''),
            row(Icons.account_tree_outlined, mapFileName, 'Map', indent: 1),
            if (list.isNotEmpty) row(Icons.folder_outlined, packLinkedFolder, '${list.length - missing}', indent: 1),
            for (final l in list)
              row(l.size == null ? Icons.link_off_rounded : Icons.insert_drive_file_outlined, l.zipName, size(l.size),
                  warn: l.size == null, indent: 2),
            row(Icons.description_outlined, 'Lies mich.txt', '', indent: 1),
            const SizedBox(height: AreoleSpace.m),
            Text(
              list.isEmpty
                  ? 'Die Map verweist auf keine lokalen Dateien – das Paket enthält nur die Map.'
                  : missing == 0
                      ? 'Alle verknüpften Dateien werden mitgepackt; die Links zeigen danach in den Ordner „$packLinkedFolder".'
                      : '$missing verknüpfte Dateien fehlen – ihre Links bleiben unverändert.',
              style: TextStyle(fontSize: 12.5, color: p.textMuted, height: 1.4),
            ),
          ]);
        },
      ),
    );
  }
}
