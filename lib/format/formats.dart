// Fassade für alle Dateiformate.
//
//   final map = await importFile('liste.opml');   // Format am Inhalt erkannt
//   await exportFile(map, 'liste.md');            // Format nach Endung
//
// Die Formate selbst stehen in der Registry (`codec/map_formats.dart`,
// Liste in `format_list.dart`). Zum Bearbeiten und Zurückspeichern einer
// Datei (Sperre, Sicherung, atomar) ist die Datei-Schicht der App da
// (`lib/features/files`); [importFile]/[exportFile] sind einmalige
// Konvertierungen. [MapFileFormat] bleibt für ältere Aufrufer erhalten.

import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../model/mind_map.dart';
import 'codec/map_format.dart';
import 'codec/map_formats.dart';
import 'mmap/mmap_file.dart';

export 'codec/map_format.dart';
export 'codec/map_formats.dart';

/// Die vier ursprünglichen Formate (ältere Schnittstelle; neue Aufrufer
/// nutzen [MapFormats]).
enum MapFileFormat {
  mmap('mmap'),
  opml('opml'),
  markdown('markdown'),
  text('text');

  const MapFileFormat(this.formatId);

  /// ID in der Registry.
  final String formatId;

  /// Das Format in der Registry.
  MapFormat get codec => MapFormats.instance.byId(formatId)!;

  /// Anzeigename.
  String get label => codec.label;

  /// Dateiendungen (klein, mit Punkt); die erste ist der Standard.
  List<String> get extensions => [for (final e in codec.extensions) '.$e'];
  bool get canImport => codec.canRead;
  bool get canExport => codec.canWrite;

  /// Format zu einer Dateiendung oder null.
  static MapFileFormat? forPath(String path) {
    final ext = p.extension(path).toLowerCase();
    for (final f in values) {
      if (f.extensions.contains(ext)) return f;
    }
    return null;
  }

  /// Alle importierbaren Endungen ohne Punkt (für Dateidialoge).
  static List<String> get importExtensions =>
      MapFormats.instance.readableExtensions;

  /// Alle exportierbaren Endungen ohne Punkt (für Dateidialoge).
  static List<String> get exportExtensions =>
      MapFormats.instance.writableExtensions;
}

/// Liest [bytes] im Format [format]. [title] dient als Zentralthema, wenn
/// die Quelle keins vorgibt (z. B. Dateiname).
MindMap importBytes(Uint8List bytes, MapFileFormat format, {String? title}) =>
    format.codec.read(bytes, title: title ?? 'Map');

/// Schreibt [map] im Format [format]. [previewPng] nur für .mmap.
Uint8List exportBytes(MindMap map, MapFileFormat format,
        {Uint8List? previewPng}) =>
    format.codec.write(map, options: MapWriteOptions(previewPng: previewPng));

/// Liest [bytes] einer Datei namens [fileName]: Format am Inhalt erkannt (die
/// Endung entscheidet nur bei Gleichstand). Wirft [UnsupportedFormatException]
/// für unbekannte bzw. noch nicht unterstützte Formate, [FormatException] für
/// kaputte Dateien.
({MindMap map, MapFormat format}) readMapBytes(Uint8List bytes,
    {String? fileName}) {
  final format = detectFormat(bytes, fileName: fileName);
  final title = fileName == null ? null : _baseName(fileName);
  return (map: format.read(bytes, title: title), format: format);
}

/// Format von [bytes] (siehe [readMapBytes]); wirft, wenn keins passt oder
/// das Format (noch) nicht lesbar ist.
MapFormat detectFormat(Uint8List bytes, {String? fileName}) {
  final formats = MapFormats.instance;
  final format = formats.detect(bytes, fileName: fileName);
  final name = fileName == null ? 'Die Datei' : '„${_fileName(fileName)}"';
  if (format == null) {
    throw UnsupportedFormatException(
        '$name ist keine Mindmap, die Areole kennt. Areole öffnet '
        '${formats.readable.map((f) => f.label).join(', ')}.');
  }
  if (!format.canRead) {
    // Platzhalter: liefert die verständliche Meldung.
    format.read(bytes);
  }
  return format;
}

/// Importiert die Datei [path] (Format am Inhalt erkannt).
Future<MindMap> importFile(String path) async {
  final bytes = await File(path).readAsBytes();
  return readMapBytes(bytes, fileName: path).map;
}

/// Exportiert [map] nach [path] (Format nach Endung, atomar geschrieben).
Future<void> exportFile(MindMap map, String path,
    {Uint8List? previewPng}) async {
  final format = MapFormats.instance.writableFor(path);
  if (format == null) {
    throw UnsupportedError(
      'Export von "${p.extension(path)}" wird nicht unterstützt. Möglich '
      'sind: ${MapFormats.instance.writableExtensions.map((e) => '.$e').join(', ')}.',
    );
  }
  await writeFileAtomic(path,
      format.write(map, options: MapWriteOptions(previewPng: previewPng)));
}

String _fileName(String path) => path.split(RegExp(r'[\\/]|#/')).last;

String _baseName(String path) {
  final name = _fileName(path);
  final dot = name.lastIndexOf('.');
  return dot > 0 ? name.substring(0, dot) : name;
}
