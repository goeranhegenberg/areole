// Projektdateien als `MapFormat`: Project-XML (MSPDI, `.xml`) und MPX
// (`.mpx`). Beide lesen Vorgänge als Zweigbaum (siehe `project_map.dart`)
// und schreiben die Map als Vorgangsliste zurück. Optionen wie im Export-
// Dialog der Referenz gibt es über [ProjectExportOptions] im Export-Dialog;
// „Speichern unter" nimmt die Standardwerte (alle Zweige).

import 'dart:convert';
import 'dart:typed_data';

import '../../model/mind_map.dart';
import '../codec/map_format.dart';
import '../codec/sniff.dart';
import '../textformats/text_extras.dart' show adoptByPosition;
import 'mpx.dart';
import 'mspdi.dart';
import 'project_data.dart';
import 'project_map.dart';

/// Was eine Projektdatei von einer Map trägt (MPX ohne Links).
const _projectFeatures = {
  MapFeature.structure,
  MapFeature.text,
  MapFeature.floatingTopics,
  MapFeature.notes,
  MapFeature.progress,
  MapFeature.priority,
  MapFeature.dates,
  MapFeature.durations,
  MapFeature.resources,
  MapFeature.milestones,
  MapFeature.dependencies,
};

abstract class _ProjectFormat extends MapFormat {
  const _ProjectFormat();

  @override
  bool get canRead => true;

  @override
  bool get canWrite => true;

  ProjectData decode(Uint8List bytes);
  Uint8List encode(ProjectData data, MapWriteOptions options);

  @override
  MindMap read(Uint8List bytes, {String? title, SidecarFiles? sidecars}) =>
      mapFromProject(decode(bytes), title: title);

  @override
  Uint8List write(MindMap map,
          {Uint8List? original, MapWriteOptions options = const MapWriteOptions()}) =>
      encode(projectFromMap(map), options);

  /// Neue IDs beim Lesen: Quellen über die Lage im Baum übernehmen.
  @override
  void adopt(MindMap target, Uint8List written) => adoptByPosition(target, read(written));

  /// Probe-Rundlauf: freie Zweige werden Hauptzweige, Zeilenumbrüche im
  /// Zweigtext, Aufwand, Priorität 5 (= Project-Standard) und alles Optische
  /// gehen verloren.
  @override
  List<FormatLoss> losses(MindMap map, {MapWriteOptions options = const MapWriteOptions()}) =>
      lossesByRoundTrip(this, map, shape: floatingAsMainBranches, notes: const {
        MapFeature.priority: 'Priorität 5 ist in Project der Standard',
        MapFeature.durations: 'Aufwand hat in Project keinen Platz am Vorgang',
      });
}

class MspdiFormat extends _ProjectFormat {
  const MspdiFormat();

  @override
  String get id => 'mspdi';

  @override
  String get name => 'Project-XML';

  @override
  List<String> get extensions => const ['xml'];

  @override
  List<String> get mimeTypes => const ['application/vnd.ms-project+xml'];

  @override
  Set<MapFeature> get writableFeatures => {..._projectFeatures, MapFeature.hyperlinks};

  @override
  double sniff(Uint8List bytes, {String? fileName}) {
    final info = SniffInfo.of(bytes);
    return Mspdi.looksLike(info.xmlRoot, info.xmlRootAttributes)
        ? SniffScore.certain
        : SniffScore.none;
  }

  @override
  ProjectData decode(Uint8List bytes) => Mspdi.read(decodeText(bytes));

  @override
  Uint8List encode(ProjectData data, MapWriteOptions options) =>
      Uint8List.fromList(utf8.encode(Mspdi.write(data, now: options.now)));
}

class MpxFormat extends _ProjectFormat {
  const MpxFormat();

  @override
  String get id => 'mpx';

  @override
  String get name => 'MPX';

  @override
  List<String> get extensions => const ['mpx'];

  @override
  List<String> get mimeTypes => const ['application/x-project'];

  @override
  Set<MapFeature> get writableFeatures => _projectFeatures;

  @override
  double sniff(Uint8List bytes, {String? fileName}) {
    final info = SniffInfo.of(bytes);
    return info.isText && RegExp(r'^MPX[,;]').hasMatch(info.firstLine)
        ? SniffScore.certain
        : SniffScore.none;
  }

  @override
  ProjectData decode(Uint8List bytes) => Mpx.read(bytes);

  @override
  Uint8List encode(ProjectData data, MapWriteOptions options) => Mpx.write(data, now: options.now);
}
