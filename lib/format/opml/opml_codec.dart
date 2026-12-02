// OPML als `MapFormat` (Lesen/Schreiben in `opml_format.dart`).

import 'dart:convert';
import 'dart:typed_data';

import '../../model/mind_map.dart';
import '../codec/map_format.dart';
import '../codec/sniff.dart';
import '../textformats/text_extras.dart' show adoptByPosition;
import 'opml_format.dart';

class OpmlCodec extends MapFormat {
  const OpmlCodec();

  @override
  String get id => 'opml';

  @override
  String get name => 'OPML';

  @override
  List<String> get extensions => const ['opml'];

  @override
  List<String> get mimeTypes => const ['text/x-opml', 'application/xml'];

  @override
  bool get canRead => true;

  @override
  bool get canWrite => true;

  @override
  Set<MapFeature> get writableFeatures => const {
        MapFeature.structure,
        MapFeature.text,
        MapFeature.floatingTopics,
        MapFeature.notes,
        MapFeature.hyperlinks,
        MapFeature.progress,
        MapFeature.tags,
        MapFeature.collapsed,
      };

  /// OPML vergibt beim Lesen neue IDs: Quellen (unbekannte Attribute) über
  /// die Lage im Baum übernehmen.
  @override
  void adopt(MindMap target, Uint8List written) =>
      adoptByPosition(target, read(written));

  @override
  double sniff(Uint8List bytes, {String? fileName}) =>
      SniffInfo.of(bytes).xmlRoot == 'opml' ? SniffScore.certain : SniffScore.none;

  @override
  MindMap read(Uint8List bytes, {String? title, SidecarFiles? sidecars}) =>
      OpmlFormat.import(decodeText(bytes), fallbackTitle: title ?? 'OPML');

  @override
  Uint8List write(
    MindMap map, {
    Uint8List? original,
    MapWriteOptions options = const MapWriteOptions(),
  }) =>
      Uint8List.fromList(utf8.encode(OpmlFormat.export(map)));

  /// Verluste per Probe-Rundlauf (z. B. Notiz-Formatierung, Termine).
  @override
  List<FormatLoss> losses(MindMap map,
          {MapWriteOptions options = const MapWriteOptions()}) =>
      lossesByRoundTrip(this, map);
}
