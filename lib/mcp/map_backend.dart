// Zugriff der KI-Werkzeuge auf Maps – unabhängig davon, ob sie in der
// laufenden App geöffnet sind (`lib/features/ai/workspace_backend.dart`:
// Änderungen = normale Undo-Schritte, sofort sichtbar) oder das
// Konsolen-Hilfsprogramm direkt auf Dateien arbeitet
// (`lib/mcp/file_backend.dart`).

import '../model/mind_map.dart';

/// Kurzinfo zu einer offenen Map.
class McpMapInfo {
  const McpMapInfo({
    required this.id,
    required this.title,
    this.path,
    this.dirty = false,
    this.topics = 0,
    this.active = false,
    this.lockNote,
  });

  /// Kennung für die Werkzeuge (`m1`, `m2` …), gültig solange die Map offen ist.
  final String id;
  final String title;

  /// Datei, null = noch nie gespeichert.
  final String? path;
  final bool dirty;
  final int topics;

  /// In der App gerade angezeigt.
  final bool active;

  /// Hinweis, warum nicht geschrieben werden kann (fremde Sperrdatei), sonst null.
  final String? lockNote;

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'path': path,
        'unsaved_changes': dirty,
        'topics': topics,
        if (active) 'active': true,
        if (lockNote != null) 'lock': lockNote,
      };
}

/// Exportformate, die ein Backend schreiben kann (Endung → Beschreibung).
typedef McpExportFormats = Map<String, String>;

abstract class MapBackend {
  /// Offene Maps.
  List<McpMapInfo> listMaps();

  /// Zuletzt verwendete Dateien (neueste zuerst).
  Future<List<String>> recentFiles();

  /// Map zu [ref] (ID, Dateipfad oder eindeutiger Titel); null = die
  /// angezeigte bzw. einzige offene Map. Wirft [McpToolError].
  McpMapInfo resolve(String? ref);

  /// Aktuelles Modell (nur lesen!).
  MindMap read(String id);

  /// Öffnet [path] (.mmap; .md/.opml/.txt als neue, ungespeicherte Map).
  /// [ignoreLock]: fremde Sperrdatei ignorieren (nur Konsolen-Modus).
  /// [reload]: bereits geöffnete Datei neu von der Platte laden.
  Future<McpMapInfo> open(String path, {bool ignoreLock = false, bool reload = false});

  /// Neue, leere Map (ungespeichert).
  Future<McpMapInfo> create(String title);

  /// Führt [change] als einen Bearbeitungsschritt aus (App: ein Undo-Schritt
  /// „KI: [label]"). Die Map gilt danach als ungespeichert.
  Future<T> edit<T>(String id, String label, T Function(MindMap map) change);

  /// Speichert (optional unter [path]); liefert den Dateipfad.
  Future<String> save(String id, {String? path});

  /// Exportformate dieses Backends.
  McpExportFormats get exportFormats;

  /// Schreibt die Map im Format [format] nach [path]; liefert den Pfad.
  Future<String> export(String id, String format, String path, {bool overwrite = false});
}

/// Was die KI gerade getan hat (Statushinweis in der App).
class McpActivity {
  const McpActivity({this.client, this.change, this.mapTitle});

  /// Name des KI-Programms (`clientInfo.name`), falls bekannt.
  final String? client;

  /// Bezeichnung der Änderung (z. B. „Zweig hinzufügen"), null = nur Zugriff.
  final String? change;
  final String? mapTitle;
}
