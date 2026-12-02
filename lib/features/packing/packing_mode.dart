// Abhak-Modus „Packen" (Konzept §1.1): die Map wird zur Checkliste.
//
// Tippen auf einen Zweig hakt ab (`TaskPercentage` 0 ↔ 100) –
// sonst nichts: keine Auswahl, kein Bearbeiten, kein Verschieben; Ziehen
// verschiebt weiter die Ansicht. Tippen auf einen Oberzweig hakt den ganzen
// Zweig ab bzw. setzt ihn zurück. Gespeichert werden nur echte
// .mmap-Werte, die Referenz sieht die Haken also genauso.
//
// Zustand pro geöffneter Map (Tab); Anzeige über die Fläche
// (`MapCanvasController.tapInterceptor`, `topicDecorator`, `viewFilter`).

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../canvas/canvas_controller.dart';
import '../../design/areole_theme.dart';
import '../../design/icons/task_markers.dart';
import '../../document/map_document.dart';
import '../../layout/map_layout.dart';
import '../../model/mind_map.dart';
import '../../model/task_rollup.dart';
import '../shell/workspace.dart';

/// Fortschritt eines Hauptzweigs für die Kopfzeile.
class BranchProgress {
  const BranchProgress(this.topic, this.done, this.total, this.percent);
  final Topic topic;
  final int done;
  final int total;

  /// Anteil erledigter Einträge, 0…100.
  final int percent;
}

class PackingMode extends ChangeNotifier {
  PackingMode._(this.tab);

  static final _states = Expando<PackingMode>('PackingMode');

  /// Zustand des Tabs [tab] (wird bei Bedarf angelegt).
  static PackingMode of(OpenMap tab) => _states[tab] ??= PackingMode._(tab);

  /// Zustand, ohne ihn anzulegen.
  static PackingMode? peek(OpenMap? tab) => tab == null ? null : _states[tab];

  final OpenMap tab;
  MapDocument get doc => tab.document;
  MapCanvasController get canvas => tab.canvas;

  bool _active = false;
  bool get active => _active;

  bool _onlyOpen = false;

  /// Erledigte Zweige ausblenden (nur Anzeige).
  bool get onlyOpen => _onlyOpen;

  bool _list = false;

  /// Checklisten-Ansicht statt Map (Standard auf dem Handy).
  bool get listView => _list;

  /// Größerer Treffer-Rand auf der Fläche (Map-Pixel).
  static const hitSlop = 10.0;

  void setActive(bool value, {bool? listView}) {
    if (listView != null) _list = listView;
    if (_active == value) {
      notifyListeners();
      return;
    }
    _active = value;
    if (value) {
      if (doc.editingId != null) doc.commitEdit();
      doc.clearSelection();
      canvas
        ..tapInterceptor = _onTap
        ..extraHitSlop = hitSlop
        ..topicDecorator = _decorate;
      _applyFilter();
    } else {
      canvas
        ..tapInterceptor = null
        ..extraHitSlop = 0
        ..topicDecorator = null
        ..viewFilter = null;
    }
    canvas.refresh();
    notifyListeners();
  }

  set onlyOpen(bool v) {
    if (_onlyOpen == v) return;
    _onlyOpen = v;
    _applyFilter();
    notifyListeners();
  }

  set listView(bool v) {
    if (_list == v) return;
    _list = v;
    notifyListeners();
  }

  void _applyFilter() {
    canvas.viewFilter = _active && _onlyOpen ? openOnly : null;
  }

  /// Wird bei jedem Tippen gesetzt (für die Kurzmeldung mit „Rückgängig").
  void Function(String message)? onToggled;

  void _onTap(String id) {
    final msg = toggle(id);
    if (msg != null) onToggled?.call(msg);
  }

  // ------------------------------------------------------------ Abhaken

  /// Hakt [id] ab bzw. setzt zurück. Oberzweig: ganzer Zweig. Liefert eine
  /// Meldung für Sammel-Änderungen (null bei einzelnen Einträgen).
  String? toggle(String id) {
    final t = doc.findById(id);
    if (t == null) return null;
    if (doc.isRoot(t)) {
      return 'Das Hauptthema hakt man nicht ab – zum Zurücksetzen „Alle '
          'Haken zurücksetzen".';
    }
    final r = TaskRollup.of(doc.map);
    if (r.computed(id) == null) {
      // Einzelner Eintrag.
      doc.mutate(
        'Abhaken',
        () => t.task.percentage = (t.task.percentage ?? 0) >= 100 ? 0 : 100,
      );
      return null;
    }
    final done = r.isDone(id);
    final target = done ? 0 : 100;
    var n = 0;
    doc.mutate(done ? 'Zweig zurücksetzen' : 'Zweig abhaken', () {
      void walk(Topic x) {
        if (x.task.percentage != null && x.task.percentage != target) {
          x.task.percentage = target;
          if (x.children.isEmpty) n++;
        }
        x.children.forEach(walk);
      }

      walk(t);
    });
    final name = t.text.replaceAll('\n', ' ');
    return done
        ? '„$name" zurückgesetzt ($n)'
        : '„$name" komplett abgehakt ($n)';
  }

  /// Zahl der Haken (Einträge mit 100 %) in der Map.
  int get checkedCount =>
      doc.map.allTopics.where((t) => (t.task.percentage ?? 0) >= 100).length;

  /// Setzt alle Haken auf 0 % (Zweige ohne Fortschritt bleiben ohne).
  int resetAll() {
    var n = 0;
    final targets = doc.map.allTopics
        .where((t) => t.task.percentage != null && t.task.percentage != 0)
        .toList();
    if (targets.isEmpty) return 0;
    doc.mutate('Alle Haken zurücksetzen', () {
      for (final t in doc.map.allTopics) {
        if (t.task.percentage != null && t.task.percentage != 0) {
          t.task.percentage = 0;
          n++;
        }
      }
    });
    return n;
  }

  // ------------------------------------------------------------ Fortschritt

  TaskRollup get rollup => canvas.rollup;

  /// Gesamt: (erledigt, alle, Prozent).
  (int, int, int) get overall {
    final r = rollup;
    final root = doc.map.root;
    final total = r.totalCount(root.id);
    final done = r.doneCount(root.id);
    return (done, total, total == 0 ? 0 : (done * 100 / total).round());
  }

  /// Fortschritt je Hauptzweig (nur Zweige mit abhakbaren Einträgen).
  List<BranchProgress> get branches {
    final r = rollup;
    return [
      for (final m in doc.map.root.children)
        if (r.totalCount(m.id) > 0)
          BranchProgress(
            m,
            r.doneCount(m.id),
            r.totalCount(m.id),
            (r.doneCount(m.id) * 100 / r.totalCount(m.id)).round(),
          ),
    ];
  }

  // ------------------------------------------------------------ Anzeige

  /// Ansichtsfilter „nur Offenes": blendet erledigte Teilbäume aus.
  MindMap openOnly(MindMap map) {
    final r = TaskRollup.of(map);
    final copy = map.deepCopy();
    void prune(Topic t) {
      t.children.removeWhere((c) => r.isDone(c.id));
      t.children.forEach(prune);
    }

    prune(copy.root);
    copy.floatingTopics.removeWhere((f) => r.isDone(f.id));
    for (final f in copy.floatingTopics) {
      prune(f);
    }
    return copy;
  }

  /// Erledigtes verblasst, der Haken bleibt kräftig (Areolen-Polster).
  void _decorate(Canvas c, TopicBox b, AreolePalette p) {
    if (b.kind == TopicKind.central) return;
    final (percent, computed) = canvas.displayedProgress(b.topic);
    if (percent == null || percent < 100) return;
    final r = b.rect.inflate(3);
    c.drawRRect(
      RRect.fromRectAndRadius(r, const Radius.circular(8)),
      Paint()..color = p.canvas.withValues(alpha: 0.58),
    );
    final ring = b.content.progressRect;
    if (ring != null) {
      final rr = b.abs(ring);
      final big = Rect.fromCenter(
        center: rr.center,
        width: math.max(rr.width, 15),
        height: math.max(rr.height, 15),
      );
      TaskMarkers.paintProgress(
        c,
        big,
        100,
        track: p.chromeLine,
        accent: p.accent,
        done: p.done,
        computed: computed,
      );
    }
  }
}
