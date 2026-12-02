// XMind (.xmind) – lesen und schreiben.
//
// - Neu (XMind 2020 bis 27.x): ZIP mit `content.json` (Blätter),
//   `metadata.json` (Datenstruktur-Version 2 bzw. ab XMind 26.02 3),
//   `manifest.json`, `resources/`. Lesen und Schreiben; beim Zurückspeichern
//   bleibt die Version der Quelle, neue Dateien bekommen Version 2.
// - Alt (XMind 8): ZIP mit `content.xml`, nur lesen (gespeichert wird neu).
// - Verschlüsselte Dateien werden mit klarer Meldung abgelehnt.
//
// Abbildung und Eigenheiten: `docs/formats/xmind.md`. Was XMind nicht kennt,
// steht unsichtbar in `extensions` (Anbieter `com.intsode.areole`) – deshalb
// geht beim Rundlauf nichts verloren. Reines Dart.

import 'dart:typed_data';

import '../../model/mind_map.dart';
import '../codec/map_format.dart';
import '../codec/sniff.dart';
import 'xmind_json.dart';
import 'xmind_package.dart';
import 'xmind_reader.dart';
import 'xmind_writer.dart';

export 'xmind_package.dart' show XmindPackage;

class XmindFormat extends MapFormat {
  const XmindFormat();

  @override
  String get id => xmindFormatId;

  @override
  String get name => 'XMind';

  @override
  List<String> get extensions => const ['xmind'];

  @override
  List<String> get mimeTypes => const ['application/vnd.xmind.workbook'];

  @override
  bool get canRead => true;

  @override
  bool get canWrite => true;

  /// Alles, was XMind nicht selbst darstellt, tragen die Areole-Zusatzdaten.
  @override
  /// Alles außer Binärdaten auf Map-Ebene: Bilder eigener Symbole und das
  /// Hintergrundbild kennt XMind nicht (Verlust-Dialog nennt sie).
  Set<MapFeature> get writableFeatures => MapFeature.all
      .difference({MapFeature.customIcons, MapFeature.backgroundImage});

  @override
  double sniff(Uint8List bytes, {String? fileName}) {
    final info = SniffInfo.of(bytes);
    if (!info.isZip) return SniffScore.none;
    final names = info.zipNames;
    if (names.contains('content.json')) {
      final head = info.zipText('content.json', max: 64)?.trimLeft() ?? '';
      if (head.startsWith('[') || head.startsWith('{')) return SniffScore.certain;
      // Verschlüsselt: content.json ist kein Text, das Manifest sagt es.
      if (names.contains('manifest.json') || names.contains('metadata.json')) {
        return SniffScore.certain;
      }
      return SniffScore.likely;
    }
    if (names.contains('content.xml')) {
      final xml = info.zipText('content.xml', max: 4096) ?? '';
      if (xml.contains('xmap-content')) return SniffScore.certain;
    }
    return SniffScore.none;
  }

  @override
  MindMap read(Uint8List bytes, {String? title, SidecarFiles? sidecars}) =>
      XmindReader(bytes, title: title).read();

  @override
  Uint8List write(
    MindMap map, {
    Uint8List? original,
    MapWriteOptions options = const MapWriteOptions(),
  }) =>
      XmindWriter(map, options: options).write();

  /// Hinweise zum Öffnen einer gelesenen Datei: was Areole nicht anzeigt,
  /// aber beim Speichern erhält (weitere Blätter, Zusammenfassungen …).
  @override
  List<String> openNotes(MindMap map) {
    final p = map.package;
    return p is XmindPackage ? List.unmodifiable(p.openNotes) : const [];
  }
}
