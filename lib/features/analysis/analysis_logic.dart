// Analyseansicht wie das Add-in der Referenz 17 (reines Dart): Bereiche
// (Quadranten bzw. drei diagonale Bänder), Markierung je Bereich, Vorlagen,
// Markierungen auf die Zweige übertragen.
//
// Markierungen stehen in der Datei als Bilddateinamen des Add-ins:
// `StockIcon-<n>.jpg` (n = Symbolnummer der Referenz), `TaskPriorityIcon-<k>`
// (Priorität k), `TaskCompleteIcon-<i>` (Fortschritt aus 0/10/25/35/50/65/75/
// 90/100), `noicon.jpg` = keine.

import 'dart:math' as math;

import '../../format/mmap/format_ids.dart';
import '../../model/mind_map.dart';

/// Symbolnummern der Referenz (1 = unbekannt) → URN-Name.
const _stockNumbers = <String>[
  'Unknown', 'SmileyHappy', 'SmileyNeutral', 'SmileySad', 'SmileyAngry',
  'SmileyScreaming', 'Clock', 'Calendar', 'Letter', 'Email', 'Mailbox',
  'Megaphone', 'House', 'Rolodex', 'Dollar', 'Euro', 'FlagRed', 'FlagBlue',
  'FlagGreen', 'FlagBlack', 'FlagOrange', 'FlagYellow', 'FlagPurple',
  'TrafficLightsRed', 'Marker1', 'Marker2', 'Marker3', 'Marker4', 'Marker5',
  'Marker6', 'Marker7', 'Resource1', 'Resource2', 'PadlockLocked',
  'PadlockUnlocked', 'ArrowUp', 'ArrowRight', 'TwoEndArrow', 'Phone',
  'Cellphone', 'Camera', 'Fax', 'Stop', 'ExclamationMark', 'QuestionMark',
  'ThumbsUp', 'OnHold', 'Hourglass', 'Emergency', 'NoEntry', 'Bomb', 'Key',
  'Glasses', 'JudgeHammer', 'Rocket', 'Scales', 'Redo', 'Lightbulb',
  'CoffeeCup', 'TwoFeet', 'Meeting', 'Check', 'Note', 'ThumbsDown',
  'ArrowLeft', 'ArrowDown', 'Book', 'MagnifyingGlass', 'BrokenConnection',
  'Information', 'Folder',
];

/// Fortschrittswerte der `TaskCompleteIcon-<i>`-Dateien.
const _percentValues = [0, 10, 25, 35, 50, 65, 75, 90, 100];

const kNoMarker = 'noicon.jpg';

/// Markierung einer Bildatei des Add-ins.
sealed class AnalysisMarker {
  const AnalysisMarker();

  static AnalysisMarker? parse(String file) {
    final m = RegExp(r'^(StockIcon|TaskPriorityIcon|TaskCompleteIcon)-(\d+)\.jpg$')
        .firstMatch(file.trim());
    if (m == null) return null;
    final n = int.parse(m.group(2)!);
    switch (m.group(1)) {
      case 'StockIcon':
        if (n < 1 || n > _stockNumbers.length) return null;
        return IconMarker('$kUrn${_stockNumbers[n - 1]}');
      case 'TaskPriorityIcon':
        return n >= 1 && n <= 9 ? PriorityMarker(n) : null;
      default:
        return n >= 0 && n < _percentValues.length
            ? ProgressMarker(_percentValues[n])
            : null;
    }
  }

  /// Dateiname im Format des Add-ins.
  String get file;
}

class IconMarker extends AnalysisMarker {
  const IconMarker(this.urn);
  final String urn;
  @override
  String get file {
    final name = urn.startsWith(kUrn) ? urn.substring(kUrn.length) : urn;
    return 'StockIcon-${_stockNumbers.indexOf(name) + 1}.jpg';
  }
}

class PriorityMarker extends AnalysisMarker {
  const PriorityMarker(this.priority);
  final int priority;
  @override
  String get file => 'TaskPriorityIcon-$priority.jpg';
}

class ProgressMarker extends AnalysisMarker {
  const ProgressMarker(this.percent);
  final int percent;
  @override
  String get file => 'TaskCompleteIcon-${_percentValues.indexOf(percent)}.jpg';
}

/// Auswahl im Dialog „Konfigurieren" (Markierungen je Bereich).
final kMarkerChoices = <String>[
  kNoMarker,
  for (var p = 1; p <= 5; p++) PriorityMarker(p).file,
  for (final v in const [0, 25, 50, 75, 100]) ProgressMarker(v).file,
  for (final n in const [
    'FlagRed', 'FlagYellow', 'FlagGreen', 'FlagBlue', 'FlagOrange',
    'FlagPurple', 'FlagBlack', 'SmileyHappy', 'SmileyNeutral', 'SmileySad',
    'ThumbsUp', 'ThumbsDown', 'QuestionMark', 'ExclamationMark', 'Check',
    'Stop', 'ArrowUp', 'ArrowDown', 'Lightbulb', 'Rocket', 'JudgeHammer',
    'Emergency', 'Dollar', 'Calendar',
  ])
    IconMarker('$kUrn$n').file,
];

/// Bandgrenzen (`analyticslevel` = `x1:y1:…:x4:y4`, Dezimalkomma möglich);
/// leer = Vorgabe des Add-ins.
List<(double, double)> bandPoints(String level) {
  const fallback = [(0.0, 60.0), (40.0, 100.0), (100.0, 40.0), (60.0, 0.0)];
  final parts = level.split(':');
  if (parts.length != 8 || parts.any((p) => p.trim().isEmpty)) return fallback;
  final v = [
    for (final p in parts) double.tryParse(p.trim().replaceAll(',', '.')),
  ];
  if (v.any((x) => x == null)) return fallback;
  return [
    for (var i = 0; i < 4; i++) (v[i * 2]!, v[i * 2 + 1]!),
  ];
}

/// Bereich 1…4 (Quadranten: oben links, oben rechts, unten links, unten
/// rechts) bzw. 1…3 (Bänder von oben rechts nach unten links) für die Lage
/// [x], [y] (0…100, y = 100 oben) – wie `CalcPriority` des Add-ins.
int analysisRegion(AnalysisView v, double x, double y) {
  if (v.usesBands) {
    final p = bandPoints(v.level);
    double lineY((double, double) a, (double, double) b, double x) {
      var dx = a.$1 - b.$1;
      if (dx == 0) dx = 0.01;
      final m = (a.$2 - b.$2) / dx;
      return m * x + (a.$2 - m * a.$1);
    }

    if (y > lineY(p[1], p[2], x)) return 1;
    if (y > lineY(p[0], p[3], x)) return 2;
    return 3;
  }
  if (x > 50 && y > 50) return 2;
  if (y > 50) return 1;
  if (x > 50) return 4;
  return 3;
}

/// Zahl der Bereiche (Quadranten 4, Bänder 3).
int regionCount(AnalysisView v) => v.usesBands ? 3 : 4;

/// Markierung des Bereichs [region] (null = keine).
AnalysisMarker? regionMarker(AnalysisView v, int region) {
  final i = region - 1;
  return i >= 0 && i < v.icons.length ? AnalysisMarker.parse(v.icons[i]) : null;
}

/// Überträgt die Markierungen der Bereiche auf die platzierten Zweige
/// (Referenz: „Markierungen anwenden"): Symbole der Ansicht werden ersetzt,
/// Priorität bzw. Fortschritt gesetzt. Liefert die Zahl geänderter Zweige.
int applyAnalysisMarkersTo(
  AnalysisView v,
  Topic? Function(String id) find,
) {
  final viewIcons = {
    for (final f in v.icons)
      if (AnalysisMarker.parse(f) case IconMarker(:final urn)) urn,
  };
  var changed = 0;
  for (final e in v.placements.entries) {
    if (!e.value.placed) continue;
    final t = find(e.key);
    if (t == null) continue;
    final m = regionMarker(v, analysisRegion(v, e.value.x, e.value.y));
    final before = (List.of(t.icons), t.task.priority, t.task.percentage);
    t.icons = [
      for (final i in t.icons)
        if (!viewIcons.contains(i)) i,
    ];
    switch (m) {
      case IconMarker(:final urn):
        t.icons = [...t.icons, urn];
      case PriorityMarker(:final priority):
        t.task.priority = priority;
      case ProgressMarker(:final percent):
        t.task.percentage = percent;
      case null:
        break;
    }
    if (before.$2 != t.task.priority ||
        before.$3 != t.task.percentage ||
        before.$1.join() != t.icons.join()) {
      changed++;
    }
  }
  return changed;
}

/// Mitte eines Bereichs (zum Einsortieren per Knopf).
(double, double) regionCenter(AnalysisView v, int region) {
  if (v.usesBands) {
    return switch (region) {
      1 => (85.0, 85.0),
      2 => (50.0, 50.0),
      _ => (15.0, 15.0),
    };
  }
  return switch (region) {
    1 => (25.0, 75.0),
    2 => (75.0, 75.0),
    3 => (25.0, 25.0),
    _ => (75.0, 25.0),
  };
}

/// Lage auf 0…100 begrenzen und auf eine Nachkommastelle runden (wie das
/// Add-in).
double clampCoord(double v) =>
    (math.max(0, math.min(100, v)) * 10).roundToDouble() / 10;

/// Vorlagen wie die Analyseansicht-Vorlagen der Referenz 17.
List<AnalysisView> analysisTemplates() => [
  AnalysisView(
    name: 'Zeitmanagement',
    settings: 'markertype=quadrants',
    x: AnalysisAxis(name: 'Dringlichkeit'),
    y: AnalysisAxis(name: 'Wichtigkeit'),
    icons: [
      'TaskPriorityIcon-2.jpg',
      'TaskPriorityIcon-1.jpg',
      'TaskPriorityIcon-4.jpg',
      'TaskPriorityIcon-3.jpg',
    ],
  ),
  AnalysisView(
    name: 'Aufwand contra Auswirkung',
    settings: 'markertype=quadrants',
    x: AnalysisAxis(name: 'Erwartete Auswirkung'),
    y: AnalysisAxis(name: 'Aufwand'),
    areas: ['Aufbewahren', 'Untersuchen', 'Ignorieren', 'Ausführen'],
    icons: [
      'StockIcon-64.jpg',
      'StockIcon-45.jpg',
      'StockIcon-45.jpg',
      'StockIcon-46.jpg',
    ],
  ),
  AnalysisView(
    name: 'SWOT-Analyse',
    settings: 'markertype=bands',
    x: AnalysisAxis(
      name: 'Externes Umfeld',
      high: 'Gelegenheiten',
      low: 'Gefahren',
    ),
    y: AnalysisAxis(name: 'Internes Umfeld', high: 'Stärken', low: 'Schwächen'),
    areas: ['Suchen', 'Ausnutzen', 'Vermeiden', 'Konfrontieren'],
    icons: [
      'TaskPriorityIcon-1.jpg',
      'TaskPriorityIcon-2.jpg',
      'TaskPriorityIcon-3.jpg',
      'TaskPriorityIcon-4.jpg',
    ],
  ),
  AnalysisView(
    name: 'Ideenauswertung',
    settings: 'markertype=bands',
    x: AnalysisAxis(name: 'Realistisch'),
    y: AnalysisAxis(name: 'Kreativ'),
    areas: ['Entwickeln', 'Ausführen', 'Aufbewahren', 'Ergänzen'],
    icons: [
      'TaskPriorityIcon-1.jpg',
      'TaskPriorityIcon-2.jpg',
      'TaskPriorityIcon-3.jpg',
      'TaskPriorityIcon-3.jpg',
    ],
  ),
  AnalysisView(
    name: 'Risiko contra Belohnung',
    type: AnalysisType.twoAxis,
    settings: 'default=false',
    x: AnalysisAxis(name: 'Belohnung'),
    y: AnalysisAxis(name: 'Risiko', highIsGood: false),
    icons: [
      'StockIcon-18.jpg',
      'StockIcon-21.jpg',
      'StockIcon-23.jpg',
      kNoMarker,
    ],
  ),
];
