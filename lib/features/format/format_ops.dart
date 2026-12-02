// Format-Befehle: Form, Füll-/Linienfarbe, Linienform zu Unterzweigen,
// Schrift, Breite, Abstände, „Format übertragen" (Pinsel), „Formatierung
// zurücksetzen" und Map-Designs zuweisen. Jede Änderung = ein Undo-Schritt.

import '../../canvas/map_design.dart';
import '../../document/map_document.dart';
import '../../model/mind_map.dart';

/// Ändert alle ausgewählten Zweige in einem Undo-Schritt.
void formatSelection(
  MapDocument doc,
  String label,
  void Function(Topic t) change,
) {
  final sel = doc.selectedTopics;
  if (sel.isEmpty) return;
  doc.mutate(label, () {
    for (final t in sel) {
      change(t);
    }
  });
}

void setShape(MapDocument doc, TopicShape shape) =>
    formatSelection(doc, 'Zweigform', (t) => t.shape = shape);

void setFillColor(MapDocument doc, Argb? color) =>
    formatSelection(doc, 'Füllfarbe', (t) => t.fillColor = color);

void setLineColor(MapDocument doc, Argb? color) =>
    formatSelection(doc, 'Linienfarbe', (t) => t.lineColor = color);

void setFontColor(MapDocument doc, Argb? color) =>
    formatSelection(doc, 'Schriftfarbe', (t) => t.font.color = color);

/// Schriftgröße in pt (Einheit der Referenz), null = Design.
void setFontSize(MapDocument doc, double? pt) =>
    formatSelection(doc, 'Schriftgröße', (t) => t.font.size = pt);

/// Schriftgröße schrittweise (Referenz: Strg+Umschalt+: / ;).
void growFont(MapDocument doc, {required bool larger, double basePt = 11}) =>
    formatSelection(doc, larger ? 'Schrift größer' : 'Schrift kleiner', (t) {
      final cur = t.font.size ?? basePt;
      const steps = <double>[7, 8, 9, 10, 11, 12, 14, 16, 18, 20, 24, 28, 36, 48];
      double next = cur;
      if (larger) {
        next = steps.firstWhere((s) => s > cur + 0.01, orElse: () => steps.last);
      } else {
        next = steps.lastWhere((s) => s < cur - 0.01, orElse: () => steps.first);
      }
      t.font.size = next;
    });

void setBranchLine(MapDocument doc, BranchLineStyle? style) =>
    formatSelection(doc, 'Linienform', (t) => t.branchLine = style);

/// Bevorzugte Breite in mm (null = Design).
void setWidth(MapDocument doc, double? mm) =>
    formatSelection(doc, 'Breite', (t) => t.width = mm);

void setChildSpacing(MapDocument doc, double? mm) =>
    formatSelection(doc, 'Abstand zu Unterzweigen', (t) => t.childSpacing = mm);

void setSiblingSpacing(MapDocument doc, double? mm) => formatSelection(
    doc, 'Abstand zwischen Unterzweigen', (t) => t.siblingSpacing = mm);

/// Referenz-Befehl „Formatierung löschen" (Strg+Leertaste): zurück zum Design.
void resetFormatting(MapDocument doc) =>
    formatSelection(doc, 'Formatierung löschen', (t) {
      t
        ..font = FontSpec()
        ..fontRanges = []
        ..fillColor = null
        ..lineColor = null
        ..shape = TopicShape.inherit
        ..branchLine = null
        ..width = null
        ..childSpacing = null
        ..siblingSpacing = null;
    });

// ---------------------------------------------------------------------------
// Format übertragen (Pinsel)
// ---------------------------------------------------------------------------

/// Kopiertes Zweigformat (ohne Text, Marker, Layout).
class TopicFormat {
  TopicFormat.of(Topic t)
      : font = t.font.copy(),
        fillColor = t.fillColor,
        lineColor = t.lineColor,
        shape = t.shape,
        branchLine = t.branchLine,
        width = t.width;

  final FontSpec font;
  final Argb? fillColor;
  final Argb? lineColor;
  final TopicShape shape;
  final BranchLineStyle? branchLine;
  final double? width;

  void applyTo(Topic t) {
    t
      ..font = font.copy()
      ..fillColor = fillColor
      ..lineColor = lineColor
      ..shape = shape
      ..branchLine = branchLine
      ..width = width;
  }
}

/// Zustand des Pinsels: einmal (Klick) oder dauerhaft (Doppelklick, Esc
/// beendet) – wie die Referenz.
class FormatBrush {
  TopicFormat? format;
  bool sticky = false;

  bool get active => format != null;

  void pick(Topic t, {bool sticky = false}) {
    format = TopicFormat.of(t);
    this.sticky = sticky;
  }

  /// Überträgt das Format auf [topicId]; liefert true, wenn angewendet.
  bool applyTo(MapDocument doc, String topicId) {
    final f = format;
    final t = doc.findById(topicId);
    if (f == null || t == null) return false;
    doc.mutate('Format übertragen', () => f.applyTo(t));
    doc.select(topicId);
    if (!sticky) format = null;
    return true;
  }

  void stop() {
    format = null;
    sticky = false;
  }
}

// ---------------------------------------------------------------------------
// Map-Designs
// ---------------------------------------------------------------------------

/// Weist ein Map-Design der ganzen Map zu. Wie in der Referenz bleiben einzeln
/// formatierte Zweige unverändert (vorher „Formatierung löschen").
/// Schreibt das Design zusätzlich in die StyleGroup der Datei.
///
/// „Klassisch (Datei)" entfernt die Areole-Kennung; hatte die Map vorher
/// ein Areole-Design, wird die StyleGroup auf den Standard der Referenz gesetzt
/// (das Areole-Design hatte sie überschrieben).
void applyDesign(MapDocument doc, MapDesign design) {
  doc.mutate('Map-Design: ${design.name}', () {
    final m = doc.map;
    if (design.id == classicDesignId || design.id == fileDesignId) {
      final before = MapDesigns.byId(m.designId);
      m.designId = null;
      if (before != null && !before.isClassic) {
        m.style = MapDesigns.klassisch.toMapStyle(m.style);
      }
      return;
    }
    m.designId = design.id;
    m.style = design.toMapStyle(m.style);
  });
}
