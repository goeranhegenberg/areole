// PowerPoint-Export (.pptx) wie „Exportieren → Microsoft PowerPoint" der
// Referenz: Titelfolie mit dem Hauptthema, optional die ganze Map als Grafik,
// dann je Zweig bis zur Folientiefe eine Folie mit den Unterzweigen als
// Aufzählung (optional mit Zweig-Grafik daneben), Notizen als
// Sprechernotizen, Links am Titel, Foliennummern. Ohne Office erzeugt.

import 'dart:typed_data';

import '../../format/office/pptx_writer.dart';
import '../../model/mind_map.dart';
import 'outline_model.dart';

class PptxOptions {
  const PptxOptions({
    this.slideDepth = 1,
    this.bulletDepth = 2,
    this.mapOverview = true,
    this.branchImages = false,
    this.speakerNotes = true,
    this.slideNumbers = true,
    this.markers = true,
    this.links = true,
    this.joinLines = true,
  });

  /// Bis zu welcher Ebene Zweige eine eigene Folie bekommen (1 = Hauptzweige).
  final int slideDepth;

  /// Wie viele Ebenen unter dem Folienzweig als Aufzählung erscheinen.
  final int bulletDepth;

  /// Folie „Übersicht" mit der ganzen Map als Grafik.
  final bool mapOverview;

  /// Neben der Aufzählung den Zweig als Map-Grafik zeigen.
  final bool branchImages;

  /// Zweignotizen als Sprechernotizen (Referenz-Option).
  final bool speakerNotes;
  final bool slideNumbers;

  /// Fortschritt als ☐/☑ vor dem Punkt, Priorität/Symbole/Tags als Text.
  final bool markers;

  /// Zweig-Links am Folientitel.
  final bool links;

  /// Zeilenumbrüche im Zweigtext entfernen (Referenz-Option).
  final bool joinLines;
}

/// Liefert PNG-Bytes einer (Teil-)Map – Anschluss an `renderMapPng`. Die Map
/// kommt als Thunk: Teil-Maps sind Kopien, die nur ein echtes Rendern
/// braucht (die Vorschau im Dialog zeigt einen Platzhalter).
typedef MapPictureRenderer = Future<Uint8List?> Function(MindMap Function() map);

class PptxExport {
  PptxExport._();

  /// Folien der Map (ohne Bilder, wenn [render] fehlt).
  static Future<List<PptxSlide>> slides(
    MindMap map, {
    PptxOptions options = const PptxOptions(),
    String? title,
    MapPictureRenderer? render,
    DateTime? now,
  }) async {
    final o = options;
    String clean(String s) {
      final t = s.trim().isEmpty ? '(ohne Text)' : s.trim();
      return o.joinLines ? t.replaceAll(RegExp(r'\s*\r?\n\s*'), ' ') : t;
    }

    String? notesOf(Topic t) => topicPlainNotes(t);

    String? linkOf(Topic t) {
      final url = t.hyperlink?.url.trim();
      if (!o.links || url == null || url.isEmpty || url.startsWith('#')) return null;
      return url;
    }

    PptxBullet bullet(Topic t, int level) {
      final pct = t.task.percentage;
      final extra = o.markers ? describeMarkers(t, progress: false) : const <String>[];
      final text = extra.isEmpty ? clean(t.text) : '${clean(t.text)}  ·  ${extra.join(' · ')}';
      return PptxBullet(
        text,
        level: level,
        prefix: !o.markers || pct == null ? null : (pct == 100 ? '☑' : '☐'),
        done: o.markers && pct == 100,
      );
    }

    final media = map.media;
    final result = <PptxSlide>[];
    final d = now ?? DateTime.now();
    final author = map.metadata.displayAuthor;
    result.add(PptxSlide(
      kind: PptxSlideKind.title,
      title: clean(title ?? map.root.text),
      subtitle: [?author, formatDate(d)].join('  ·  '),
      link: linkOf(map.root),
      notes: o.speakerNotes ? notesOf(map.root) : null,
    ));
    if (o.mapOverview && render != null) {
      final png = await render(() => map);
      if (png != null) {
        result.add(PptxSlide(title: clean(map.root.text), image: png, imageOnly: true));
      }
    }

    Future<void> visit(Topic t, int depth, List<String> path) async {
      if (t.hidden) return;
      final kids = t.children.where((c) => !c.hidden).toList();
      final bullets = <PptxBullet>[];
      void addBullets(List<Topic> list, int level) {
        for (final c in list) {
          if (c.hidden) continue;
          bullets.add(bullet(c, level));
          // Zweige mit eigener Folie nur als Überschrift aufzählen.
          final ownSlide = depth + 1 <= o.slideDepth && c.children.any((x) => !x.hidden);
          if (level + 1 < o.bulletDepth && !ownSlide) addBullets(c.children, level + 1);
        }
      }

      addBullets(kids, 0);
      Uint8List? image;
      if (t.image != null && media != null) {
        image = media.read(t.image!.binId);
      }
      if (image == null && o.branchImages && render != null && kids.isNotEmpty) {
        image = await render(() => branchMap(map, t));
      }
      final notes = notesOf(t);
      result.add(PptxSlide(
        title: clean(t.text),
        kicker: path.isEmpty ? null : '${path.join(' › ')} ›',
        bullets: bullets,
        // Zweig ohne Unterzweige: Notiz auf der Folie („Titel über Textnotizen").
        body: bullets.isEmpty ? (notes ?? _markerText(t)) : null,
        image: image,
        notes: o.speakerNotes && bullets.isNotEmpty ? notes : null,
        link: linkOf(t),
      ));
      if (depth < o.slideDepth) {
        for (final c in kids) {
          if (c.children.any((x) => !x.hidden)) {
            await visit(c, depth + 1, [...path, clean(t.text)]);
          }
        }
      }
    }

    for (final t in map.root.children) {
      await visit(t, 1, const []);
    }
    for (final f in map.floatingTopics) {
      await visit(f, 1, const []);
    }
    return result;
  }

  static Future<Uint8List> export(
    MindMap map, {
    PptxOptions options = const PptxOptions(),
    String? title,
    MapPictureRenderer? render,
    DateTime? now,
  }) async {
    final name = title ?? map.root.text;
    final s = await slides(map, options: options, title: title, render: render, now: now);
    return PptxWriter.write(s,
        title: name, footer: name, slideNumbers: options.slideNumbers, now: now);
  }

  /// Teil-Map mit [t] als Hauptthema (für die Zweig-Grafik). Design, Medien
  /// und Tag-Farben der Map bleiben.
  static MindMap branchMap(MindMap map, Topic t) {
    final root = t.deepCopy()
      ..offsetX = null
      ..offsetY = null
      ..callouts = [];
    for (final c in root.children) {
      c.offsetX = null;
      c.offsetY = null;
    }
    return MindMap(root: root)
      ..style = map.style?.copy()
      ..designId = map.designId
      ..tagColors = Map.of(map.tagColors)
      ..markerList = map.markerList
      ..backgroundColor = map.backgroundColor
      ..package = map.package;
  }
}

/// Aufgabeninfo/Markierungen eines Zweigs ohne Unterzweige als Folientext.
String? _markerText(Topic t) {
  final m = describeMarkers(t);
  return m.isEmpty ? null : m.join('\n');
}
