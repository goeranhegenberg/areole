// JSON Canvas / Obsidian (.canvas): Spezifikation 1.0 (jsoncanvas.org, MIT).
//
// JSON mit `nodes` (Text, Datei, Link, Gruppe; absolute Positionen) und
// `edges`. Lesen: canvas_reader.dart (Baum aus dem Graphen über
// tree_from_graph.dart), Schreiben: canvas_writer.dart (Areole-Anordnung,
// Zusatzdaten in `"areole"`-Feldern). Notizen: `docs/formats/canvas.md`.

import 'dart:convert';
import 'dart:typed_data';

import '../../model/mind_map.dart';
import '../codec/map_format.dart';
import '../codec/sniff.dart';
import 'canvas_reader.dart';
import 'canvas_source.dart';
import 'canvas_writer.dart';

export 'canvas_source.dart' show CanvasFileResolver, withCanvasFiles;

class CanvasFormat extends MapFormat {
  const CanvasFormat();

  @override
  String get id => canvasFormatId;

  @override
  String get name => 'JSON Canvas';

  @override
  List<String> get extensions => const ['canvas'];

  @override
  List<String> get mimeTypes => const ['application/json'];

  @override
  bool get canRead => true;

  @override
  bool get canWrite => true;

  /// Alles außer Bildern eigener Symbole und dem Hintergrundbild: Was
  /// Obsidian nicht zeigt (Symbole, Aufgaben, Eigenschaften, Formen …),
  /// steht in den `"areole"`-Zusatzfeldern, die Obsidian beim Speichern
  /// behält.
  @override
  Set<MapFeature> get writableFeatures => MapFeature.all
      .difference({MapFeature.customIcons, MapFeature.backgroundImage});

  @override
  double sniff(Uint8List bytes, {String? fileName}) {
    final info = SniffInfo.of(bytes);
    final keys = info.jsonKeys;
    if (!keys.contains('nodes')) return SniffScore.none;
    final byName = extensions.contains(extensionOf(fileName));
    try {
      final doc = jsonDecode(decodeText(bytes));
      final nodes = doc is Map ? doc['nodes'] : null;
      final edges = doc is Map ? doc['edges'] : null;
      final looksRight = nodes is List &&
          (edges == null || edges is List) &&
          nodes.take(20).every((n) =>
              n is Map && n['id'] is String && n['type'] is String && n['x'] is num);
      if (looksRight && (nodes.isNotEmpty || byName || keys.contains('edges'))) {
        return SniffScore.certain;
      }
    } on FormatException {
      return SniffScore.none;
    }
    return byName ? 0.4 : 0.3;
  }

  @override
  MindMap read(Uint8List bytes, {String? title, SidecarFiles? sidecars}) =>
      readCanvas(bytes, title: title, files: currentCanvasFiles);

  @override
  Uint8List write(
    MindMap map, {
    Uint8List? original,
    MapWriteOptions options = const MapWriteOptions(),
  }) =>
      writeCanvas(map);

  /// Was die Datei trägt, Areole aber nur roh erhält (Gruppen, die keinen
  /// einzelnen Teilbaum umschließen, unbekannte Knoten, Kanten zu Gruppen),
  /// und Datei-Knoten, deren Datei nicht erreichbar war (ohne Vault, z. B.
  /// Android und Web: sie erscheinen als Link).
  @override
  List<String> openNotes(MindMap map) {
    final doc = sourceOf(map.source, canvasFormatId);
    if (doc is! CanvasDocSource) return const [];
    final groups = doc.otherNodes.where((n) => n.$2['type'] == 'group').length;
    final others = doc.otherNodes.length - groups;
    final edges = doc.otherEdges.length;
    var unresolved = 0;
    for (final t in map.allTopicsDeep) {
      final s = sourceOf(t.source, canvasFormatId);
      if (s is! CanvasTopicSource || s.node['type'] != 'file') continue;
      final path = s.node['file'];
      if (path is String && path.toLowerCase().endsWith('.md')) continue;
      if (t.image == null && t.attachments.isEmpty) unresolved++;
    }
    String kept(int c, String one, String many) => c == 1
        ? '1 $one bleibt erhalten, wird aber nicht angezeigt'
        : '$c $many bleiben erhalten, werden aber nicht angezeigt';
    return [
      if (groups > 0) kept(groups, 'Gruppe', 'Gruppen'),
      if (others > 0) kept(others, 'weiterer Knoten', 'weitere Knoten'),
      if (edges > 0) kept(edges, 'weitere Kante', 'weitere Kanten'),
      if (unresolved == 1)
        '1 Datei-Knoten erscheint als Link (Datei im Vault nicht gefunden)',
      if (unresolved > 1)
        '$unresolved Datei-Knoten erscheinen als Link (Dateien im Vault nicht '
            'gefunden)',
    ];
  }

  /// Quellen übernehmen, den Medienspeicher aber behalten (Bilder aus
  /// `file`-Knoten kommen beim erneuten Lesen ohne Auflöser nicht mit).
  @override
  void adopt(MindMap target, Uint8List written) {
    final media = target.package;
    adoptByIds(target, read(written));
    target.package = media ?? target.package;
  }
}
