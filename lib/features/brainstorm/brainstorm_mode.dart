// Brainstorming-Modus wie in Referenz 17 (Aufgabenbereich „Brainstorming":
// 1. Herausforderung definieren · 2. Ideen entwickeln · 3. Kategorisieren).
//
// Ideen landen als **freie Anmerkungen** mit Glühbirnen-Symbol
// (`${kUrn}Lightbulb`) in einer „Ideen-Wolke" unter der Map – also als
// echte .mmap-Daten, die jede Referenz-Version öffnet. Einsortieren = Idee auf
// einen Zweig ziehen (wird Unterzweig). Gruppen sind freie Anmerkungen ohne
// Symbol, deren Unterzweige die Ideen sind.
//
// Sitzungszustand (Schritt, Timer, aktive Gruppe) je Map; jede Änderung an
// der Map ist ein eigener Undo-Schritt.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show EdgeInsets;

import '../../design/icons/stock_icons.dart';
import '../../document/map_document.dart';
import '../../format/mmap/mmap_ids.dart';
import '../../model/mind_map.dart';
import '../shell/workspace.dart';

/// Symbol einer Idee (Stock-Icon „Idee" der Referenz).
const ideaIcon = StockIcons.lightbulb;

/// Schritte wie der Brainstorming-Bereich der Referenz.
enum BrainstormStep {
  challenge('Herausforderung', 'Worum geht es? Die Frage wird zum Hauptthema.'),
  ideas('Ideen sammeln', 'So viele Ideen wie möglich – noch nicht bewerten.'),
  sort('Einsortieren', 'Ideen auf Zweige ziehen oder zu Gruppen bündeln.');

  const BrainstormStep(this.label, this.hint);
  final String label;
  final String hint;
}

/// Impulsfragen („Ideenkarten") – eigene Formulierungen.
const ideaPrompts = [
  'Was würde jemand tun, der unbegrenzt Zeit hätte?',
  'Was wäre die billigste Lösung – und die teuerste?',
  'Was lässt sich weglassen, ohne dass etwas fehlt?',
  'Wie würde ein Kind die Aufgabe angehen?',
  'Was hat beim letzten Mal gefehlt?',
  'Was lässt sich kombinieren oder doppelt nutzen?',
  'Was würde schiefgehen – und wie verhindert man es?',
  'Wer könnte helfen oder etwas beisteuern?',
  'Was wäre das genaue Gegenteil der üblichen Lösung?',
  'Was braucht man nur im Notfall?',
  'Wie sähe es in fünf Jahren aus?',
  'Was ist das Wichtigste, wenn nur drei Dinge gingen?',
  'Welche Ideen anderer Bereiche passen hierher?',
  'Was nervt am meisten – und wie verschwindet es?',
];

class BrainstormMode extends ChangeNotifier {
  BrainstormMode._(this.tab);

  static final _states = Expando<BrainstormMode>('BrainstormMode');
  static BrainstormMode of(OpenMap tab) =>
      _states[tab] ??= BrainstormMode._(tab);

  /// Zustand, ohne ihn anzulegen.
  static BrainstormMode? peek(OpenMap? tab) =>
      tab == null ? null : _states[tab];

  final OpenMap tab;
  MapDocument get doc => tab.document;

  bool _active = false;
  bool get active => _active;

  BrainstormStep step = BrainstormStep.ideas;

  /// Gruppe, in die neue Ideen kommen (ID einer freien Anmerkung), null = lose.
  String? groupId;

  int promptIndex = 0;

  /// Ideen dieser Sitzung (für die Position in der Wolke).
  int _placed = 0;

  /// Oberkante der Ideen-Wolke (mm relativ zur Mitte des Hauptthemas).
  double? _cloudTop;

  void start() {
    if (_active) return;
    _active = true;
    _placed = _cloudTopics().length;
    _cloudTop = null;
    step = doc.map.root.text.trim().isEmpty ||
            doc.map.root.text == 'Hauptthema'
        ? BrainstormStep.challenge
        : BrainstormStep.ideas;
    notifyListeners();
  }

  void stop() {
    if (!_active) return;
    _active = false;
    stopTimer();
    notifyListeners();
  }

  /// Ganze Map samt Ideen-Wolke einpassen, unten Platz für die Leiste
  /// ([bottom] Pixel).
  void fitView({double bottom = 260}) {
    final c = tab.canvas;
    if (!c.viewport.hasSize) return;
    c.viewport.fit(
      c.layout.bounds,
      padding: EdgeInsets.fromLTRB(40, 40, 40, bottom),
      maxFitScale: 1.0,
    );
  }

  void setStep(BrainstormStep s) {
    step = s;
    notifyListeners();
  }

  void nextPrompt([int delta = 1]) {
    promptIndex = (promptIndex + delta) % ideaPrompts.length;
    if (promptIndex < 0) promptIndex += ideaPrompts.length;
    notifyListeners();
  }

  // ------------------------------------------------------------ Timer

  Timer? _timer;
  Duration? _total;
  Duration _left = Duration.zero;

  /// Restzeit, null = kein Timer.
  Duration? get timeLeft => _timer == null && _left == Duration.zero
      ? null
      : _left;
  Duration? get timerTotal => _total;
  bool get timerRunning => _timer != null;

  /// Wird gerufen, wenn die Zeit um ist (Shell zeigt eine Meldung).
  VoidCallback? onTimeUp;

  void startTimer(Duration d) {
    _timer?.cancel();
    _total = d;
    _left = d;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => tick());
    notifyListeners();
  }

  /// Eine Sekunde weiter (öffentlich für Tests).
  @visibleForTesting
  void tick() {
    if (_left <= const Duration(seconds: 1)) {
      _left = Duration.zero;
      _timer?.cancel();
      _timer = null;
      _total = null;
      onTimeUp?.call();
    } else {
      _left -= const Duration(seconds: 1);
    }
    notifyListeners();
  }

  void stopTimer() {
    _timer?.cancel();
    _timer = null;
    _total = null;
    _left = Duration.zero;
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  // ------------------------------------------------------------ Map

  /// Herausforderung = Text des Hauptthemas (Schritt 1).
  void setChallenge(String text) {
    final t = text.trim();
    if (t.isEmpty) return;
    doc.setText(doc.map.root.id, t);
    step = BrainstormStep.ideas;
    notifyListeners();
  }

  /// Ist [t] eine Idee (Glühbirne)?
  static bool isIdea(Topic t) => t.icons.contains(ideaIcon);

  /// Gruppen der Wolke: freie Anmerkungen ohne Glühbirne, die Ideen enthalten
  /// oder in dieser Sitzung als Gruppe angelegt wurden.
  List<Topic> get groups => [
    for (final f in doc.map.floatingTopics)
      if (!isIdea(f) && (f.children.any(isIdea) || _groupIds.contains(f.id)))
        f,
  ];

  final Set<String> _groupIds = {};

  /// Ideen, die noch in der Wolke liegen (frei oder in einer Gruppe).
  List<Topic> get cloudIdeas => [
    for (final f in doc.map.floatingTopics) ...[
      if (isIdea(f)) f,
      if (!isIdea(f)) ...f.children.where(isIdea),
    ],
  ];

  /// Alle Ideen der Map (auch schon einsortierte).
  int get ideaCount => doc.map.allTopics.where(isIdea).length;

  List<Topic> _cloudTopics() => [
    for (final f in doc.map.floatingTopics)
      if (isIdea(f) || _groupIds.contains(f.id) || f.children.any(isIdea)) f,
  ];

  /// Position (mm) des nächsten freien Platzes in der Wolke unter der Map.
  (double, double) _nextSlot() {
    _cloudTop ??= _computeCloudTop();
    const cols = 4, colW = 52.0, rowH = 15.0;
    final i = _placed++;
    final col = i % cols, row = i ~/ cols;
    return ((col - (cols - 1) / 2) * colW, _cloudTop! + row * rowH);
  }

  double _computeCloudTop() {
    final layout = tab.canvas.layout;
    final mm = tab.canvas.mmPerPx;
    final root = layout[doc.map.root.id];
    if (root == null) return 60;
    final center = root.rect.center;
    var bottom = root.rect.bottom;
    final floating = {
      for (final f in doc.map.floatingTopics) ...[f.id, ...f.descendants.map((d) => d.id)],
    };
    for (final b in layout.boxes.values) {
      if (floating.contains(b.id)) continue;
      if (b.rect.bottom > bottom) bottom = b.rect.bottom;
    }
    return (bottom - center.dy) * mm + 22;
  }

  /// Neue Idee [text] (in die aktive Gruppe oder lose in die Wolke).
  Topic? addIdea(String text) {
    final s = text.trim();
    if (s.isEmpty) return null;
    final group = groupId == null ? null : doc.findById(groupId!);
    final idea = Topic(id: newMmapId(), text: s)..icons = [ideaIcon];
    if (group != null) {
      doc.mutate('Idee hinzufügen', () {
        group.collapsed = false;
        group.children.add(idea);
      });
    } else {
      final (x, y) = _nextSlot();
      idea
        ..offsetX = x
        ..offsetY = y;
      doc.mutate('Idee hinzufügen', () => doc.map.floatingTopics.add(idea));
    }
    notifyListeners();
    return idea;
  }

  /// Neue Gruppe (freie Anmerkung) in der Wolke; wird aktive Gruppe.
  Topic addGroup(String name) {
    final (x, y) = _nextSlot();
    final g = Topic(id: newMmapId(), text: name.trim())
      ..offsetX = x
      ..offsetY = y;
    doc.mutate('Ideengruppe anlegen', () => doc.map.floatingTopics.add(g));
    _groupIds.add(g.id);
    groupId = g.id;
    notifyListeners();
    return g;
  }

  /// Schritt 3: alle Gruppen als Hauptzweige an das Hauptthema hängen
  /// (Referenz: „Kategorisieren"). Liefert die Zahl der Gruppen.
  int groupsToMainTopics() {
    final gs = groups;
    if (gs.isEmpty) return 0;
    doc.mutate('Gruppen als Hauptzweige', () {
      for (final g in gs) {
        doc.map.floatingTopics.remove(g);
        g
          ..offsetX = null
          ..offsetY = null;
        doc.map.root.children.add(g);
      }
    });
    groupId = null;
    notifyListeners();
    return gs.length;
  }

  /// Ideen-Symbol an allen Zweigen entfernen (nach dem Einsortieren).
  int clearIdeaMarks() {
    final ideas = doc.map.allTopics.where(isIdea).toList();
    if (ideas.isEmpty) return 0;
    doc.mutate('Ideen-Symbole entfernen', () {
      for (final t in ideas) {
        t.icons = [...t.icons]..remove(ideaIcon);
      }
    });
    notifyListeners();
    return ideas.length;
  }
}
