// Arbeitsbereich: offene Maps (Tabs), zuletzt geöffnete Dateien, Ansichts-
// einstellungen der Shell. Eine Instanz pro App.

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../canvas/canvas_controller.dart';
import '../../canvas/map_painter.dart' show TopicImageResolver;
import '../../document/map_document.dart';
import '../../document/map_file_hooks.dart';
import '../../document/sample_maps.dart';
import '../views/view_registry.dart';
import 'canvas_overlays.dart';
import 'commands.dart';
import 'sidebar_panels.dart';

/// Eine geöffnete Map mit ihrer Fläche.
class OpenMap {
  OpenMap(this.document) : canvas = MapCanvasController(document: document);
  final MapDocument document;
  final MapCanvasController canvas;

  void dispose() {
    canvas.dispose();
    document.dispose();
  }
}

/// Zuletzt geöffnete Dateien (SharedPreferences).
class RecentFiles extends ChangeNotifier {
  static const _key = 'areole.recentFiles';

  /// Ortsangabe unter dem Namen (z. B. Android: „Interner Speicher › Download"
  /// statt der content://-URI); null = Ordner aus dem Pfad.
  static String? Function(String path)? describeLocation;
  static const max = 12;

  /// Gibt es [path] noch? Web: Dateien leben nur bis zum Neuladen der Seite,
  /// ältere Einträge blendet die Liste aus. null = alle anzeigen.
  static bool Function(String path)? isAvailable;
  List<String> _paths = [];
  List<String> get paths {
    final keep = isAvailable;
    return List.unmodifiable(keep == null ? _paths : _paths.where(keep));
  }

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _paths = prefs.getStringList(_key) ?? [];
      notifyListeners();
    } catch (_) {
      // Ohne Plattform-Speicher bleibt die Liste leer.
    }
  }

  Future<void> add(String path) async {
    _paths
      ..remove(path)
      ..insert(0, path);
    if (_paths.length > max) _paths = _paths.sublist(0, max);
    notifyListeners();
    await _persist();
  }

  Future<void> remove(String path) async {
    _paths.remove(path);
    notifyListeners();
    await _persist();
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_key, _paths);
    } catch (_) {}
  }
}

/// Ordner-Kachel auf der Startseite (z. B. „Packlisten").
class QuickFolder {
  const QuickFolder({required this.label, required this.path, this.subtitle});
  final String label;
  final String path;
  final String? subtitle;
}

/// Liefert ein Hinweis-Banner über der Map-Fläche (null = keins).
typedef CanvasBannerBuilder = Widget? Function(BuildContext context, OpenMap tab);

class Workspace extends ChangeNotifier {
  Workspace({
    CommandRegistry? commands,
    SidebarRegistry? panels,
    RecentFiles? recent,
    ViewRegistry? views,
  }) : commands = commands ?? CommandRegistry(),
       panels = panels ?? SidebarRegistry(),
       recent = recent ?? RecentFiles(),
       views = views ?? ViewRegistry();

  final CommandRegistry commands;
  final SidebarRegistry panels;
  final RecentFiles recent;

  /// Dokumentansichten (Map, Gliederung …) und schwebende Leisten.
  final ViewRegistry views;

  /// Ebenen über der Map-Fläche (siehe canvas_overlays.dart).
  final List<CanvasOverlayBuilder> canvasOverlays = [];

  /// Für Kurzmeldungen aus Befehlen.
  final GlobalKey<ScaffoldMessengerState> messengerKey = GlobalKey();

  /// Navigator der App (Dialoge außerhalb von Befehlen, z. B. beim Beenden).
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey();

  /// Hinweis-Banner über der Fläche (Datei-Schicht: Lock, extern geändert).
  final List<CanvasBannerBuilder> canvasBanners = [];

  /// Bilder an Zweigen je Map (Datei-Schicht), null = Platzhalter.
  TopicImageResolver? Function(OpenMap tab)? imageResolverFor;

  /// Öffnet das Kontextmenü der Map am ausgewählten Zweig (Umschalt+F10);
  /// gesetzt von der Shell.
  void Function(BuildContext context)? showContextMenuAtSelection;

  /// Ordner-Kacheln auf der Startseite.
  final List<QuickFolder> quickFolders = [];

  final List<OpenMap> tabs = [];
  int _active = -1;
  bool _startVisible = true;

  OpenMap? get current =>
      _active >= 0 && _active < tabs.length ? tabs[_active] : null;
  int get activeIndex => _active;

  /// Startbildschirm sichtbar (keine Map offen oder bewusst angezeigt).
  bool get showingStart => current == null || _startVisible;

  /// Hell/Dunkel; eigener Notifier, damit nur MaterialApp darauf hört.
  final ValueNotifier<ThemeMode> theme = ValueNotifier(ThemeMode.system);
  ThemeMode get themeMode => theme.value;
  set themeMode(ThemeMode m) => theme.value = m;

  bool _sidebarOpen = true;
  bool get sidebarOpen => _sidebarOpen;
  set sidebarOpen(bool v) {
    _sidebarOpen = v;
    notifyListeners();
  }

  String _sidebarPanel = SidebarPanels.notes;
  String get sidebarPanel => _sidebarPanel;
  set sidebarPanel(String id) {
    _sidebarPanel = id;
    _sidebarOpen = true;
    notifyListeners();
  }

  /// Baut die Shell neu (z. B. wenn sich ein Feature-Zustand wie der
  /// Abhak-Modus ändert, den Befehlsleiste und Menüs anzeigen).
  void refresh() => notifyListeners();

  void toast(String message) {
    final m = messengerKey.currentState;
    if (m == null) return;
    m
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          width: 520,
          duration: const Duration(seconds: 4),
        ),
      );
  }

  // ------------------------------------------------------------ Tabs

  OpenMap openDocument(MapDocument doc) {
    final existing = doc.path == null
        ? -1
        : tabs.indexWhere((t) => t.document.path == doc.path);
    if (existing >= 0) {
      activate(existing);
      return tabs[existing];
    }
    final tab = OpenMap(doc);
    tab.document.addListener(notifyListeners);
    tabs.add(tab);
    _active = tabs.length - 1;
    _startVisible = false;
    notifyListeners();
    return tab;
  }

  OpenMap newMap() {
    final doc = MapDocument.blank(title: 'Neue Map');
    doc.select(doc.map.root.id);
    return openDocument(doc);
  }

  OpenMap openSample() {
    final doc = MapDocument(
      map: SampleMaps.winterSweden(),
      title: 'Winter Schweden',
    );
    doc.select(doc.map.root.id);
    return openDocument(doc);
  }

  /// Öffnet [path] über die Format-Hooks.
  Future<OpenMap?> openPath(String path) async {
    final open = tabs.indexWhere((t) => t.document.path == path);
    if (open >= 0) {
      activate(open);
      await recent.add(path);
      return tabs[open];
    }
    try {
      final doc = await MapDocument.open(path);
      doc.select(doc.map.root.id);
      await recent.add(path);
      return openDocument(doc);
    } catch (e) {
      toast(e.toString());
      return null;
    }
  }

  void activate(int i) {
    if (i < 0 || i >= tabs.length) return;
    _active = i;
    _startVisible = false;
    notifyListeners();
  }

  void showStart() {
    _startVisible = true;
    notifyListeners();
  }

  void cycleTab(int delta) {
    if (tabs.isEmpty) return;
    activate((_active + delta) % tabs.length);
  }

  /// Verschiebt den Tab [from] an die Stelle [to] (Ziehen in der Tab-Leiste);
  /// die aktive Map bleibt aktiv.
  void moveTab(int from, int to) {
    if (from < 0 || from >= tabs.length) return;
    final target = to.clamp(0, tabs.length - 1);
    if (from == target) return;
    final active = current;
    tabs.insert(target, tabs.removeAt(from));
    if (active != null) _active = tabs.indexOf(active);
    notifyListeners();
  }

  /// Ersetzt das Dokument im Tab [i] (z. B. „Neu laden" nach externer Änderung).
  OpenMap replaceDocument(int i, MapDocument doc) {
    final old = tabs[i];
    old.document.removeListener(notifyListeners);
    old.dispose();
    final tab = OpenMap(doc);
    doc.addListener(notifyListeners);
    tabs[i] = tab;
    _active = i;
    _startVisible = false;
    notifyListeners();
    return tab;
  }

  void closeTab(int i) {
    if (i < 0 || i >= tabs.length) return;
    final tab = tabs.removeAt(i);
    tab.document.removeListener(notifyListeners);
    // Datei-Schicht gibt den Lock frei (läuft im Hintergrund weiter).
    MapFileHooks.onCloseRequested?.call(tab.document);
    tab.dispose();
    if (tabs.isEmpty) {
      _active = -1;
      _startVisible = true;
    } else if (_active >= tabs.length) {
      _active = tabs.length - 1;
    } else if (i < _active) {
      _active--;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    for (final t in tabs) {
      t.document.removeListener(notifyListeners);
      t.dispose();
    }
    super.dispose();
  }
}
