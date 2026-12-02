// Markierungsliste einer Map („Markierungsliste" der Referenz, in der Datei
// `ap:MarkersSetGroup`). Reines Dart, keine Flutter-Imports.
//
// Die Liste ist die Legende der Map: Sie gibt Symbolen, Prioritäten,
// Fortschrittsstufen und Farben eine Bedeutung („Flagge grün = Ja") und legt
// fest, welche Symbole eine Gruppe bilden (Klick am Zweig schaltet in der
// Gruppe weiter; bei „einander ausschließend" nur ein Symbol je Zweig).
// Die Symbole am Zweig selbst stehen in `Topic.icons`.
//
// `id` ist die `OId` des Eintrags (null = neu, der Writer vergibt
// eine). `source` hält das Original-XML (nur vom format-Layer gelesen).

import '../format/mmap/format_ids.dart';
import 'mind_map.dart';

/// Ein Symbol mit Bedeutung (`ap:IconMarker`, `xsi:type="ap:StockIconMarker"`).
class IconMarkerDef {
  IconMarkerDef({required this.urn, this.name = '', this.id, this.source});

  /// Stock-Icon-URN, z. B. `${kUrn}FlagGreen`.
  String urn;

  /// Bedeutung (Anzeigename), z. B. „Ja".
  String name;
  String? id;
  Object? source;

  IconMarkerDef copy() =>
      IconMarkerDef(urn: urn, name: name, id: id, source: source);
}

/// Symbolgruppe (`ap:IconMarkersSet`), z. B. „Flaggen".
class IconMarkerGroup {
  IconMarkerGroup({
    required this.name,
    List<IconMarkerDef>? markers,
    this.exclusive = true,
    this.id,
    this.source,
  }) : markers = markers ?? [];

  String name;
  List<IconMarkerDef> markers;

  /// „Einander ausschließend": höchstens ein Symbol der Gruppe je Zweig
  /// (`IconMarkersSetOptions MutuallyExclusive`, Standard true).
  bool exclusive;
  String? id;
  Object? source;

  bool contains(String urn) => markers.any((m) => m.urn == urn);

  IconMarkerGroup copy() => IconMarkerGroup(
    name: name,
    markers: markers.map((m) => m.copy()).toList(),
    exclusive: exclusive,
    id: id,
    source: source,
  );
}

/// Benannte Farbe (`ap:FillColorMarker` / `ap:TextColorMarker`).
class ColorMarkerDef {
  ColorMarkerDef({required this.color, this.name = '', this.id, this.source});
  Argb color;
  String name;
  String? id;
  Object? source;

  ColorMarkerDef copy() =>
      ColorMarkerDef(color: color, name: name, id: id, source: source);
}

/// Benannter Wert (Fortschritt 0…100 bzw. Priorität 1…9).
class ValueMarkerDef {
  ValueMarkerDef({required this.value, this.name = '', this.id, this.source});
  int value;
  String name;
  String? id;
  Object? source;

  ValueMarkerDef copy() =>
      ValueMarkerDef(value: value, name: name, id: id, source: source);
}

/// Benannter Eintrag ohne Wert (Ressourcen-Legende).
class NamedMarkerDef {
  NamedMarkerDef({
    required this.name,
    this.id,
    this.source,
    this.availability,
  });
  String name;
  String? id;
  Object? source;

  /// Ressourcen: Verfügbarkeit in Stunden je Woche
  /// (`ap:ResourceAvailability Availability`), null = Standard 40 h.
  int? availability;

  NamedMarkerDef copy() => NamedMarkerDef(
    name: name,
    id: id,
    source: source,
    availability: availability,
  );
}

/// Die Markierungsliste. Überschriften sind null, wenn die Datei sie nicht
/// enthält (dann zeigt die UI den Standardnamen der Referenz).
class MarkerList {
  MarkerList({
    List<IconMarkerGroup>? groups,
    List<IconMarkerDef>? singleIcons,
    List<ColorMarkerDef>? fillColors,
    List<ColorMarkerDef>? textColors,
    List<ValueMarkerDef>? progress,
    List<ValueMarkerDef>? priorities,
    List<NamedMarkerDef>? resources,
    this.singleIconsName,
    this.fillColorsName,
    this.textColorsName,
    this.progressName,
    this.priorityName,
    this.resourcesName,
    this.source,
  }) : groups = groups ?? [],
       singleIcons = singleIcons ?? [],
       fillColors = fillColors ?? [],
       textColors = textColors ?? [],
       progress = progress ?? [],
       priorities = priorities ?? [],
       resources = resources ?? [];

  List<IconMarkerGroup> groups;
  List<IconMarkerDef> singleIcons;
  List<ColorMarkerDef> fillColors;
  List<ColorMarkerDef> textColors;
  List<ValueMarkerDef> progress;
  List<ValueMarkerDef> priorities;
  List<NamedMarkerDef> resources;

  String? singleIconsName;
  String? fillColorsName;
  String? textColorsName;
  String? progressName;
  String? priorityName;
  String? resourcesName;

  /// Opakes Original-`ap:MarkersSetGroup`.
  Object? source;

  /// Standard der Referenz 17 (`Standard.mmms`, deutsch).
  factory MarkerList.standard() {
    IconMarkerDef i(String type, String name) =>
        IconMarkerDef(urn: '$kUrn$type', name: name);
    return MarkerList(
      groups: [
        IconMarkerGroup(
          name: 'Flaggen',
          markers: [
            i('FlagGreen', 'Ja'),
            i('FlagYellow', 'Vielleicht'),
            i('FlagOrange', 'Diskussion'),
            i('FlagRed', 'Risiko'),
            i('FlagPurple', 'Verschieben'),
            i('FlagBlue', 'Rückstellen'),
            i('FlagBlack', 'Nein'),
          ],
        ),
        IconMarkerGroup(
          name: 'Pfeile',
          markers: [
            i('ArrowUp', 'Auf'),
            i('ArrowDown', 'Nach unten'),
            i('ArrowLeft', 'Links'),
            i('ArrowRight', 'Rechts'),
          ],
        ),
        IconMarkerGroup(
          name: 'Smileys',
          markers: [
            i('SmileyHappy', 'Glücklich'),
            i('SmileyNeutral', 'Neutral'),
            i('SmileySad', 'Verärgert'),
          ],
        ),
      ],
      singleIconsName: 'Einzelne Symbole',
      singleIcons: [
        i('ThumbsUp', 'Pro'),
        i('ThumbsDown', 'Contra'),
        i('QuestionMark', 'Frage'),
        i('ExclamationMark', 'Achtung'),
        i('JudgeHammer', 'Entscheidung'),
        i('Calendar', 'Datum'),
        i('Dollar', 'Kosten'),
        i('Emergency', 'Alarm'),
      ],
      fillColorsName: 'Füllfarben',
      textColorsName: 'Schriftfarben',
      progressName: 'Status',
      progress: [
        ValueMarkerDef(value: 0, name: 'Nicht fertig'),
        ValueMarkerDef(value: 25, name: 'Zu einem Viertel fertig'),
        ValueMarkerDef(value: 50, name: 'Zur Hälfte fertig'),
        ValueMarkerDef(value: 75, name: 'Zu drei Vierteln fertig'),
        ValueMarkerDef(value: 100, name: 'Fertig'),
      ],
      priorityName: 'Priorität',
      priorities: [
        for (var p = 1; p <= 5; p++)
          ValueMarkerDef(value: p, name: 'Priorität $p'),
      ],
      resourcesName: 'Ressourcen',
    );
  }

  // ------------------------------------------------------------ Abfragen

  /// Gruppe, zu der [urn] gehört (null = Einzelsymbol oder unbekannt).
  IconMarkerGroup? groupOf(String urn) {
    for (final g in groups) {
      if (g.contains(urn)) return g;
    }
    return null;
  }

  /// Nächstes Symbol der Gruppe von [urn] (Klick am Zweig), null = keine Gruppe.
  String? nextInGroup(String urn) {
    final g = groupOf(urn);
    if (g == null || g.markers.length < 2) return null;
    final i = g.markers.indexWhere((m) => m.urn == urn);
    return g.markers[(i + 1) % g.markers.length].urn;
  }

  /// Bedeutung eines Symbols laut Liste (null = nicht in der Liste).
  String? iconName(String urn) {
    for (final g in groups) {
      for (final m in g.markers) {
        if (m.urn == urn) return m.name;
      }
    }
    for (final m in singleIcons) {
      if (m.urn == urn) return m.name;
    }
    return null;
  }

  String? progressLabel(int value) {
    for (final m in progress) {
      if (m.value == value) return m.name;
    }
    return null;
  }

  String? priorityLabel(int value) {
    for (final m in priorities) {
      if (m.value == value) return m.name;
    }
    return null;
  }

  /// Ist [urn] irgendwo in der Liste?
  bool containsIcon(String urn) =>
      groupOf(urn) != null || singleIcons.any((m) => m.urn == urn);

  // ------------------------------------------------------------ Vergleich

  /// Inhaltlich gleich (ohne `source`)? Grundlage für „nur Geändertes patchen".
  bool sameAs(MarkerList o) {
    bool icons(List<IconMarkerDef> a, List<IconMarkerDef> b) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (a[i].urn != b[i].urn || a[i].name != b[i].name) return false;
        if (a[i].id != b[i].id) return false;
      }
      return true;
    }

    bool colors(List<ColorMarkerDef> a, List<ColorMarkerDef> b) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (a[i].color != b[i].color || a[i].name != b[i].name) return false;
        if (a[i].id != b[i].id) return false;
      }
      return true;
    }

    bool values(List<ValueMarkerDef> a, List<ValueMarkerDef> b) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (a[i].value != b[i].value || a[i].name != b[i].name) return false;
        if (a[i].id != b[i].id) return false;
      }
      return true;
    }

    if (groups.length != o.groups.length) return false;
    for (var i = 0; i < groups.length; i++) {
      final a = groups[i], b = o.groups[i];
      if (a.name != b.name || a.exclusive != b.exclusive || a.id != b.id) {
        return false;
      }
      if (!icons(a.markers, b.markers)) return false;
    }
    if (resources.length != o.resources.length) return false;
    for (var i = 0; i < resources.length; i++) {
      if (resources[i].name != o.resources[i].name ||
          resources[i].id != o.resources[i].id ||
          resources[i].availability != o.resources[i].availability) {
        return false;
      }
    }
    return icons(singleIcons, o.singleIcons) &&
        colors(fillColors, o.fillColors) &&
        colors(textColors, o.textColors) &&
        values(progress, o.progress) &&
        values(priorities, o.priorities) &&
        singleIconsName == o.singleIconsName &&
        fillColorsName == o.fillColorsName &&
        textColorsName == o.textColorsName &&
        progressName == o.progressName &&
        priorityName == o.priorityName &&
        resourcesName == o.resourcesName;
  }

  MarkerList copy() => MarkerList(
    groups: groups.map((g) => g.copy()).toList(),
    singleIcons: singleIcons.map((m) => m.copy()).toList(),
    fillColors: fillColors.map((m) => m.copy()).toList(),
    textColors: textColors.map((m) => m.copy()).toList(),
    progress: progress.map((m) => m.copy()).toList(),
    priorities: priorities.map((m) => m.copy()).toList(),
    resources: resources.map((m) => m.copy()).toList(),
    singleIconsName: singleIconsName,
    fillColorsName: fillColorsName,
    textColorsName: textColorsName,
    progressName: progressName,
    priorityName: priorityName,
    resourcesName: resourcesName,
    source: source,
  );
}

/// Bekannte Standardnamen, deren Umlaute ältere Versionen beim Speichern
/// als `U+FFFD` zerstört haben („R�ckstellen"). Nur für die Anzeige -
/// die Datei bleibt unverändert, bis der Nutzer den Namen selbst ändert.
const _repairs = <String, String>{
  'R�ckstellen': 'Rückstellen',
  'Gl�cklich': 'Glücklich',
  'Ver�rgert': 'Verärgert',
  'F�llfarben': 'Füllfarben',
  'Zur H�lfte fertig': 'Zur Hälfte fertig',
  'Priorit�t': 'Priorität',
  'G�ran': 'Göran',
};

/// Anzeigename: repariert bekannte kaputte Umlaute, sonst unverändert.
String markerDisplayName(String name) {
  if (!name.contains('�')) return name;
  final direct = _repairs[name];
  if (direct != null) return direct;
  var out = name;
  for (final e in _repairs.entries) {
    out = out.replaceAll(e.key, e.value);
  }
  return out;
}
