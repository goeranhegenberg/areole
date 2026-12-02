// Markdown als `MapFormat` – nur eine dünne Hülle um `MarkdownImport` und
// `MarkdownExport` (die Inhalte pflegen die Markdown-Pakete).

import 'dart:convert';
import 'dart:typed_data';

import '../../model/mind_map.dart';
import '../codec/map_format.dart';
import '../codec/sniff.dart';
import 'markdown_export.dart';
import 'markdown_import.dart';

class MarkdownCodec extends MapFormat {
  const MarkdownCodec();

  @override
  String get id => 'markdown';

  @override
  String get name => 'Markdown';

  @override
  List<String> get extensions => const ['md', 'markdown'];

  @override
  List<String> get mimeTypes => const ['text/markdown'];

  @override
  bool get canRead => true;

  @override
  bool get canWrite => true;

  @override
  Set<MapFeature> get writableFeatures => const {
        MapFeature.structure,
        MapFeature.text,
        MapFeature.notes,
        MapFeature.hyperlinks,
        MapFeature.icons,
        MapFeature.tags,
        MapFeature.progress,
        MapFeature.priority,
      };

  static final _heading = RegExp(r'^#{1,6}\s+\S', multiLine: true);
  static final _item = RegExp(r'^\s*([-*+]|\d+[.)])\s+\S', multiLine: true);

  @override
  double sniff(Uint8List bytes, {String? fileName}) {
    final info = SniffInfo.of(bytes);
    if (!info.isText || info.xmlRoot != null || info.jsonKeys.isNotEmpty) {
      return SniffScore.none;
    }
    final ext = extensionOf(fileName);
    final looks = _heading.hasMatch(info.textHead) || _item.hasMatch(info.textHead);
    if (extensions.contains(ext)) return looks ? 0.9 : 0.7;
    return looks ? SniffScore.likely - 0.1 : SniffScore.none;
  }

  @override
  MindMap read(Uint8List bytes, {String? title, SidecarFiles? sidecars}) =>
      MarkdownImport.import(decodeText(bytes), fallbackTitle: title ?? 'Map');

  @override
  Uint8List write(
    MindMap map, {
    Uint8List? original,
    MapWriteOptions options = const MapWriteOptions(),
  }) =>
      Uint8List.fromList(utf8.encode(MarkdownExport.export(map)));

  /// Verluste per Probe-Rundlauf (hängen vom Text ab, z. B. Zeilenumbrüche
  /// oder Zeichen am Zeilenanfang). Freie Zweige werden Hauptzweige.
  @override
  List<FormatLoss> losses(MindMap map,
          {MapWriteOptions options = const MapWriteOptions()}) =>
      lossesByRoundTrip(this, map,
          shape: floatingAsMainBranches,
          notes: const {MapFeature.floatingTopics: 'werden zu Hauptzweigen'});
}
