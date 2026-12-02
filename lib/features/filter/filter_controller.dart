// Filter-Sitzung einer geöffneten Map: aktuelle Kriterien, Modus
// (Nur Treffer / Abblenden / Ausblenden) und manuell ausgeblendete Zweige.
// Der eigentliche Filterzustand steht im Dokument (`Topic.hidden/faded`) und
// wird mit der Map gespeichert; Kriterien sind Sitzungszustand.

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../document/map_document.dart';
import '../../document/revision_memo.dart';
import '../../model/mind_map.dart';
import '../shell/workspace.dart';
import '../views/map_view_state.dart';
import 'filter_engine.dart';
import 'topic_filter.dart';

class FilterController extends ChangeNotifier {
  FilterController._(this.tab) {
    doc.addListener(_onDocument);
  }

  static final Expando<FilterController> _all = Expando('FilterController');

  static FilterController of(OpenMap tab) =>
      _all[tab] ??= FilterController._(tab);

  final OpenMap tab;
  MapDocument get doc => tab.document;
  MapViewState get view => MapViewState.of(tab);

  /// Aktuelle Kriterien (werden über [update] geändert).
  final TopicFilter criteria = TopicFilter();
  FilterMode _mode = FilterMode.show;
  FilterMode get mode => _mode;

  /// Zweige, die in dieser Sitzung von Hand ausgeblendet wurden.
  final Set<String> manualHidden = {};

  /// Feste Uhrzeit für Tests (Fälligkeit), sonst jetzt.
  DateTime? now;

  Timer? _debounce;

  /// Zählung je Dokumentstand: Filterleiste, Statusleiste und Befehle fragen
  /// bei jedem Neuaufbau, die Map ändert sich seltener.
  final RevisionMemo<({int hidden, int faded})> _counts = RevisionMemo();
  ({int hidden, int faded}) get _filterCounts =>
      _counts.of(doc, () => filterCounts(doc.map));

  /// Ist die Map gefiltert (Kriterien, manuell oder aus der Datei)?
  bool get isFiltered => hiddenCount > 0 || fadedCount > 0;
  int get hiddenCount => _filterCounts.hidden;
  int get fadedCount => _filterCounts.faded;
  int get matchCount => view.filterMatches.length;

  /// Ändert die Kriterien und wendet sie an. [debounce] für Texteingaben
  /// (ein Undo-Schritt pro Pause statt pro Taste).
  void update(void Function(TopicFilter f) change, {bool debounce = false}) {
    change(criteria);
    notifyListeners();
    _debounce?.cancel();
    if (debounce) {
      _debounce = Timer(const Duration(milliseconds: 350), apply);
    } else {
      apply();
    }
  }

  set mode(FilterMode m) {
    if (m == _mode) return;
    _mode = m;
    notifyListeners();
    if (!criteria.isEmpty) apply();
  }

  /// Wendet die aktuellen Kriterien an (ersetzt einen bestehenden Filter).
  void apply() {
    _debounce?.cancel();
    final matches = applyFilter(
      doc,
      criteria,
      _mode,
      keepHidden: manualHidden,
      now: now,
    );
    view.setFilterMatches(criteria.isEmpty ? const {} : matches);
    notifyListeners();
  }

  /// Sofort-Filter: ersetzt alle Kriterien durch [setup].
  void quick(void Function(TopicFilter f) setup, {FilterMode? mode}) {
    criteria.clear();
    setup(criteria);
    if (mode != null) _mode = mode;
    apply();
  }

  /// Gespeicherte Abfrage anwenden (ersetzt die Kriterien).
  void loadQuery(TopicQuery q) {
    _debounce?.cancel();
    criteria.loadQuery(q);
    apply();
  }

  /// Filter entfernen: Kriterien, manuelle Ausblendungen und Dateifilter.
  void clear() {
    _debounce?.cancel();
    criteria.clear();
    manualHidden.clear();
    clearFilter(doc);
    view.setFilterMatches(const {});
    notifyListeners();
  }

  void hideSelected() {
    manualHidden.addAll(hideSelection(doc));
    notifyListeners();
  }

  void showOnlySelected() {
    showOnlySelection(doc);
    notifyListeners();
  }

  void _onDocument() {
    // Treffer, die es nicht mehr gibt, nicht mehr markieren.
    final m = view.filterMatches;
    if (m.isNotEmpty && m.any((id) => doc.findById(id) == null)) {
      view.setFilterMatches(m.where((id) => doc.findById(id) != null).toSet());
    }
    if (manualHidden.isNotEmpty && !isFiltered) manualHidden.clear();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }
}
