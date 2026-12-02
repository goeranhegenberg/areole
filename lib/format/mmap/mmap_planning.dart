// Planungsdaten im .mmap-Format, die nicht in `ap:Task` stehen:
//
//  * **Map-Kalender** am Hauptthema im `cor:Custom` der Aufgabenplanung
//    (`Uri="http://schemas.iaresearch.com/PTMAddin"`):
//    `cst0:Calendar="0111101;46380.000000"` und `cst0:WorkHours="6"`
//    (aus einer per COM in Referenz 17.1 erzeugten Vergleichsdatei).
//  * **Aufrollen-Zweig** („Aufgabeninfo bis hierhin aufrollen"):
//    `cor:Custom Uri="http://schemas.iaresearch.com/JCVGantt"` mit
//    `cst0:Filtered="FALSE" cst0:AlreadyDefined="TRUE"` am Zweig, alle Zweige
//    darunter tragen `cst0:AlreadyDefined="TRUE"`. Die berechneten Werte stehen
//    im `ap:Task` des Zweigs mit `…ReadOnly="true"` und Einheit Minute.
//    Geprüft per COM: ohne `Filtered` ist der Zweig kein Aufrollen-Zweig,
//    Ausschalten entfernt alle diese `cor:Custom` und die Aufgabeninfo.
//  * **Aufgaben-Hervorhebung** („Kalender- und Anzeigeoptionen" →
//    Aufgabenanzeige) im selben `cor:Custom` am Hauptthema:
//    `cst0:HighlightRollupOnly="0"` = alle Zweige (fehlt es oder "1": nur
//    aufgerollte Zweige); je Zustand `cst0:PtmHas…FillColor` ("1" = an, sonst
//    aus, fehlt es: an mit Standardfarbe) und `cst0:Ptm…FillColor` als
//    Dezimalzahl im Windows-Format 0x00BBGGRR (nur gelesen, wenn `PtmHas…`
//    "1" ist). Per COM mit Referenz 17.1.178 geprüft (Lesen, Standardwerte;
//    neue Maps der Referenz tragen `HighlightRollupOnly="0"`).
//
// Wie überall wird nur gepatcht, was sich gegenüber der Quelle geändert hat.

import 'package:xml/xml.dart';

import '../../model/mind_map.dart';
import 'mmap_structure.dart' show taskDependencyUri;
import 'mmap_xml.dart';

/// URI der Gantt-Daten der Aufgabenplanung (Aufrollen-Zweige).
const taskGanttUri = 'http://schemas.iaresearch.com/JCVGantt';

// ---------------------------------------------------------------------------
// Map-Kalender
// ---------------------------------------------------------------------------

/// Map-Kalender am Hauptthema [rootTopic], null = keiner in der Datei.
MapCalendar? readMapCalendar(XmlElement? rootTopic) {
  final c = corCustom(rootTopic, taskDependencyUri);
  if (c == null) return null;
  return MapCalendar.decode(
    customAttr(c, 'Calendar'),
    customAttr(c, 'WorkHours'),
  );
}

/// Schreibt den Map-Kalender [cal] an das Hauptthema (nur bei Änderung
/// gegenüber [orig]). null entfernt die beiden Attribute.
void patchMapCalendar(
  XmlElement rootTopic,
  MapCalendar? cal,
  MapCalendar? orig,
) {
  if (cal == orig) return;
  var c = corCustom(rootTopic, taskDependencyUri);
  if (cal == null) {
    if (c == null) return;
    setCustomAttr(c, taskDependencyUri, 'Calendar', null);
    setCustomAttr(c, taskDependencyUri, 'WorkHours', null);
    return;
  }
  if (c == null) {
    c = newCorCustom(taskDependencyUri, {});
    insertOrdered(rootTopic, c, topicChildOrder);
  }
  setCustomAttr(c, taskDependencyUri, 'Calendar', cal.encode());
  setCustomAttr(c, taskDependencyUri, 'WorkHours', '${cal.workHours}');
  c.setAttribute('Dirty', dirtyTrue);
}

// ---------------------------------------------------------------------------
// Aufrollen
// ---------------------------------------------------------------------------

/// Ist [topic] ein Aufrollen-Zweig (`JCVGantt` mit `Filtered`)?
bool readTaskRollup(XmlElement topic) {
  final c = corCustom(topic, taskGanttUri);
  return c != null && customAttr(c, 'Filtered') != null;
}

/// Kennzeichnet [topic] als Aufrollen-Zweig bzw. hebt das auf.
void patchTaskRollup(XmlElement topic, bool rollup) {
  final c = corCustom(topic, taskGanttUri);
  if (!rollup) {
    if (c != null) topic.children.remove(c);
    return;
  }
  if (c == null) {
    insertOrdered(
      topic,
      newCorCustom(taskGanttUri, {'Filtered': 'FALSE', 'AlreadyDefined': 'TRUE'}),
      topicChildOrder,
    );
    return;
  }
  setCustomAttr(c, taskGanttUri, 'Filtered', 'FALSE');
  setCustomAttr(c, taskGanttUri, 'AlreadyDefined', 'TRUE');
}

/// Zweig unterhalb eines Aufrollen-Zweigs: `AlreadyDefined="TRUE"` wie die
/// Referenz ([inBranch]); [clear] entfernt die Markierung (Aufrollen
/// wurde am Oberzweig ausgeschaltet).
void patchRollupBranchMark(XmlElement topic, {required bool inBranch, bool clear = false}) {
  final c = corCustom(topic, taskGanttUri);
  if (inBranch) {
    if (c == null) {
      insertOrdered(
        topic,
        newCorCustom(taskGanttUri, {'AlreadyDefined': 'TRUE'}),
        topicChildOrder,
      );
    }
    return;
  }
  if (clear && c != null && customAttr(c, 'Filtered') == null) {
    topic.children.remove(c);
  }
}

// ---------------------------------------------------------------------------
// Aufgaben-Hervorhebung
// ---------------------------------------------------------------------------

const _rollupOnlyAttr = 'HighlightRollupOnly';

/// Attributnamen (Farbe, Schalter) je Zustand.
(String, String) _highlightAttrs(TaskHighlightKind k) => switch (k) {
      TaskHighlightKind.pastDue => ('PtmPastDueFillColor', 'PtmHasPastDueFillColor'),
      TaskHighlightKind.atRisk => ('PtmAtRiskFillColor', 'PtmHasAtRiskFillColor'),
      TaskHighlightKind.completed => ('PtmCompletedFillColor', 'PtmHasCompletedFillColor'),
    };

/// Farbe im Windows-Format (Dezimal, 0x00BBGGRR) → ARGB; Unlesbares wird wie
/// in der Referenz schwarz.
Argb argbFromColorRef(String? value) {
  final c = (int.tryParse(value?.trim() ?? '') ?? 0) & 0xffffff;
  return 0xff000000 |
      ((c & 0xff) << 16) |
      (c & 0xff00) |
      ((c >> 16) & 0xff);
}

/// ARGB → Windows-Farbe als Dezimaltext (0x00BBGGRR).
String colorRefFromArgb(Argb argb) =>
    '${((argb & 0xff) << 16) | (argb & 0xff00) | ((argb >> 16) & 0xff)}';

/// Alle Zweige hervorheben (`HighlightRollupOnly="0"` am Hauptthema)?
bool readTaskHighlightAll(XmlElement? rootTopic) {
  final c = corCustom(rootTopic, taskDependencyUri);
  return c != null && customAttr(c, _rollupOnlyAttr) == '0';
}

/// Farben der Aufgaben-Hervorhebung am Hauptthema.
TaskHighlightColors readTaskHighlightColors(XmlElement? rootTopic) {
  final c = corCustom(rootTopic, taskDependencyUri);
  if (c == null) return TaskHighlightColors.standard;
  var colors = TaskHighlightColors.standard;
  for (final k in TaskHighlightKind.values) {
    final (color, has) = _highlightAttrs(k);
    final on = customAttr(c, has);
    if (on == null) continue;
    final value = customAttr(c, color);
    colors = colors.withColor(
      k,
      on != '1'
          ? null
          : (value == null
              ? TaskHighlightColors.defaultOf(k)
              : argbFromColorRef(value)),
    );
  }
  return colors;
}

/// Schreibt Schalter und Farben der Aufgaben-Hervorhebung an das Hauptthema
/// (nur bei Änderung gegenüber [origAll]/[origColors]). Standardfarben
/// stehen wie in neuen Dateien der Referenz gar nicht in der Datei.
void patchTaskHighlights(
  XmlElement rootTopic, {
  required bool all,
  required TaskHighlightColors colors,
  required bool origAll,
  required TaskHighlightColors origColors,
}) {
  if (all == origAll && colors == origColors) return;
  var c = corCustom(rootTopic, taskDependencyUri);
  if (c == null) {
    if (!all && colors.isStandard) return;
    c = newCorCustom(taskDependencyUri, {});
    insertOrdered(rootTopic, c, topicChildOrder);
  }
  if (all != origAll) {
    setCustomAttr(c, taskDependencyUri, _rollupOnlyAttr, all ? '0' : '1');
  }
  for (final k in TaskHighlightKind.values) {
    final v = colors.colorOf(k);
    if (v == origColors.colorOf(k)) continue;
    final (color, has) = _highlightAttrs(k);
    if (v == TaskHighlightColors.defaultOf(k)) {
      setCustomAttr(c, taskDependencyUri, has, null);
      setCustomAttr(c, taskDependencyUri, color, null);
    } else if (v == null) {
      setCustomAttr(c, taskDependencyUri, has, '0');
    } else {
      setCustomAttr(c, taskDependencyUri, has, '1');
      setCustomAttr(c, taskDependencyUri, color, colorRefFromArgb(v));
    }
  }
  c.setAttribute('Dirty', dirtyTrue);
}
