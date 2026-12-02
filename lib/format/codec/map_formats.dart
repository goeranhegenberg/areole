// Verzeichnis aller Dateiformate (Registry). Reines Dart.
//
// Die Formate selbst stehen in `lib/format/format_list.dart` – eine Zeile je
// Format, alphabetisch. Format-Pakete ändern nur ihre eigene Datei; diese
// Klasse und die Liste fasst niemand sonst an.
//
//   final formats = MapFormats.instance;
//   formats.detect(bytes, fileName: name);   // Erkennung am Inhalt
//   formats.forFileName('x.mm');             // nur nach Endung
//   formats.readableExtensions;              // für Dateidialoge

import 'dart:typed_data';

import '../format_list.dart';
import 'map_format.dart';
import 'sniff.dart';

class MapFormats {
  MapFormats(Iterable<MapFormat> formats) : all = List.unmodifiable(formats) {
    final ids = <String>{};
    for (final f in all) {
      if (!ids.add(f.id)) {
        throw StateError('Format-ID „${f.id}" ist doppelt registriert.');
      }
    }
  }

  static MapFormats? _instance;

  /// Alle registrierten Formate der App (aus `format_list.dart`).
  static MapFormats get instance => _instance ??= MapFormats(registeredFormats);

  /// Nur für Tests: eigenes Verzeichnis setzen (null = wieder Standard).
  static set debugInstance(MapFormats? formats) => _instance = formats;

  /// ID des eigenen Formats von Areole.
  static const nativeId = 'areole';

  /// Alle Formate in Registrierungsreihenfolge (auch noch nicht
  /// umgesetzte Plätze mit `canRead == false`).
  final List<MapFormat> all;

  /// Format mit der ID [id] oder null.
  MapFormat? byId(String id) {
    for (final f in all) {
      if (f.id == id) return f;
    }
    return null;
  }

  /// Areoles eigenes Format (.areole).
  MapFormat get native => byId(nativeId)!;

  /// Lesbare bzw. schreibbare Formate.
  Iterable<MapFormat> get readable => all.where((f) => f.canRead);
  Iterable<MapFormat> get writable => all.where((f) => f.canWrite);

  /// Endungen (ohne Punkt) aller lesbaren bzw. schreibbaren Formate.
  List<String> get readableExtensions =>
      [for (final f in readable) ...f.extensions];
  List<String> get writableExtensions =>
      [for (final f in writable) ...f.extensions];

  /// Endungen aller bekannten Formate (auch noch nicht lesbarer – damit
  /// „Öffnen" eine verständliche Meldung statt „unbekannt" geben kann).
  List<String> get knownExtensions => [for (final f in all) ...f.extensions];

  /// Format nach der Endung von [fileName] (bevorzugt lesbare), sonst null.
  MapFormat? forFileName(String? fileName) {
    final ext = extensionOf(fileName);
    if (ext.isEmpty) return null;
    MapFormat? fallback;
    for (final f in all) {
      if (!f.extensions.contains(ext)) continue;
      if (f.canRead || f.canWrite) return f;
      fallback ??= f;
    }
    return fallback;
  }

  /// Format zum MIME-Typ [mime] (erste Übereinstimmung) oder null.
  MapFormat? forMimeType(String? mime) {
    if (mime == null) return null;
    final m = mime.toLowerCase().split(';').first.trim();
    for (final f in all) {
      if (f.mimeTypes.contains(m)) return f;
    }
    return null;
  }

  /// Erkennt das Format am Inhalt. Die Endung von [fileName] entscheidet nur
  /// bei Gleichstand. null = kein Format erkennt die Datei.
  MapFormat? detect(Uint8List bytes, {String? fileName}) {
    final ext = extensionOf(fileName);
    MapFormat? best;
    var bestScore = 0.0;
    var bestExt = false;
    for (final f in all) {
      final double score;
      try {
        score = f.sniff(bytes, fileName: fileName);
      } on Object {
        continue;
      }
      if (score <= 0) continue;
      final extMatch = f.extensions.contains(ext);
      final better = score > bestScore ||
          (score == bestScore && extMatch && !bestExt) ||
          (score == bestScore &&
              extMatch == bestExt &&
              f.canRead &&
              !(best?.canRead ?? false));
      if (better) {
        best = f;
        bestScore = score;
        bestExt = extMatch;
      }
    }
    return best;
  }

  /// Format für das Speichern unter [fileName]: nach Endung, nur schreibbare.
  MapFormat? writableFor(String? fileName) {
    final f = forFileName(fileName);
    return f != null && f.canWrite ? f : null;
  }
}
