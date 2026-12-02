// Platzhalter für ein Format, dessen Paket noch nicht umgesetzt ist.
//
// Die Registry kennt das Format schon (ID, Name, Endungen, MIME-Typen,
// Erkennung am Inhalt) – „Öffnen" meldet dann verständlich, dass es noch
// nicht geht, statt „unbekannte Datei". Das Format-Paket ersetzt in seiner
// Datei `extends PlannedFormat` durch `extends MapFormat` und setzt
// `canRead`/`canWrite`, `read`, `write`, `writableFeatures` (und ggf.
// `losses`) um. Sonst ändert sich nichts (keine gemeinsame Datei).

import 'dart:typed_data';

import '../../model/mind_map.dart';
import 'map_format.dart';

abstract class PlannedFormat extends MapFormat {
  const PlannedFormat();

  /// Was der Nutzer bis dahin tun kann (z. B. „im Originalprogramm als OPML
  /// exportieren").
  String get workaround =>
      'Bis dahin im Originalprogramm als OPML oder Markdown exportieren – '
      'beides öffnet Areole.';

  String get _notYet =>
      '$name-Dateien (.${extensions.first}) kann diese Areole-Version noch '
      'nicht öffnen. $workaround';

  @override
  bool get canRead => false;

  @override
  bool get canWrite => false;

  @override
  Set<MapFeature> get writableFeatures => const {};

  @override
  MindMap read(Uint8List bytes, {String? title, SidecarFiles? sidecars}) =>
      throw UnsupportedFormatException(_notYet);

  @override
  Uint8List write(
    MindMap map, {
    Uint8List? original,
    MapWriteOptions options = const MapWriteOptions(),
  }) =>
      throw UnsupportedFormatException(
          'Speichern als $name (.${extensions.first}) gibt es in dieser '
          'Areole-Version noch nicht.');
}
