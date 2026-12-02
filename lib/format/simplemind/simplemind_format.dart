// SimpleMind (.smmx) lesen und schreiben.
//
// ZIP mit `document/mindmap.xml` (flache Themenliste mit `parent`, freie
// Positionen x/y) und `images/<sha1>.png`. Das Format ist nicht offiziell
// beschrieben; abgeleitet aus Dateien von SimpleMind Pro 2.10.1 (Windows),
// den Vorlagen, die SimpleMind mitbringt, und jSimpleMind (BSD-3) – siehe
// docs/formats/simplemind.md. Reines XML ohne ZIP (ältere bzw. exportierte
// Dateien) liest Areole ebenfalls.

import 'dart:typed_data';

import 'package:xml/xml.dart';

import '../../model/mind_map.dart';
import '../codec/map_format.dart';
import '../codec/sniff.dart';
import 'smmx_model.dart';
import 'smmx_reader.dart';
import 'smmx_writer.dart';

class SimplemindFormat extends MapFormat {
  const SimplemindFormat();

  @override
  String get id => smmxFormatId;

  @override
  String get name => 'SimpleMind';

  @override
  List<String> get extensions => const ['smmx'];

  @override
  List<String> get mimeTypes => const ['application/x-simplemind'];

  @override
  bool get canRead => true;

  @override
  bool get canWrite => true;

  /// Was ein Rundlauf trägt (Grundlage, falls der Probe-Rundlauf scheitert;
  /// sonst meldet [losses] genau, was sich ändert).
  @override
  Set<MapFeature> get writableFeatures => const {
    MapFeature.structure,
    MapFeature.text,
    MapFeature.floatingTopics,
    MapFeature.callouts,
    MapFeature.notes,
    MapFeature.textFormatting,
    MapFeature.hyperlinks,
    MapFeature.images,
    MapFeature.icons,
    MapFeature.progress,
    MapFeature.colors,
    MapFeature.shapes,
    MapFeature.layouts,
    MapFeature.collapsed,
    MapFeature.positions,
    MapFeature.relationships,
    MapFeature.boundaries,
  };

  @override
  double sniff(Uint8List bytes, {String? fileName}) {
    final info = SniffInfo.of(bytes);
    if (info.zipNames.contains('document/mindmap.xml')) {
      return SniffScore.certain;
    }
    if (info.xmlRoot == 'simplemind-mindmaps') return SniffScore.certain;
    return SniffScore.none;
  }

  @override
  MindMap read(Uint8List bytes, {String? title, SidecarFiles? sidecars}) =>
      SmmxReader.read(bytes, title: title);

  @override
  Uint8List write(
    MindMap map, {
    Uint8List? original,
    MapWriteOptions options = const MapWriteOptions(),
  }) => SmmxWriter.write(map, original: original, options: options);

  /// Was SimpleMind-Dateien tragen, Areole aber nur in der Quelle erhält:
  /// Gruppenränder, frei platzierte Bilder, Sprachnotizen.
  @override
  List<String> openNotes(MindMap map) {
    final src = sourceOf(map.source, smmxFormatId);
    if (src is! SmmxMapSource) return const [];
    var groups = 0, images = 0, voice = 0;
    for (final e in src.document.descendants.whereType<XmlElement>()) {
      switch (e.name.local) {
        case 'node-group':
          groups++;
        case 'images' when e.parentElement?.name.local == 'topic':
          images += e.childElements.isEmpty ? 1 : e.childElements.length;
        case 'voice-memo':
          voice++;
      }
    }
    String note(int c, String one, String many, String shown) => c == 1
        ? '1 $one bleibt erhalten, wird aber nicht $shown'
        : '$c $many bleiben erhalten, werden aber nicht $shown';
    return [
      if (groups > 0) note(groups, 'Gruppenrand', 'Gruppenränder', 'angezeigt'),
      if (images > 0)
        note(images, 'frei platziertes Bild', 'frei platzierte Bilder',
            'angezeigt'),
      if (voice > 0)
        note(voice, 'Sprachnotiz', 'Sprachnotizen', 'abgespielt'),
    ];
  }

  @override
  List<FormatLoss> losses(MindMap map,
          {MapWriteOptions options = const MapWriteOptions()}) =>
      lossesByRoundTrip(
        this,
        map,
        notes: const {
          MapFeature.icons: 'SimpleMind kennt ein Symbol je Zweig',
          MapFeature.textFormatting:
              'nur fett, kursiv, unter- und durchgestrichen, Schriftgröße und -farbe',
          MapFeature.dates: 'nur ein Datum ohne Uhrzeit',
          MapFeature.callouts: 'Anmerkungen ohne Unterzweige',
        },
      );
}
