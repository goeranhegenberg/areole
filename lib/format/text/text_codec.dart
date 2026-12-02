// Eingerückter Text als `MapFormat` (Lesen/Schreiben in `indented_text.dart`).

import 'dart:convert';
import 'dart:typed_data';

import '../../model/mind_map.dart';
import '../codec/map_format.dart';
import '../codec/sniff.dart';
import 'indented_text.dart';

class TextCodec extends MapFormat {
  const TextCodec();

  @override
  String get id => 'text';

  @override
  String get name => 'Text (eingerückt)';

  @override
  String get label => 'Text, eingerückt (.txt)';

  @override
  List<String> get extensions => const ['txt'];

  @override
  List<String> get mimeTypes => const ['text/plain'];

  @override
  bool get canRead => true;

  @override
  bool get canWrite => true;

  @override
  Set<MapFeature> get writableFeatures =>
      const {MapFeature.structure, MapFeature.text};

  @override
  double sniff(Uint8List bytes, {String? fileName}) {
    final info = SniffInfo.of(bytes);
    if (!info.isText) return SniffScore.none;
    if (extensions.contains(extensionOf(fileName))) return 0.7;
    return 0.1;
  }

  @override
  MindMap read(Uint8List bytes, {String? title, SidecarFiles? sidecars}) =>
      IndentedText.import(decodeText(bytes), fallbackTitle: title ?? 'Map');

  @override
  Uint8List write(
    MindMap map, {
    Uint8List? original,
    MapWriteOptions options = const MapWriteOptions(),
  }) =>
      Uint8List.fromList(utf8.encode(IndentedText.export(map)));

  /// Verluste per Probe-Rundlauf (hängen vom Text ab, z. B. Zeilenumbrüche
  /// oder Zeichen am Zeilenanfang). Freie Zweige werden Hauptzweige.
  @override
  List<FormatLoss> losses(MindMap map,
          {MapWriteOptions options = const MapWriteOptions()}) =>
      lossesByRoundTrip(this, map,
          shape: floatingAsMainBranches,
          notes: const {MapFeature.floatingTopics: 'werden zu Hauptzweigen'});
}
