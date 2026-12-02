// PlantUML-Mindmap (`@startmindmap` … `@endmindmap`) als `MapFormat`.
// Lesen/Schreiben in `plantuml_codec.dart`, Zusatzdaten-Kommentare in
// `text_extras.dart`. Notizen: `docs/formats/textformats.md`.

import 'dart:convert';
import 'dart:typed_data';

import '../../model/mind_map.dart';
import '../codec/map_format.dart';
import '../codec/sniff.dart';
import 'plantuml_codec.dart';
import 'text_extras.dart';

class PlantumlFormat extends MapFormat {
  /// [areoleComments]: Zusatzdaten als `' areole: …` mitschreiben (Standard).
  const PlantumlFormat({this.areoleComments = true});

  final bool areoleComments;

  @override
  String get id => 'plantuml';

  @override
  String get name => 'PlantUML-Mindmap';

  @override
  List<String> get extensions => const ['puml', 'plantuml'];

  @override
  List<String> get mimeTypes => const ['text/vnd.plantuml'];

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
          MapFeature.floatingTopics,
          MapFeature.shapes,
          MapFeature.icons,
          MapFeature.textFormatting,
          MapFeature.hyperlinks,
          MapFeature.colors,
          MapFeature.positions,
          MapFeature.metadata,
        };

  @override
  double sniff(Uint8List bytes, {String? fileName}) {
    final info = SniffInfo.of(bytes);
    if (!info.isText) return SniffScore.none;
    return info.firstLine.toLowerCase().startsWith('@startmindmap')
        ? SniffScore.certain
        : SniffScore.none;
  }

  @override
  MindMap read(Uint8List bytes, {String? title, SidecarFiles? sidecars}) =>
      PlantumlReader(fallbackTitle: title ?? 'Map').read(decodeText(bytes));

  @override
  Uint8List write(
    MindMap map, {
    Uint8List? original,
    MapWriteOptions options = const MapWriteOptions(),
  }) =>
      Uint8List.fromList(
          utf8.encode(PlantumlWriter(extras: _extras(options)).write(map)));

  /// Verluste per Probe-Rundlauf (hängen vom Inhalt ab).
  @override
  List<FormatLoss> losses(MindMap map,
          {MapWriteOptions options = const MapWriteOptions()}) {
    return lossesByRoundTrip(
      _extras(options) ? this : const PlantumlFormat(areoleComments: false),
      map,
      notes: {
        MapFeature.images: 'Bilddaten trägt PlantUML nicht',
        MapFeature.attachments: 'Dateien trägt PlantUML nicht',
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
