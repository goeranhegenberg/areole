// Mermaid-Mindmap (`mindmap` …) als `MapFormat`. Lesen/Schreiben in
// `mermaid_codec.dart`, Zusatzdaten-Kommentare in `text_extras.dart`.
// Notizen: `docs/formats/textformats.md`.

import 'dart:convert';
import 'dart:typed_data';

import '../../model/mind_map.dart';
import '../codec/map_format.dart';
import '../codec/sniff.dart';
import 'mermaid_codec.dart';
import 'text_extras.dart';

class MermaidFormat extends MapFormat {
  /// [areoleComments]: Zusatzdaten als `%% areole: …` mitschreiben (Standard),
  /// damit ein Rundlauf Areole → Mermaid → Areole fast alles erhält.
  const MermaidFormat({this.areoleComments = true});

  final bool areoleComments;

  @override
  String get id => 'mermaid';

  @override
  String get name => 'Mermaid-Mindmap';

  @override
  List<String> get extensions => const ['mmd', 'mermaid'];

  @override
  List<String> get mimeTypes => const ['text/vnd.mermaid'];

  @override
  bool get canRead => true;

  @override
  bool get canWrite => true;

  @override
  Set<MapFeature> get writableFeatures => areoleComments
      ? (MapFeature.all..removeAll({MapFeature.images, MapFeature.attachments}))
      : const {
          MapFeature.structure,
          MapFeature.text,
          MapFeature.shapes,
          MapFeature.icons,
          MapFeature.textFormatting,
          MapFeature.metadata,
        };

  @override
  double sniff(Uint8List bytes, {String? fileName}) {
    final info = SniffInfo.of(bytes);
    if (!info.isText) return SniffScore.none;
    final lines = info.textHead.split('\n');
    var i = 0;
    while (i < lines.length && lines[i].trim().isEmpty) {
      i++;
    }
    // YAML-Kopf (`---` … `---`) überspringen.
    if (i < lines.length && lines[i].trim() == '---') {
      final end = lines.indexWhere((l) => l.trim() == '---', i + 1);
      if (end < 0) return SniffScore.none;
      i = end + 1;
    }
    for (; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty || line.startsWith('%%')) continue;
      return RegExp(r'^mindmap\b', caseSensitive: false).hasMatch(line)
          ? 0.95
          : SniffScore.none;
    }
    return SniffScore.none;
  }

  @override
  MindMap read(Uint8List bytes, {String? title, SidecarFiles? sidecars}) =>
      MermaidReader(fallbackTitle: title ?? 'Map').read(decodeText(bytes));

  @override
  Uint8List write(
    MindMap map, {
    Uint8List? original,
    MapWriteOptions options = const MapWriteOptions(),
  }) =>
      Uint8List.fromList(
          utf8.encode(MermaidWriter(extras: _extras(options)).write(map)));

  /// Verluste per Probe-Rundlauf (hängen vom Inhalt ab).
  @override
  List<FormatLoss> losses(MindMap map,
          {MapWriteOptions options = const MapWriteOptions()}) {
    final extras = _extras(options);
    return lossesByRoundTrip(
      extras ? this : const MermaidFormat(areoleComments: false),
      map,
      shape: extras ? null : floatingAsMainBranches,
      notes: {
        MapFeature.images: 'Bilddaten trägt Mermaid nicht',
        MapFeature.attachments: 'Dateien trägt Mermaid nicht',
        if (!extras) MapFeature.floatingTopics: 'werden zu Hauptzweigen',
      },
    );
  }

  @override
  bool get hasTextExtras => areoleComments;

  /// Zusatzdaten mitschreiben? Nur, wenn das Format sie trägt und der
  /// Schreibvorgang sie nicht abschaltet.
  bool _extras(MapWriteOptions options) => areoleComments && options.textExtras;

  /// Text-Formate vergeben neue IDs: Quellen über die Lage im Baum übernehmen.
  @override
  void adopt(MindMap target, Uint8List written) =>
      adoptByPosition(target, read(written));
}
