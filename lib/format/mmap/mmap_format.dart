// .mmap (Mindmap des Referenzprogramms) und seine Vorlagen (.mmat) bzw.
// Map-Teile (.mmmp) als `MapFormat`. Lesen und Schreiben selbst erledigen
// `MmapReader`/`MmapWriter` (verlustfrei, byte-gleich bei unveränderten Maps);
// Sperre, Sicherung und atomares Speichern auf dem Desktop `MmapFile`.

import 'dart:typed_data';

import '../../model/mind_map.dart';
import '../codec/map_format.dart';
import '../codec/sniff.dart';
import 'format_ids.dart';
import 'mmap_package.dart';
import 'mmap_reader.dart';
import 'mmap_writer.dart';

/// Wurzel von `Document.xml` (lokaler Name) oder null.
String? _documentRoot(Uint8List bytes) {
  final info = SniffInfo.of(bytes);
  if (!info.zipNames.contains(MmapPackage.documentEntry)) return null;
  return rootElementName(
      info.zipText(MmapPackage.documentEntry, max: 4096) ?? '');
}

class MmapFormat extends MapFormat {
  const MmapFormat();

  @override
  String get id => 'mmap';

  @override
  String get name => 'Mindmap';

  @override
  List<String> get extensions => const ['mmap'];

  @override
  List<String> get mimeTypes => const [mmapMimeType];

  @override
  bool get canRead => true;

  @override
  bool get canWrite => true;

  @override
  Set<MapFeature> get writableFeatures => MapFeature.all;

  @override
  double sniff(Uint8List bytes, {String? fileName}) {
    if (!SniffInfo.of(bytes).isZip) return SniffScore.none;
    return switch (_documentRoot(bytes)) {
      null => SniffScore.none,
      'Map' => SniffScore.certain,
      // Vorlage/Map-Teil: lesbar, gehört aber zu [MmapTemplateFormat].
      'MapTemplate' || 'MapPart' => 0.4,
      _ => 0.5,
    };
  }

  @override
  MindMap read(Uint8List bytes, {String? title, SidecarFiles? sidecars}) => MmapReader.read(bytes);

  @override
  Uint8List write(
    MindMap map, {
    Uint8List? original,
    MapWriteOptions options = const MapWriteOptions(),
  }) =>
      MmapWriter.write(
        map,
        MmapWriteOptions(
          previewPng: options.previewPng,
          userName: options.userName,
          userEmail: options.userEmail,
          now: options.now,
        ),
      );

  @override
  void adopt(MindMap target, Uint8List written) =>
      MmapReader.adoptSources(target, MmapReader.read(written));
}

/// Vorlagen (.mmat) und Map-Teile (.mmmp): nur lesen, öffnen als neue Map.
class MmapTemplateFormat extends MapFormat {
  const MmapTemplateFormat();

  @override
  String get id => 'mmat';

  @override
  String get name => 'Mindmap-Vorlage';

  @override
  List<String> get extensions => const ['mmat', 'mmmp'];

  @override
  List<String> get mimeTypes => const ['application/octet-stream'];

  @override
  bool get canRead => true;

  @override
  bool get canWrite => false;

  @override
  Set<MapFeature> get writableFeatures => const {};

  @override
  String? get saveHint => 'Vorlagen öffnen als neue Map – zum Behalten als '
      '.areole oder .mmap speichern.';

  @override
  double sniff(Uint8List bytes, {String? fileName}) {
    if (!SniffInfo.of(bytes).isZip) return SniffScore.none;
    return switch (_documentRoot(bytes)) {
      'MapTemplate' || 'MapPart' => SniffScore.certain,
      _ => SniffScore.none,
    };
  }

  @override
  MindMap read(Uint8List bytes, {String? title, SidecarFiles? sidecars}) => MmapReader.read(bytes);

  @override
  Uint8List write(
    MindMap map, {
    Uint8List? original,
    MapWriteOptions options = const MapWriteOptions(),
  }) =>
      throw UnsupportedFormatException(
          'Vorlagen speichert Areole nicht – bitte als .areole oder .mmap '
          'speichern.');
}
