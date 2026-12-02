// Dateien ohne Dateisystem (Web): Bytes unter Schein-Pfaden.
//
// Im Browser gibt es keine Pfade. Eine per Dateiauswahl oder Drag & Drop
// geladene Datei landet hier und bekommt einen Pfad
// `browser://<nr>/<Dateiname>`. Shell, `MapDocument`, Tabs und
// „Zuletzt geöffnet" arbeiten wie gewohnt mit diesem String (Titel = Name,
// Endung entscheidet über das Format). `://` im Pfad sorgt dafür, dass
// ordnerbasierte Funktionen (Zweig-Vorschläge, verknüpfte Maps …) ihn wie
// eine Android-Dokument-URI überspringen.
//
// Reines Dart (keine Flutter-/dart:io-Imports), damit es auf allen
// Plattformen testbar ist.

import 'dart:typed_data';

/// Fehler, wenn eine Browser-Datei nicht (mehr) im Speicher liegt.
class BrowserFileMissing implements Exception {
  BrowserFileMissing(this.path);
  final String path;

  @override
  String toString() =>
      '„${BrowserFiles.nameOf(path)}" ist nicht mehr geladen – im Browser '
      'bleiben Dateien nur bis zum Neuladen der Seite. Bitte über '
      '„Öffnen …" erneut auswählen.';
}

class BrowserFiles {
  BrowserFiles();

  /// Speicher der Web-App.
  static final instance = BrowserFiles();

  static const scheme = 'browser://';

  final Map<String, Uint8List> _files = {};
  int _next = 1;

  /// Ist [path] ein Schein-Pfad dieses Speichers?
  static bool isBrowserPath(String? path) =>
      path != null && path.startsWith(scheme);

  /// Dateiname (letzter Abschnitt) eines Schein-Pfads.
  static String nameOf(String path) =>
      path.substring(path.lastIndexOf('/') + 1);

  /// Dateiname ohne Pfadanteile und ohne Zeichen, die Dateisysteme
  /// beim späteren Herunterladen ablehnen.
  static String cleanName(String name) {
    final base = name.split(RegExp(r'[\\/]')).last;
    final cleaned = base.replaceAll(RegExp(r'[<>:"|?*\x00-\x1f]'), '_').trim();
    return cleaned.isEmpty ? 'Map.mmap' : cleaned;
  }

  /// Neuer, noch leerer Pfad für [name] (z. B. „Speichern unter").
  String newPath(String name) => '$scheme${_next++}/${cleanName(name)}';

  /// Legt [bytes] unter einem neuen Pfad ab und liefert ihn.
  String add(String name, Uint8List bytes) {
    final path = newPath(name);
    _files[path] = bytes;
    return path;
  }

  bool contains(String path) => _files.containsKey(path);

  /// Inhalt von [path]; wirft [BrowserFileMissing], wenn er fehlt.
  Uint8List read(String path) {
    final bytes = _files[path];
    if (bytes == null) throw BrowserFileMissing(path);
    return bytes;
  }

  void write(String path, Uint8List bytes) {
    if (!isBrowserPath(path)) {
      throw ArgumentError.value(path, 'path', 'kein browser://-Pfad');
    }
    _files[path] = bytes;
  }

  void remove(String path) => _files.remove(path);

  /// Alle Pfade (neueste zuletzt).
  Iterable<String> get paths => _files.keys;
}

/// MIME-Typ für den Download einer Datei nach ihrer Endung.
String mimeTypeForName(String name) {
  final dot = name.lastIndexOf('.');
  final ext = dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
  return switch (ext) {
    'opml' => 'text/x-opml',
    'md' || 'markdown' => 'text/markdown',
    'txt' => 'text/plain',
    'png' => 'image/png',
    'svg' => 'image/svg+xml',
    'pdf' => 'application/pdf',
    'html' => 'text/html',
    'csv' => 'text/csv',
    'docx' =>
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    // .mmap/.mmat/.mmmp sind ZIP-Pakete; octet-stream behält die Endung.
    _ => 'application/octet-stream',
  };
}
