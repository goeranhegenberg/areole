// KI-Werkzeuge auf den geöffneten Maps der laufenden App: jede Änderung ist
// ein normaler Undo-Schritt („KI: …"), sofort auf der Fläche sichtbar, und
// gilt als ungespeichert, bis der Nutzer speichert oder die KI `save_map`
// aufruft.

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../document/map_document.dart';
import '../../document/topic_ids.dart';
import '../../format/markdown/ai_markdown.dart';
import '../../mcp/map_backend.dart';
import '../../mcp/mcp_protocol.dart';
import '../../model/mind_map.dart';
import '../export/map_exporter.dart';
import '../shell/workspace.dart';

class WorkspaceMapBackend implements MapBackend {
  WorkspaceMapBackend(this.ws);
  final Workspace ws;

  final _ids = Expando<String>('mcpMapId');
  var _next = 1;

  String _idOf(MapDocument d) => _ids[d] ??= 'm${_next++}';

  /// Pfad, wie ihn die KI sehen darf (keine Schein-Pfade der Web-/Android-Schicht).
  String? _pathOf(MapDocument d) {
    final path = d.path;
    return path == null || path.contains('://') ? null : path;
  }

  McpMapInfo _info(OpenMap t) => McpMapInfo(
        id: _idOf(t.document),
        title: t.document.title,
        path: _pathOf(t.document),
        dirty: t.document.dirty,
        topics: t.document.topicCount,
        active: identical(t, ws.current) && !ws.showingStart,
      );

  OpenMap _tab(String id) => ws.tabs.firstWhere((t) => _idOf(t.document) == id,
      orElse: () => throw McpToolError('Map „$id" ist in Areole nicht (mehr) geöffnet. '
          'Nächster Schritt: list_maps aufrufen.'));

  @override
  List<McpMapInfo> listMaps() => [for (final t in ws.tabs) _info(t)];

  @override
  Future<List<String>> recentFiles() async =>
      [for (final r in ws.recent.paths) if (!r.contains('://')) r];

  @override
  McpMapInfo resolve(String? ref) {
    if (ws.tabs.isEmpty) {
      throw McpToolError('In Areole ist keine Map geöffnet. Nächster Schritt: open_map(path) '
          '(list_maps zeigt zuletzt verwendete Dateien) oder new_map(title).');
    }
    final r = ref?.trim() ?? '';
    if (r.isEmpty) {
      final cur = ws.current;
      if (cur != null) return _info(cur);
      if (ws.tabs.length == 1) return _info(ws.tabs.single);
      throw McpToolError('Mehrere Maps offen. Nächster Schritt: „map" mit der ID aus list_maps.');
    }
    for (final t in ws.tabs) {
      if (_idOf(t.document) == r) return _info(t);
    }
    String norm(String s) => Platform.isWindows ? p.normalize(s).toLowerCase() : p.normalize(s);
    for (final t in ws.tabs) {
      final path = _pathOf(t.document);
      if (path != null && norm(path) == norm(r)) return _info(t);
    }
    final byTitle =
        ws.tabs.where((t) => t.document.title.toLowerCase() == r.toLowerCase()).toList();
    if (byTitle.length == 1) return _info(byTitle.single);
    throw McpToolError('Map „$r" ist in Areole nicht geöffnet. Nächster Schritt: list_maps '
        'bzw. open_map(path).');
  }

  @override
  MindMap read(String id) => _tab(id).document.map;

  @override
  Future<McpMapInfo> open(String path, {bool ignoreLock = false, bool reload = false}) async {
    final abs = p.normalize(p.absolute(path));
    if (!await File(abs).exists()) {
      throw McpToolError('Datei „$abs" gibt es nicht. Nächster Schritt: Pfad prüfen '
          '(list_maps zeigt zuletzt verwendete Dateien).');
    }
    if (reload && ws.tabs.any((t) => t.document.path == abs)) {
      throw McpToolError('In der App lädt der Nutzer neu (Hinweis „außerhalb geändert"). '
          'Die geöffnete Map ist der aktuelle Stand.');
    }
    final tab = await ws.openPath(abs);
    if (tab == null) {
      throw McpToolError('Areole konnte „$abs" nicht öffnen (keine gültige Map?). '
          'Die Meldung steht in der App.');
    }
    return _info(tab);
  }

  @override
  Future<McpMapInfo> create(String title) async {
    final root = Topic(id: newTopicId(), text: title);
    final doc = MapDocument(map: MindMap(root: root), title: title)
      ..markImported()
      ..select(root.id);
    return _info(ws.openDocument(doc));
  }

  @override
  Future<T> edit<T>(String id, String label, T Function(MindMap map) change) async {
    final doc = _tab(id).document;
    // Probelauf auf einer Kopie: scheitert die Änderung (falsche ID …), bleibt
    // die Map unberührt und es entsteht kein halber Undo-Schritt.
    change(doc.map.deepCopy());
    final r = doc.mutate('KI: $label', () => change(doc.map));
    ws.refresh();
    return r;
  }

  @override
  Future<String> save(String id, {String? path}) async {
    final doc = _tab(id).document;
    final target = path == null || path.trim().isEmpty ? doc.path : p.normalize(p.absolute(path));
    if (target == null || target.contains('://')) {
      throw McpToolError('„${doc.title}" hat noch keine Datei. Nächster Schritt: '
          'save_map(path: "…/Name.mmap").');
    }
    if (p.extension(target).toLowerCase() != '.mmap') {
      throw McpToolError('Gespeichert wird als .mmap. Für andere Formate: export_map.');
    }
    if (target != doc.path && await File(target).exists()) {
      throw McpToolError('„$target" gibt es schon. Nächster Schritt: anderen Namen wählen.');
    }
    try {
      await doc.save(asPath: target == doc.path ? null : target);
    } catch (e) {
      throw McpToolError('Speichern fehlgeschlagen: $e');
    }
    await ws.recent.add(target);
    ws.refresh();
    return target;
  }

  @override
  McpExportFormats get exportFormats => const {
        'md': 'Markdown für KI (vollständig, mit Zweig-IDs)',
        'markdown': 'Markdown (einfache Gliederung)',
        'pdf': 'PDF',
        'png': 'Bild (PNG)',
        'svg': 'Vektorgrafik (SVG)',
        'docx': 'Word',
        'html': 'Webseite',
        'opml': 'OPML',
        'txt': 'Text (eingerückt)',
        'csv': 'Aufgaben als CSV',
      };

  @override
  Future<String> export(String id, String format, String path, {bool overwrite = false}) async {
    final doc = _tab(id).document;
    final target = p.normalize(p.absolute(path));
    final file = File(target);
    if (doc.path != null && p.equals(target, doc.path!)) {
      throw McpToolError('Export würde die Map-Datei selbst überschreiben. Nächster Schritt: '
          'anderen Pfad wählen (Speichern: save_map).');
    }
    if (await file.exists() && !overwrite) {
      throw McpToolError('„$target" gibt es schon. Nächster Schritt: overwrite=true oder '
          'anderen Pfad.');
    }
    if (!await file.parent.exists()) {
      throw McpToolError('Ordner „${file.parent.path}" gibt es nicht.');
    }
    final List<int> bytes;
    if (format == 'md') {
      bytes = utf8.encode(AiMarkdownExport.export(doc.map,
          title: doc.title, options: const AiMarkdownOptions(includeIds: true)));
    } else {
      final f = switch (format) {
        'markdown' => ExportFormat.markdown,
        'pdf' => ExportFormat.pdf,
        'png' => ExportFormat.png,
        'svg' => ExportFormat.svg,
        'docx' => ExportFormat.docx,
        'html' => ExportFormat.html,
        'opml' => ExportFormat.opml,
        'txt' => ExportFormat.text,
        'csv' => ExportFormat.csv,
        _ => throw McpToolError('Format „$format" gibt es nicht.'),
      };
      bytes = await MapExporter(doc.map, mapName: doc.title).export(f, ExportOptions());
    }
    final tmp = File('$target.areole-tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(target);
    return target;
  }
}
