// Such-Sitzung einer geöffneten Map (Strg+F / Strg+H): Suchtext, Optionen,
// Treffer, aktueller Treffer, Ersetzen mit Undo. Die Treffer werden über
// `MapViewState` auf der Fläche und in der Gliederung markiert.

import 'package:flutter/foundation.dart';

import '../../document/map_document.dart';
import '../../model/mind_map.dart';
import '../select/select_actions.dart' show unfilteredTopics;
import '../shell/workspace.dart';
import '../views/map_view_state.dart';
import 'search_engine.dart';

class MapSearchController extends ChangeNotifier {
  MapSearchController._(this.tab) {
    doc.addListener(_onDocument);
  }

  static final Expando<MapSearchController> _all = Expando('MapSearch');

  static MapSearchController of(OpenMap tab) =>
      _all[tab] ??= MapSearchController._(tab);

  final OpenMap tab;
  MapDocument get doc => tab.document;
  MapViewState get view => MapViewState.of(tab);

  bool _open = false;
  bool get isOpen => _open;
  bool replaceMode = false;

  /// Zählt bei jedem Öffnen hoch – die Leiste setzt dann den Fokus.
  int _focusRequest = 0;
  int get focusRequest => _focusRequest;

  /// Beim letzten Öffnen wurde Ersetzen gewünscht (Fokus ins Ersetzen-Feld).
  bool focusReplace = false;

  void setReplaceMode(bool on) {
    if (on == replaceMode) return;
    replaceMode = on;
    notifyListeners();
  }

  String _query = '';
  String get query => _query;
  String replacement = '';
  bool _matchCase = false;
  bool _wholeWord = false;
  Set<SearchField> _fields = {...SearchField.values};

  bool get matchCase => _matchCase;
  bool get wholeWord => _wholeWord;
  Set<SearchField> get fields => _fields;

  SearchQuery get _q => SearchQuery(
    _query,
    matchCase: _matchCase,
    wholeWord: _wholeWord,
    fields: _fields,
  );

  List<SearchHit> _hits = const [];

  /// Themen mit Treffern in Dokumentreihenfolge.
  List<String> _topics = const [];
  int _current = -1;
  int _revision = -1;

  List<SearchHit> get hits => _hits;
  int get hitCount => _hits.length;
  List<String> get hitTopics => _topics;
  int get current => _current;
  String? get currentId =>
      _current >= 0 && _current < _topics.length ? _topics[_current] : null;

  /// Treffer in [id] (für die Hervorhebung in der Gliederung).
  Iterable<SearchHit> hitsIn(String id, SearchField field) =>
      _hits.where((h) => h.topicId == id && h.field == field);

  /// Öffnet die Suchleiste (Strg+F) bzw. Ersetzen (Strg+H).
  void openBar({bool replace = false}) {
    if (!_open) replaceMode = false;
    _open = true;
    if (replace) replaceMode = true;
    focusReplace = replace;
    _focusRequest++;
    _recompute();
    _mark();
    notifyListeners();
  }

  void close() {
    if (!_open) return;
    _open = false;
    replaceMode = false;
    view.setSearchMarks(const {}, null);
    notifyListeners();
  }

  void setQuery(String q) {
    if (q == _query) return;
    _query = q;
    _recompute(resetCurrent: true);
    _mark();
    notifyListeners();
  }

  void setOptions({
    bool? matchCase,
    bool? wholeWord,
    Set<SearchField>? fields,
  }) {
    _matchCase = matchCase ?? _matchCase;
    _wholeWord = wholeWord ?? _wholeWord;
    if (fields != null && fields.isNotEmpty) _fields = fields;
    _recompute(resetCurrent: true);
    _mark();
    notifyListeners();
  }

  /// Nächster Treffer (Enter / F3).
  void next() => _step(1);

  /// Voriger Treffer (Umschalt+Enter / Umschalt+F3).
  void previous() => _step(-1);

  void _step(int d) {
    _recompute();
    if (_topics.isEmpty) return;
    if (_armed && _current >= 0) {
      // Nach dem Tippen ist der nächste Treffer nur markiert – Enter springt
      // zuerst genau dorthin.
      _armed = false;
      if (d < 0) _current = (_current - 1) % _topics.length;
    } else {
      _current = _current < 0
          ? (d > 0 ? 0 : _topics.length - 1)
          : (_current + d) % _topics.length;
    }
    _goto();
  }

  /// „Alles suchen" (Referenz: Fernglas ▸ Alles suchen): wählt alle Zweige
  /// mit Treffern aus und klappt den Weg dorthin auf. Liefert die Anzahl.
  int selectAllHits() {
    _recompute();
    if (_topics.isEmpty) return 0;
    final drill = view.drillRootId;
    if (drill != null) view.showOtherBranches();
    final closed = <Topic>{};
    // Gemeinsame Wege nur einmal hochlaufen: ab einem besuchten Thema ist der
    // Rest des Wegs schon erfasst.
    final seen = <Topic>{};
    for (final id in _topics) {
      final t = doc.findById(id);
      if (t == null) continue;
      Topic? p = doc.parentOf(t) ?? doc.calloutOwnerOf(t);
      while (p != null && seen.add(p)) {
        if (p.collapsed) closed.add(p);
        p = doc.parentOf(p) ?? doc.calloutOwnerOf(p);
      }
    }
    if (closed.isNotEmpty) {
      doc.mutate('Zu den Treffern aufklappen', () {
        for (final c in closed) {
          c.collapsed = false;
        }
      });
    }
    doc.setSelection(_topics);
    _armed = true;
    _mark();
    notifyListeners();
    return _topics.length;
  }

  /// Aktueller Treffer ist nur vorgemerkt (noch nicht angesprungen).
  bool _armed = false;

  /// Ersetzt im aktuellen Treffer-Zweig und springt weiter.
  int replaceCurrent() {
    _recompute();
    if (_topics.isEmpty) return 0;
    if (_current < 0 || _armed) {
      // Erst zum Treffer springen, dann ersetzen (wie Office und die Referenz).
      if (_current < 0) _current = 0;
      _goto();
    }
    final id = _topics[_current];
    final t = doc.findById(id);
    if (t == null) return 0;
    var n = 0;
    doc.mutate('Ersetzen', () => n = replaceInTopic(t, _q, replacement));
    _recompute();
    if (_topics.isNotEmpty) {
      // Gleicher Index zeigt jetzt auf den nächsten Treffer-Zweig.
      _current = _topics.contains(id)
          ? _topics.indexOf(id)
          : _current.clamp(0, _topics.length - 1);
      _goto();
    } else {
      _current = -1;
      _mark();
    }
    notifyListeners();
    return n;
  }

  /// Ersetzt alle Treffer (ein Undo-Schritt). Liefert die Anzahl.
  int replaceAll() {
    _recompute();
    if (_topics.isEmpty) return 0;
    var n = 0;
    final topics = _topics.map(doc.findById).whereType<Topic>().toList();
    doc.mutate('Alle ersetzen', () {
      for (final t in topics) {
        n += replaceInTopic(t, _q, replacement);
      }
    });
    _recompute(resetCurrent: true);
    _mark();
    notifyListeners();
    return n;
  }

  void _goto() {
    final id = currentId;
    if (id == null) return;
    final t = doc.findById(id);
    if (t == null) return;
    _armed = false;
    // Außerhalb des allein eingeblendeten Zweigs? Dann alles zeigen.
    final drill = view.drillRootId;
    if (drill != null && id != drill) {
      final d = doc.findById(drill);
      if (d != null && !doc.isAncestor(d, t)) view.showOtherBranches();
    }
    // Eingeklappte Zweige auf dem Weg aufklappen (wie die Referenz).
    final closed = <Topic>[];
    Topic? p = doc.parentOf(t) ?? doc.calloutOwnerOf(t);
    while (p != null) {
      if (p.collapsed) closed.add(p);
      p = doc.parentOf(p);
    }
    if (closed.isNotEmpty) {
      doc.mutate('Zum Treffer aufklappen', () {
        for (final c in closed) {
          c.collapsed = false;
        }
      });
    }
    doc.select(id);
    tab.canvas.centerOnTopic(id);
    _mark();
    notifyListeners();
  }

  void _mark() {
    if (!_open) return;
    view.setSearchMarks(_topics.toSet(), currentId);
  }

  void _recompute({bool resetCurrent = false}) {
    if (!resetCurrent && _revision == doc.revision) return;
    _revision = doc.revision;
    final prev = currentId;
    final visible = unfilteredTopics(doc.map);
    _hits = findHits(visible, _q);
    final seen = <String>{};
    _topics = [
      for (final h in _hits)
        if (seen.add(h.topicId)) h.topicId,
    ];
    if (resetCurrent || prev == null) {
      _current = -1;
      _armed = true;
      // Beim Tippen: ersten Treffer ab der Auswahl markieren, nicht springen.
      if (_topics.isNotEmpty) _current = _firstFromSelection(visible);
    } else {
      _current = _topics.indexOf(prev);
    }
  }

  int _firstFromSelection(List<Topic> order) {
    final sel = doc.primaryId;
    if (sel == null) return 0;
    final hit = _topics.toSet();
    final start = order.indexWhere((t) => t.id == sel);
    if (start < 0) return 0;
    for (var i = 0; i < order.length; i++) {
      final t = order[(start + i) % order.length];
      if (hit.contains(t.id)) return _topics.indexOf(t.id);
    }
    return 0;
  }

  void _onDocument() {
    if (!_open || _revision == doc.revision) return;
    _recompute();
    _mark();
    notifyListeners();
  }
}
