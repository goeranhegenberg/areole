// Word-Dokumente (.docx) als nur lesbares `MapFormat`: Öffnen/Importieren
// macht aus der Überschriften-Gliederung eine neue Map (`docx_reader.dart`).
// Zurück nach Word geht es über den Export-Dialog (Gliederung, Notizen).

import 'dart:typed_data';

import '../../model/mind_map.dart';
import '../codec/map_format.dart';
import '../codec/sniff.dart';
import 'docx_reader.dart';

class DocxFormat extends MapFormat {
  const DocxFormat();

  @override
  String get id => 'docx';

  @override
  String get name => 'Word';

  @override
  List<String> get extensions => const ['docx'];

  @override
  List<String> get mimeTypes =>
      const ['application/vnd.openxmlformats-officedocument.wordprocessingml.document'];

  @override
  bool get canRead => true;

  @override
  bool get canWrite => false;

  @override
  Set<MapFeature> get writableFeatures => const {};

  @override
  String? get saveHint => 'Word-Dokumente öffnet Areole als neue Map. Nach Word geht es über '
      '„Exportieren → Word" (Gliederung mit Notizen).';

  @override
  double sniff(Uint8List bytes, {String? fileName}) =>
      DocxReader.looksLike(SniffInfo.of(bytes).zipNames) ? SniffScore.certain : SniffScore.none;

  @override
  MindMap read(Uint8List bytes, {String? title, SidecarFiles? sidecars}) =>
      DocxReader.read(bytes, title: title);

  @override
  Uint8List write(MindMap map,
          {Uint8List? original, MapWriteOptions options = const MapWriteOptions()}) =>
      throw UnsupportedFormatException(saveHint!);
}
