// Dokument-Controller: eine geöffnete Map mit Auswahl, Dirty-Flag, Undo/Redo
// und allen Bearbeitungsbefehlen.
//
// Undo/Redo arbeitet mit Snapshots (`MindMap.deepCopy`): vor jedem ändernden
// Befehl wird der Zustand kopiert. Das ist robust (jeder Befehl ist
// automatisch umkehrbar) und bei Packlisten-Größen (≤ einige Tausend Themen)
// schnell genug. Opake `source`-Objekte werden dabei geteilt, nie verändert.
//
// Aufrollen-Zweige (berechnete Aufgabeninfo) hält das Dokument zentral
// aktuell: beim Öffnen ohne Dirty-Flag (wie die Referenz, die beim Öffnen neu
// rechnet, ohne dass die Map als geändert gilt) und nach jeder Änderung im
// selben Undo-Schritt.

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../design/icons/stock_icons.dart';
import '../model/mind_map.dart';
import '../model/task_rollup.dart';
import 'map_file_hooks.dart';
import 'outline_text.dart';
import 'topic_ids.dart';

/// Wie ein Klick die Auswahl verändert.
enum SelectMode { replace, toggle, add }

/// Cursorposition beim Start der Inline-Bearbeitung.
enum EditCaret { selectAll, end, start }

/// Schriftauszeichnungen.
enum FontToggle { bold, italic, underline, strikethrough }

/// Marker-Arten am Zweig (für Klick-Weiterschalten).
enum MarkerKind { progress, priority, icon }

class _Snapshot {
  _Snapshot(this.map, this.selection, this.label);
  final MindMap map;
  final List<String> selection;
  final String label;
}

class MapDocument extends ChangeNotifier {
  MapDocument({required this._map, this.path, this._title}) {
    // Abgeleitete Werte: neu rechnen, Map gilt nicht als geändert.
    _derive();
  }

  /// Abgeleitete Werte der Map (z. B. Aufrollen-Zweige): jede Funktion
  /// bringt die Map auf Stand und meldet, ob sie etwas geändert hat. Sie
  /// laufen beim Öffnen (ohne Dirty-Flag) und nach jeder Änderung im selben
  /// Undo-Schritt.
  static final List<bool Function(MindMap map)> derivations = [
    updateTaskRollups,
  ];

  void _derive() {
    for (final d in derivations) {
      d(_map);
    }
  }

  /// Leere neue Map mit Zentralthema.
  /// Leere Map wie in der Referenz: ein Hauptthema mit Platzhaltertext.
  factory MapDocument.blank({String title = 'Neue Map'}) => MapDocument(
    // Aufgaben-Hervorhebung in allen Zweigen wie eine neue Map der Referenz.
    map: MindMap(
      root: Topic(id: newTopicId(), text: 'Hauptthema'),
    )..taskHighlights = true,
    title: title,
  );

  MindMap _map;
  MindMap get map => _map;

  /// Dateipfad, null = noch nie gespeichert.
  String? path;
  String? _title;

  /// Anzeigename (Dateiname ohne Endung, sonst Text des Zentralthemas).
  String get title {
    final p = path;
    if (p != null && p.isNotEmpty) {
      final name = p.split(RegExp(r'[\\/]')).last;
      final dot = name.lastIndexOf('.');
      return dot > 0 ? name.substring(0, dot) : name;
    }
    return _title ?? (_map.root.text.isEmpty ? 'Ohne Titel' : _map.root.text);
  }

  /// Endung der Datei ohne Punkt (zeigt das Format: `mmap`, `areole`,
  /// `xmind` …); leer = noch nie gespeichert.
  String get fileExtension {
    final p = path;
    return p == null ? '' : MapFileHooks.fileExtension(p);
  }

  /// Dateiname mit Endung für Titelleiste und Tabs (`Packliste.mmap`);
  /// neue Maps nur der Titel.
  String get fileName =>
      fileExtension.isEmpty ? title : '$title.$fileExtension';

  bool _dirty = false;
  bool get dirty => _dirty;

  /// Zählt echte (Dirty-)Änderungen. Speichern merkt sich den Stand beim
  /// Start: Was während des Schreibens dazukommt, bleibt ungespeichert.
  int _changes = 0;

  /// Editoren außerhalb der Fläche (Notiz, Felder der Seitenleiste), die erst
  /// verzögert bzw. beim Verlassen ins Modell schreiben.
  final Set<VoidCallback> _pendingEditors = {};

  /// Meldet einen solchen Editor an; [flush] schreibt seine offene Eingabe.
  void addPendingEditor(VoidCallback flush) => _pendingEditors.add(flush);
  void removePendingEditor(VoidCallback flush) => _pendingEditors.remove(flush);

  /// Übernimmt alle offenen Eingaben (Inline-Bearbeitung, Notiz, Felder) ins
  /// Modell – vor Speichern, Schließen und Beenden.
  void flushPendingEdits() {
    if (_editingId != null) commitEdit();
    for (final f in List.of(_pendingEditors)) {
      f();
    }
  }

  /// Wird bei jeder inhaltlichen Änderung erhöht (Layout neu berechnen).
  int _revision = 0;
  int get revision => _revision;

  // ------------------------------------------------------------ Auswahl

  final List<String> _selection = [];
  List<String> get selection => List.unmodifiable(_selection);

  /// Zuletzt gewähltes Thema (Fokus für Tastaturbefehle).
  String? get primaryId => _selection.isEmpty ? null : _selection.last;
  Topic? get primary => primaryId == null ? null : findById(primaryId!);
  List<Topic> get selectedTopics =>
      _selection.map(findById).whereType<Topic>().toList();

  bool isSelected(String id) => _selection.contains(id);

  void select(String id, {SelectMode mode = SelectMode.replace}) {
    switch (mode) {
      case SelectMode.replace:
        if (_selection.length == 1 && _selection.first == id) return;
        _selection
          ..clear()
          ..add(id);
      case SelectMode.toggle:
        if (!_selection.remove(id)) _selection.add(id);
      case SelectMode.add:
        _selection
          ..remove(id)
          ..add(id);
    }
    notifyListeners();
  }

  void setSelection(Iterable<String> ids) {
    _selection
      ..clear()
      ..addAll(ids.toSet());
    notifyListeners();
  }

  void clearSelection() {
    if (_selection.isEmpty) return;
    _selection.clear();
    notifyListeners();
  }

  void selectAll() => setSelection(_map.allTopics.map((t) => t.id));

  /// Alle Geschwister des Fokus-Themas (Referenz: Strg+Umschalt+A).
  void selectSiblings() {
    final p = primary;
    if (p == null) return;
    final parent = parentOf(p);
    if (parent == null) return;
    setSelection(parent.children.map((c) => c.id));
  }

  // ------------------------------------------------------------ Inline-Bearbeitung

  String? _editingId;
  String? get editingId => _editingId;
  String _editOriginal = '';
  _Snapshot? _editSnapshot;

  /// Text, mit dem der Editor startet (null = aktueller Text, alles markiert).
  String? editSeed;

  /// Wo der Cursor beim Start steht (F2 = alles markiert, Leertaste = Ende,
  /// Umschalt+Leertaste = Anfang – wie die Referenz).
  EditCaret editCaret = EditCaret.selectAll;

  /// Startet die Bearbeitung von [id]. [seed] ersetzt den Text (Tippen startet
  /// Bearbeitung wie in der Referenz).
  void beginEdit(
    String id, {
    String? seed,
    bool mergeWithLast = false,
    EditCaret caret = EditCaret.selectAll,
  }) {
    final t = findById(id);
    if (t == null) return;
    if (_editingId != null) commitEdit();
    _editingId = id;
    _editOriginal = t.text;
    // Direkt nach dem Einfügen gehört das Tippen zum selben Undo-Schritt.
    _editSnapshot = mergeWithLast ? null : _snapshot('Text bearbeiten');
    editSeed = seed;
    editCaret = caret;
    if (!isSelected(id)) {
      _selection
        ..clear()
        ..add(id);
    }
    notifyListeners();
  }

  /// Live-Vorschau während des Tippens (ohne Undo-Schritt).
  void updateEditText(String text) {
    final t = _editingId == null ? null : findById(_editingId!);
    if (t == null || t.text == text) return;
    t.text = text;
    _touch(markDirty: false);
  }

  /// Vorschau einer Änderung ohne Undo-Schritt (z. B. Zeichenformat im
  /// Inline-Editor): Layout neu berechnen, Dirty-Flag unverändert.
  void touchPreview() => _touch(markDirty: false);

  void commitEdit() {
    final id = _editingId;
    if (id == null) return;
    final t = findById(id);
    _editingId = null;
    editSeed = null;
    if (t != null && t.text != _editOriginal) {
      final snap = _editSnapshot;
      if (snap != null) _pushUndo(snap);
      _touch();
    } else {
      notifyListeners();
    }
    _editSnapshot = null;
  }

  void cancelEdit() {
    final id = _editingId;
    if (id == null) return;
    final t = findById(id);
    if (t != null) t.text = _editOriginal;
    _editingId = null;
    editSeed = null;
    _editSnapshot = null;
    _touch(markDirty: false);
  }

  // ------------------------------------------------------------ Undo / Redo

  static const maxUndo = 200;
  final List<_Snapshot> _undo = [];
  final List<_Snapshot> _redo = [];

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;
  String? get undoLabel => _undo.isEmpty ? null : _undo.last.label;
  String? get redoLabel => _redo.isEmpty ? null : _redo.last.label;

  _Snapshot _snapshot(String label) =>
      _Snapshot(_map.deepCopy(), List.of(_selection), label);

  void _pushUndo(_Snapshot s) {
    _undo.add(s);
    if (_undo.length > maxUndo) _undo.removeAt(0);
    _redo.clear();
  }

  void undo() {
    if (_editingId != null) commitEdit();
    if (_undo.isEmpty) return;
    final s = _undo.removeLast();
    _redo.add(_Snapshot(_map, List.of(_selection), s.label));
    _restore(s);
  }

  void redo() {
    if (_redo.isEmpty) return;
    final s = _redo.removeLast();
    _undo.add(_Snapshot(_map, List.of(_selection), s.label));
    _restore(s);
  }

  void _restore(_Snapshot s) {
    _map = s.map;
    _index = null;
    _selection
      ..clear()
      ..addAll(s.selection.where((id) => findById(id) != null));
    _touch();
  }

  /// Führt [change] als einen Undo-Schritt aus. Abgeleitete Werte
  /// ([derivations], z. B. Aufrollen-Zweige) folgen im selben Schritt.
  T mutate<T>(String label, T Function() change) {
    if (_editingId != null) commitEdit();
    final snap = _snapshot(label);
    final r = change();
    _derive();
    _pushUndo(snap);
    _index = null;
    _touch();
    return r;
  }

  void _touch({bool markDirty = true}) {
    if (markDirty) {
      _dirty = true;
      _changes++;
    }
    _revision++;
    notifyListeners();
  }

  /// Importierte Map: gilt als geändert, bis sie als .mmap gespeichert ist.
  void markImported() => _dirty = true;

  /// [changes] = Änderungsstand beim Start des Speicherns (null = aktuell).
  void markSaved({String? newPath, int? changes}) {
    if (newPath != null) path = newPath;
    _dirty = changes != null && changes != _changes;
    notifyListeners();
  }

  // ------------------------------------------------------------ Austreiben

  final Set<String> _fresh = {};

  /// Neu erzeugte Themen seit dem letzten Abruf (für die Wachstums-Animation).
  Set<String> takeFreshTopics() {
    final r = Set.of(_fresh);
    _fresh.clear();
    return r;
  }

  // ------------------------------------------------------------ Index

  Map<String, Topic>? _index;
  Map<String, Topic?>? _parents;

  /// Besitzer der Callouts (nur Besitzer in den Bäumen von [MindMap.allTopics]).
  Map<String, Topic>? _calloutOwners;

  void _buildIndex() {
    final idx = <String, Topic>{};
    final parents = <String, Topic?>{};
    final owners = <String, Topic>{};
    // [inTrees]: über Unterzweige von Hauptthema, freien Themen oder
    // Zusammenfassungen erreichbar (nicht unter einem Callout).
    void walk(Topic t, Topic? parent, {bool inTrees = true}) {
      idx[t.id] = t;
      parents[t.id] = parent;
      for (final c in t.children) {
        walk(c, t, inTrees: inTrees);
      }
      for (final c in t.callouts) {
        idx[c.id] = c;
        parents[c.id] = null;
        if (inTrees) owners.putIfAbsent(c.id, () => t);
        for (final cc in c.children) {
          walk(cc, c, inTrees: false);
        }
      }
    }

    walk(_map.root, null);
    for (final f in _map.floatingTopics) {
      walk(f, null);
    }
    // Zusammenfassungen an Umrandungen: eigene Bäume ohne Elternthema.
    for (final b in _map.boundaries) {
      if (b.summary != null) walk(b.summary!, null);
    }
    _index = idx;
    _parents = parents;
    _calloutOwners = owners;
  }

  Topic? findById(String id) {
    if (_index == null) _buildIndex();
    return _index![id];
  }

  Topic? parentOf(Topic t) {
    if (_index == null) _buildIndex();
    return _parents![t.id];
  }

  /// Besitzer eines Callouts. Über den Index; Themen, die er (noch) nicht
  /// kennt, z. B. mitten in einer Änderung, sucht die Map ab.
  Topic? calloutOwnerOf(Topic callout) {
    if (_index == null) _buildIndex();
    if (identical(_index![callout.id], callout)) {
      final owner = _calloutOwners![callout.id];
      return owner != null && owner.callouts.contains(callout) ? owner : null;
    }
    for (final t in _map.allTopics) {
      if (t.callouts.contains(callout)) return t;
    }
    return null;
  }

  bool isRoot(Topic t) => identical(t, _map.root);

  /// Ist [t] die Zusammenfassung einer Umrandung?
  bool isSummary(Topic t) => _map.summaryOwner(t) != null;
  bool isFloating(Topic t) => _map.floatingTopics.contains(t);

  /// Ebene im Hauptbaum (Zentralthema = 0); freie Themen zählen ab 0.
  int depthOf(Topic t) {
    var d = 0;
    var p = parentOf(t);
    while (p != null) {
      d++;
      p = parentOf(p);
    }
    return d;
  }

  bool isAncestor(Topic ancestor, Topic t) {
    var p = parentOf(t);
    while (p != null) {
      if (identical(p, ancestor)) return true;
      p = parentOf(p);
    }
    return false;
  }

  int get topicCount => _map.allTopics.length;

  // ------------------------------------------------------------ Einfügen

  String _defaultText(Topic parent) =>
      isRoot(parent) ? 'Hauptzweig' : 'Unterzweig';

  Topic _newTopic(String text) {
    final t = Topic(id: newTopicId(), text: text);
    _fresh.add(t.id);
    return t;
  }

  /// Neuer Unterzweig am Fokus-Thema (Einfg / Strg+Enter).
  Topic insertSubtopic({String? parentId, String? text, bool edit = true}) {
    final parent =
        (parentId != null ? findById(parentId) : primary) ?? _map.root;
    final t = mutate('Unterthema einfügen', () {
      final t = _newTopic(text ?? _defaultText(parent));
      parent.collapsed = false;
      parent.children.add(t);
      return t;
    });
    _afterInsert(t, edit);
    return t;
  }

  /// Neues Geschwister nach (oder vor) dem Fokus-Thema (Enter / Umschalt+Enter).
  Topic insertSibling({bool before = false, bool edit = true}) {
    final cur = primary;
    if (cur == null || isRoot(cur)) return insertSubtopic(edit: edit);
    // Zusammenfassung hat keine Geschwister: Enter legt einen Unterzweig an.
    if (isSummary(cur)) return insertSubtopic(edit: edit);
    final parent = parentOf(cur);
    if (parent == null) {
      // Floating Topic: neues freies Thema daneben.
      final t = mutate('Freies Thema einfügen', () {
        final t = _newTopic('Freie Anmerkung')
          ..offsetX = cur.offsetX
          ..offsetY = (cur.offsetY ?? 0) + 12;
        _map.floatingTopics.add(t);
        return t;
      });
      _afterInsert(t, edit);
      return t;
    }
    final t = mutate(before ? 'Thema davor einfügen' : 'Thema einfügen', () {
      final t = _newTopic(_defaultText(parent));
      final i = parent.children.indexOf(cur);
      parent.children.insert(before ? i : i + 1, t);
      return t;
    });
    _afterInsert(t, edit);
    return t;
  }

  /// Neues Elternthema zwischen Fokus und dessen Elternthema (Strg+Umschalt+Einfg).
  Topic? insertParent({bool edit = true}) {
    final cur = primary;
    if (cur == null || isRoot(cur)) return null;
    final parent = parentOf(cur);
    if (parent == null) return null;
    final t = mutate('Elternthema einfügen', () {
      final t = _newTopic(_defaultText(parent));
      final i = parent.children.indexOf(cur);
      parent.children[i] = t;
      t.children.add(cur);
      return t;
    });
    _afterInsert(t, edit);
    return t;
  }

  /// Callout am Fokus-Thema (Strg+Umschalt+Enter).
  Topic? insertCallout({bool edit = true}) {
    final cur = primary;
    // Wie die Referenz: keine Anmerkung am Hauptthema.
    if (cur == null || isRoot(cur)) return null;
    final t = mutate('Anmerkung einfügen', () {
      final t = _newTopic('Anmerkung');
      cur.callouts.add(t);
      return t;
    });
    _afterInsert(t, edit);
    return t;
  }

  /// Freies Thema; [offsetMm] relativ zur Mitte des Zentralthemas (in mm wie in der Referenz).
  Topic insertFloatingTopic({Offset? offsetMm, bool edit = true}) {
    final t = mutate('Freies Thema einfügen', () {
      final t = _newTopic('Freie Anmerkung');
      if (offsetMm != null) {
        t
          ..offsetX = offsetMm.dx
          ..offsetY = offsetMm.dy;
      }
      _map.floatingTopics.add(t);
      return t;
    });
    _afterInsert(t, edit);
    return t;
  }

  void _afterInsert(Topic t, bool edit) {
    _selection
      ..clear()
      ..add(t.id);
    if (edit) {
      beginEdit(t.id, mergeWithLast: true);
    } else {
      notifyListeners();
    }
  }

  // ------------------------------------------------------------ Löschen

  /// Entfernt [t] aus Baum/Floating/Callouts. Liefert true bei Erfolg.
  bool _detach(Topic t) {
    final parent = parentOf(t);
    if (parent != null) return parent.children.remove(t);
    if (_map.floatingTopics.remove(t)) return true;
    final owner = _map.summaryOwner(t);
    if (owner != null) {
      owner.summary = null;
      return true;
    }
    for (final o in _map.allTopics) {
      if (o.callouts.remove(t)) return true;
    }
    return false;
  }

  /// Entf: ausgewählte Themen samt Unterthemen löschen.
  void deleteSelection() {
    final victims = _topLevelSelection().where((t) => !isRoot(t)).toList();
    if (victims.isEmpty) return;
    final next = _neighborAfterDelete(victims.last);
    mutate('Löschen', () {
      final removed = <String>{};
      for (final v in victims) {
        removed.add(v.id);
        removed.addAll(v.descendants.map((d) => d.id));
        _detach(v);
        _index = null;
      }
      _dropDangling(removed);
    });
    _selection
      ..clear()
      ..addAll([if (next != null && findById(next) != null) next]);
    notifyListeners();
  }

  /// Strg+Umschalt+Entf: Thema entfernen, Unterthemen behalten.
  void deleteKeepChildren() {
    final cur = primary;
    if (cur == null || isRoot(cur)) return;
    final parent = parentOf(cur);
    mutate('Thema entfernen (Unterthemen behalten)', () {
      if (parent != null) {
        final i = parent.children.indexOf(cur);
        parent.children
          ..removeAt(i)
          ..insertAll(i, cur.children);
      } else if (_map.floatingTopics.contains(cur)) {
        final i = _map.floatingTopics.indexOf(cur);
        _map.floatingTopics
          ..removeAt(i)
          ..insertAll(i, cur.children);
      }
      _dropDangling({cur.id});
    });
    _selection
      ..clear()
      ..add(parent?.id ?? _map.root.id);
    notifyListeners();
  }

  void _dropDangling(Set<String> removed) {
    // Umrandungen gelöschter Zweige samt Zusammenfassung: auch deren
    // Verbindungen fallen weg.
    for (final b in _map.boundaries) {
      if (!removed.contains(b.topicId)) continue;
      if (b.id != null) removed.add(b.id!);
      final s = b.summary;
      if (s != null) {
        removed
          ..add(s.id)
          ..addAll(s.descendants.map((d) => d.id));
      }
    }
    _map.relationships.removeWhere(
      (r) => removed.contains(r.fromId) || removed.contains(r.toId),
    );
    _map.boundaries.removeWhere((b) => removed.contains(b.topicId));
  }

  String? _neighborAfterDelete(Topic t) {
    final parent = parentOf(t);
    if (parent == null) return _map.root.id;
    final i = parent.children.indexOf(t);
    final sel = _selection.toSet();
    for (var j = i + 1; j < parent.children.length; j++) {
      if (!sel.contains(parent.children[j].id)) return parent.children[j].id;
    }
    for (var j = i - 1; j >= 0; j--) {
      if (!sel.contains(parent.children[j].id)) return parent.children[j].id;
    }
    return parent.id;
  }

  /// Auswahl ohne Themen, deren Vorfahr ebenfalls ausgewählt ist.
  List<Topic> _topLevelSelection() {
    final sel = selectedTopics;
    return sel
        .where((t) => !sel.any((o) => !identical(o, t) && isAncestor(o, t)))
        .toList();
  }

  // ------------------------------------------------------------ Text

  void setText(String id, String text) {
    final t = findById(id);
    if (t == null || t.text == text) return;
    mutate('Text ändern', () => t.text = text);
  }

  // ------------------------------------------------------------ Verschieben

  /// Darf [t] unter [newParent] gehängt werden?
  bool canMove(Topic t, Topic newParent) =>
      !identical(t, newParent) && !isAncestor(t, newParent) && !isRoot(t);

  /// Hängt die Themen [ids] unter [newParentId] an Position [index] (null = ans Ende).
  void moveTopics(List<String> ids, String newParentId, {int? index}) {
    final np = findById(newParentId);
    if (np == null) return;
    final topics = ids
        .map(findById)
        .whereType<Topic>()
        .where((t) => canMove(t, np))
        .toList();
    if (topics.isEmpty) return;
    mutate('Verschieben', () {
      var at = index ?? np.children.length;
      for (final t in topics) {
        final oldParent = parentOf(t);
        if (identical(oldParent, np)) {
          final oi = np.children.indexOf(t);
          if (oi < at) at--;
        }
        _detach(t);
        _index = null;
        // Manuelle Offsets gelten nur am alten Ort.
        t
          ..offsetX = null
          ..offsetY = null;
        at = at.clamp(0, np.children.length);
        np.children.insert(at, t);
        at++;
      }
      np.collapsed = false;
    });
  }

  /// Macht die Themen [ids] zu freien Themen an [offsetMm].
  void makeFloating(List<String> ids, Offset offsetMm) {
    final topics = ids
        .map(findById)
        .whereType<Topic>()
        .where((t) => !isRoot(t))
        .toList();
    if (topics.isEmpty) return;
    mutate('Als freies Thema ablegen', () {
      var dy = 0.0;
      for (final t in topics) {
        _detach(t);
        _index = null;
        t
          ..offsetX = offsetMm.dx
          ..offsetY = offsetMm.dy + dy;
        dy += 10;
        _map.floatingTopics.add(t);
      }
    });
  }

  /// Strg+Alt+Hoch/Runter/Pos1/Ende: innerhalb der Geschwister verschieben.
  void moveWithinSiblings(int delta, {bool toEnd = false}) {
    final cur = primary;
    if (cur == null) return;
    final parent = parentOf(cur);
    if (parent == null) return;
    final list = parent.children;
    final i = list.indexOf(cur);
    var j = toEnd ? (delta < 0 ? 0 : list.length - 1) : i + delta;
    j = j.clamp(0, list.length - 1);
    if (j == i) return;
    mutate('Verschieben', () {
      list.removeAt(i);
      list.insert(j, cur);
    });
  }

  // ------------------------------------------------------------ Ein-/Ausklappen

  void toggleCollapsed(String id) {
    final t = findById(id);
    if (t == null || t.children.isEmpty) return;
    setCollapsed(id, !t.collapsed);
  }

  void setCollapsed(String id, bool collapsed) {
    final t = findById(id);
    if (t == null || t.children.isEmpty || t.collapsed == collapsed) return;
    mutate(
      collapsed ? 'Einklappen' : 'Ausklappen',
      () => t.collapsed = collapsed,
    );
    if (collapsed) _selectVisibleAncestor(t);
  }

  void _selectVisibleAncestor(Topic collapsedTopic) {
    final hidden = collapsedTopic.descendants.map((d) => d.id).toSet();
    if (_selection.any(hidden.contains)) {
      _selection
        ..removeWhere(hidden.contains)
        ..add(collapsedTopic.id);
      notifyListeners();
    }
  }

  /// Referenz: „Ebenen anzeigen" (Alt+Umschalt+1…9): Themen ab Ebene [levels]
  /// werden eingeklappt, darüber aufgeklappt. [scope] = Teilbaum (null = ganze Map).
  void showLevels(int levels, {String? scopeId}) {
    final scope = scopeId != null ? findById(scopeId) : _map.root;
    if (scope == null) return;
    mutate('Ebenen anzeigen', () {
      void walk(Topic t, int d) {
        if (t.children.isNotEmpty) t.collapsed = d >= levels;
        for (final c in t.children) {
          walk(c, d + 1);
        }
      }

      walk(scope, 0);
      if (scopeId == null) {
        for (final f in _map.floatingTopics) {
          walk(f, 1);
        }
      }
    });
    final hiddenSel = _selection.where((id) {
      final t = findById(id);
      if (t == null) return true;
      var p = parentOf(t);
      while (p != null) {
        if (p.collapsed) return true;
        p = parentOf(p);
      }
      return false;
    }).toList();
    if (hiddenSel.isNotEmpty) {
      _selection.removeWhere(hiddenSel.contains);
      if (_selection.isEmpty) _selection.add(scope.id);
      notifyListeners();
    }
  }

  /// Alle Ebenen anzeigen (Alt+Umschalt+A).
  void expandAll() {
    if (!_map.allTopics.any((t) => t.collapsed)) return;
    mutate('Alle Ebenen anzeigen', () {
      for (final t in _map.allTopics) {
        t.collapsed = false;
      }
    });
  }

  /// Nächste Detailebene (Strg+D): klappt die oberste eingeklappte Ebene auf.
  void showNextLevel() {
    int? minDepth;
    void walk(Topic t, int d) {
      if (t.collapsed && t.children.isNotEmpty) {
        if (minDepth == null || d < minDepth!) minDepth = d;
        return;
      }
      for (final c in t.children) {
        walk(c, d + 1);
      }
    }

    walk(_map.root, 0);
    if (minDepth == null) return;
    showLevels(minDepth! + 1);
  }

  // ------------------------------------------------------------ Marker

  void _forSelection(String label, void Function(Topic t) f) {
    final sel = selectedTopics;
    if (sel.isEmpty) return;
    mutate(label, () {
      for (final t in sel) {
        f(t);
      }
    });
  }

  /// Icon umschalten: haben alle ausgewählten es, wird es entfernt, sonst ergänzt.
  void toggleIcon(String urn) {
    final sel = selectedTopics;
    if (sel.isEmpty) return;
    final all = sel.every((t) => t.icons.contains(urn));
    _forSelection(all ? 'Icon entfernen' : 'Icon setzen', (t) {
      if (all) {
        t.icons.remove(urn);
      } else if (!t.icons.contains(urn)) {
        t.icons.add(urn);
      }
    });
  }

  void clearIcons() => _forSelection('Icons entfernen', (t) => t.icons.clear());

  /// Fortschritt 0…100, null entfernt den Marker.
  void setProgress(int? percent) => _forSelection(
    'Fortschritt setzen',
    (t) => t.task.percentage = percent?.clamp(0, 100),
  );

  /// Priorität 1…9, null entfernt sie.
  void setPriority(int? priority) => _forSelection(
    'Priorität setzen',
    (t) => t.task.priority = priority?.clamp(1, 9),
  );

  /// Nächstes Symbol der Gruppe von [urn] laut Markierungsliste der Map
  /// (ohne Liste: Standardgruppen der Referenz), null = Einzelsymbol.
  String? nextIconInGroup(String urn) {
    final list = _map.markerList;
    return list != null ? list.nextInGroup(urn) : StockIcons.nextInGroup(urn);
  }

  /// Klick auf ein Marker-Symbol am Zweig schaltet in seiner Gruppe weiter
  /// (wie die Referenz): Fortschritt 0→25→50→75→100→0, Priorität 1→…→9→1,
  /// Flaggen/Pfeile/Smileys zum nächsten Symbol. Einzelsymbole bleiben.
  /// Liefert true, wenn sich etwas geändert hat.
  bool cycleMarker(String topicId, MarkerKind kind, {String? urn}) {
    final t = findById(topicId);
    if (t == null) return false;
    switch (kind) {
      case MarkerKind.progress:
        const steps = [0, 25, 50, 75, 100];
        final cur = t.task.percentage ?? 0;
        final i = steps.indexWhere((s) => s > cur);
        mutate('Status', () => t.task.percentage = i < 0 ? 0 : steps[i]);
      case MarkerKind.priority:
        final cur = t.task.priority ?? 0;
        mutate('Priorität', () => t.task.priority = cur >= 9 ? 1 : cur + 1);
      case MarkerKind.icon:
        final next = urn == null ? null : nextIconInGroup(urn);
        if (next == null) return false;
        mutate('Symbol', () {
          final i = t.icons.indexOf(urn!);
          if (i >= 0) t.icons[i] = next;
        });
    }
    return true;
  }

  /// Abhaken: 100 % ↔ 0 %.
  void toggleDone(String id) {
    final t = findById(id);
    if (t == null) return;
    mutate(
      'Abhaken',
      () => t.task.percentage = (t.task.percentage ?? 0) >= 100 ? 0 : 100,
    );
  }

  /// Layout der Unterthemen des Fokus-Themas (bzw. der ganzen Map).
  void setLayout(TopicLayout layout, {String? id}) {
    final t = id != null ? findById(id) : (primary ?? _map.root);
    if (t == null) return;
    mutate('Layout ändern', () {
      t.layout = layout;
      // Auf der ganzen Map: explizite Layouts der Nachkommen zurücksetzen,
      // damit das neue Layout durchgängig greift.
      if (isRoot(t)) {
        for (final d in t.descendants) {
          d.layout = TopicLayout.inherit;
        }
      }
    });
  }

  /// Umrandung am Fokus-Thema ein-/ausschalten (Strg+Umschalt+B).
  void toggleBoundary() {
    final cur = primary;
    if (cur == null) return;
    mutate('Umrandung', () {
      final existing = _map.boundaries
          .where((b) => b.topicId == cur.id)
          .toList();
      if (existing.isNotEmpty) {
        _map.boundaries.removeWhere((b) => b.topicId == cur.id);
      } else {
        _map.boundaries.add(Boundary(topicId: cur.id));
      }
    });
  }

  /// Zusammenfassung am Fokus-Zweig (Referenz: Einfügen → Zusammenfassung):
  /// legt eine Klammer-Umrandung an (bzw. macht die vorhandene Umrandung zur
  /// Klammer) und hängt die Zusammenfassung daran. Hat die Umrandung schon
  /// eine, wird sie nur ausgewählt. Nicht am Hauptthema, an freien Zweigen
  /// und Zusammenfassungen.
  Topic? insertSummary({bool edit = true}) {
    final cur = primary;
    if (cur == null || isRoot(cur) || isSummary(cur)) return null;
    if (parentOf(cur) == null) return null;
    final existing =
        _map.boundaries.where((b) => b.topicId == cur.id).firstOrNull;
    if (existing?.summary != null && (existing!.shape?.isSummary ?? false)) {
      select(existing.summary!.id);
      return existing.summary;
    }
    final t = mutate('Zusammenfassung einfügen', () {
      final b = existing ??
          (Boundary(topicId: cur.id, id: newTopicId())
            ..shape = BoundaryShape.summaryArc);
      if (existing == null) _map.boundaries.add(b);
      if (!(b.shape?.isSummary ?? false)) b.shape = BoundaryShape.summaryArc;
      b.id ??= newTopicId();
      final t = b.summary ?? _newTopic('Zusammenfassung');
      b.summary = t;
      return t;
    });
    _afterInsert(t, edit);
    return t;
  }

  /// Beziehungspfeil zwischen zwei Themen.
  void addRelationship(String fromId, String toId, {String label = ''}) {
    if (fromId == toId) return;
    mutate('Beziehung einfügen', () {
      _map.relationships.add(
        Relationship(
          id: newTopicId(),
          fromId: fromId,
          toId: toId,
          label: label,
        ),
      );
    });
  }

  /// Strg+Rücktaste: übergeordneten Zweig auswählen.
  void selectParent() {
    final t = primary;
    if (t == null) return;
    final p = parentOf(t) ?? calloutOwnerOf(t);
    if (p != null) select(p.id);
  }

  /// Umschalt+Ende / Umschalt+Pos1: Geschwister unterhalb / oberhalb dazunehmen.
  void selectSiblingsFrom({required bool below}) {
    final t = primary;
    if (t == null) return;
    final p = parentOf(t);
    if (p == null) return;
    final i = p.children.indexOf(t);
    final range = below ? p.children.sublist(i) : p.children.sublist(0, i + 1);
    setSelection({..._selection, ...range.map((c) => c.id)});
  }

  /// Umschalt+Klick auf den Einklapp-Knopf / Alt+Umschalt+Komma: ganzen
  /// Zweigbaum ein- bzw. ausklappen.
  void setCollapsedDeep(String id, bool collapsed) {
    final t = findById(id);
    if (t == null || t.children.isEmpty) return;
    mutate(collapsed ? 'Zweigbaum reduzieren' : 'Zweigbaum erweitern', () {
      t.collapsed = collapsed;
      for (final d in t.descendants) {
        if (d.children.isNotEmpty) d.collapsed = collapsed;
      }
    });
    if (collapsed) _selectVisibleAncestor(t);
  }

  /// F3 „Zweig fokussieren": Zweig und Weg dorthin aufklappen, Geschwister
  /// auf dem Weg einklappen.
  void focusTopic(String id) {
    final t = findById(id);
    if (t == null) return;
    mutate('Zweig fokussieren', () {
      t.collapsed = false;
      var cur = t;
      var p = parentOf(cur);
      while (p != null) {
        p.collapsed = false;
        for (final s in p.children) {
          if (!identical(s, cur) && s.children.isNotEmpty) s.collapsed = true;
        }
        cur = p;
        p = parentOf(cur);
      }
    });
  }

  /// Strg+Alt+B „Map ausgleichen": manuelle Positionen der Hauptzweige
  /// verwerfen, das Auto-Layout verteilt sie neu auf beide Seiten.
  void balanceMap() {
    if (!_map.root.children.any((c) => c.offsetX != null)) return;
    mutate('Map ausgleichen', () {
      for (final c in _map.root.children) {
        c
          ..offsetX = null
          ..offsetY = null;
      }
    });
  }

  /// Schriftauszeichnung umschalten (Fett, Kursiv, Unterstrichen, Durchgestrichen).
  void toggleFont(FontToggle what) {
    final sel = selectedTopics;
    if (sel.isEmpty) return;
    bool get(Topic t) => switch (what) {
      FontToggle.bold => t.font.bold ?? false,
      FontToggle.italic => t.font.italic ?? false,
      FontToggle.underline => t.font.underline ?? false,
      FontToggle.strikethrough => t.font.strikethrough ?? false,
    };
    final value = !sel.every(get);
    _forSelection('Schrift', (t) {
      switch (what) {
        case FontToggle.bold:
          t.font.bold = value;
        case FontToggle.italic:
          t.font.italic = value;
        case FontToggle.underline:
          t.font.underline = value;
        case FontToggle.strikethrough:
          t.font.strikethrough = value;
      }
    });
  }

  /// Strg+Leertaste „Formatierung löschen": zurück zum Map-Design.
  void clearFormatting() => _forSelection('Formatierung löschen', (t) {
    t
      ..font = FontSpec()
      ..fontRanges = []
      ..fillColor = null
      ..lineColor = null
      ..shape = TopicShape.inherit;
  });

  /// Strg+Alt+P / Strg+Alt+Umschalt+P: Fortschritt vor/zurück durchlaufen.
  void cycleProgress({bool forward = true}) {
    const steps = [0, 25, 50, 75, 100];
    _forSelection('Fortschritt', (t) {
      final cur = t.task.percentage;
      if (cur == null) {
        t.task.percentage = forward ? 0 : 100;
        return;
      }
      var i = steps.indexWhere((s) => s >= cur);
      if (i < 0) i = steps.length - 1;
      t.task.percentage = steps[(i + (forward ? 1 : -1)) % steps.length];
    });
  }

  /// Kopiert Themen (Strg beim Ziehen) unter [parentId] an [index].
  void duplicateTopics(List<String> ids, String parentId, {int? index}) {
    final np = findById(parentId);
    if (np == null) return;
    final topics = ids.map(findById).whereType<Topic>().toList();
    if (topics.isEmpty) return;
    final copies = topics.map((t) => t.deepCopy(newIds: newTopicId)).toList();
    mutate('Kopieren', () {
      np.collapsed = false;
      np.children.insertAll(
        (index ?? np.children.length).clamp(0, np.children.length),
        copies,
      );
      for (final c in copies) {
        _fresh.add(c.id);
      }
    });
    setSelection(copies.map((c) => c.id));
  }

  // ------------------------------------------------------------ Zwischenablage

  static List<Topic>? _internalClipboard;
  static String? _internalClipboardText;

  /// Strg+C: intern (mit allen Eigenschaften) und als eingerückter Text.
  Future<void> copySelection() async {
    final tops = _topLevelSelection();
    if (tops.isEmpty) return;
    _internalClipboard = tops.map((t) => t.deepCopy()).toList();
    final text = topicsToOutline(tops);
    _internalClipboardText = text;
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } catch (_) {
      // Ohne Plattform-Zwischenablage (Tests) bleibt die interne erhalten.
    }
  }

  Future<void> cutSelection() async {
    await copySelection();
    deleteSelection();
  }

  /// Inhalt der Zwischenablage als neue Themen (wie Strg+V; interne Kopie mit
  /// allen Eigenschaften, sonst eingerückter Text), null = nichts Einfügbares.
  /// [plainText]: nur der Text der Systemzwischenablage (unformatiert).
  Future<List<Topic>?> clipboardTopics({bool plainText = false}) async {
    String? sys;
    try {
      sys = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    } catch (_) {
      sys = null;
    }
    if (!plainText &&
        _internalClipboard != null &&
        (sys == null || sys == _internalClipboardText)) {
      return _internalClipboard!
          .map((t) => t.deepCopy(newIds: newTopicId))
          .toList();
    }
    final text = sys ?? (plainText ? _internalClipboardText : null);
    if (text != null && text.trim().isNotEmpty) return outlineToTopics(text);
    return null;
  }

  /// Neue Themen eines Features austreiben lassen (Animation wie beim
  /// Einfügen).
  void markFresh(Iterable<Topic> topics) {
    for (final t in topics) {
      _fresh.add(t.id);
    }
  }

  /// Strg+V: unter das Fokus-Thema einfügen. Interne Kopie hat Vorrang, wenn
  /// die Systemzwischenablage noch denselben Text enthält.
  Future<void> paste() async {
    final topics = await clipboardTopics();
    if (topics == null || topics.isEmpty) return;
    final parent = primary;
    if (parent == null) {
      // Ohne Auswahl: als freie Anmerkungen einfügen (wie die Referenz).
      mutate('Einfügen', () {
        var dy = 0.0;
        for (final t in topics) {
          t
            ..offsetX = 0
            ..offsetY = 70 + dy;
          dy += 12;
          _map.floatingTopics.add(t);
          _fresh.add(t.id);
        }
      });
      _selection
        ..clear()
        ..addAll(topics.map((t) => t.id));
      notifyListeners();
      return;
    }
    mutate('Einfügen', () {
      parent.collapsed = false;
      parent.children.addAll(topics);
      for (final t in topics) {
        _fresh.add(t.id);
      }
    });
    _selection
      ..clear()
      ..addAll(topics.map((t) => t.id));
    notifyListeners();
  }

  // ------------------------------------------------------------ Datei

  /// Speichern über [MapFileHooks.onSaveRequested]. [asPath] = Speichern unter.
  Future<void> save({String? asPath}) async {
    final target = asPath ?? path;
    if (target == null) {
      throw ArgumentError('Kein Pfad – „Speichern unter" nutzen.');
    }
    final hook = MapFileHooks.onSaveRequested;
    if (hook == null) throw HookMissingException('Speichern');
    flushPendingEdits();
    final changes = _changes;
    await hook(this, target);
    markSaved(newPath: target, changes: changes);
  }

  /// Öffnet eine Datei über [MapFileHooks.onOpenRequested].
  static Future<MapDocument> open(String path) async {
    final hook = MapFileHooks.onOpenRequested;
    if (hook == null) throw HookMissingException('Öffnen');
    final map = await hook(path);
    if (MapFileHooks.isNative(path)) return MapDocument(map: map, path: path);
    // Import (OPML, Text, Vorlage): neue Map, Speichern fragt nach .mmap-Ziel.
    final name = path.split(RegExp(r'[\\/]')).last;
    final dot = name.lastIndexOf('.');
    return MapDocument(map: map, title: dot > 0 ? name.substring(0, dot) : name)
      ..markImported();
  }
}
