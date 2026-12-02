// Maps für die Format-Tests: eine Map, die jedes Merkmal (`MapFeature`)
// nutzt, und Hilfen dazu.

import 'dart:convert';

import 'package:areole/format/codec/icon_mapping.dart';
import 'package:areole/format/codec/map_format.dart';
import 'package:areole/format/mmap/mmap_annotations.dart'
    show customIconSignatureFor;
import 'package:areole/format/mmap/mmap_ids.dart';
import 'package:areole/model/mind_map.dart';

import '../../format/full_map_builder.dart';

/// Symbol Nr. [i] aus einer kleinen, gängigen Auswahl (als URN für
/// `Topic.icons`).
String areoleIconFor(int i) => areoleIconUrn(const [
      'FlagRed', 'FlagGreen', 'Check', 'QuestionMark', 'ExclamationMark', //
      'ThumbsUp', 'SmileyHappy', 'ArrowUp',
    ][i % 8]);

/// Kleines PNG (1×1) als Bild eines eigenen Symbols.
final customIconPng = base64.decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC');

/// Map, die jedes [MapFeature] mindestens einmal nutzt (Grundlage:
/// `buildFullMap` der .mmap-Feldtests, ergänzt um Abhängigkeit,
/// Nummerierung, Filterzustand, Formeln, Formate von Verbindung und
/// Umrandung, Markierungsliste und Design sowie die Funktionen aus Welle 3:
/// weitere Links, Beschriftung, Erinnerung, Kommentare, Smart Fill,
/// Aufrollen, Ressourcenbelastung, Zusammenfassung, Folien, gespeicherte
/// Abfragen, Analyseansicht, Ein-/Ausblenden, eigene Symbole,
/// Hintergrundbild und Map-Kalender).
MindMap fullFeatureMap() {
  final map = buildFullMap();
  final topics = map.root.children;
  final task = topics[0], styled = topics[1], rich = topics[2];
  final layouts = topics.skip(3).toList();

  rich
    ..notesXhtml = '<html xmlns="http://www.w3.org/1999/xhtml"><p><b>Fett</b> '
        'und <i>kursiv</i> &amp; mehr</p><ul><li>Punkt</li></ul></html>'
    ..imagePosition = ImagePosition.above
    ..formulas = ['[Gewicht]=SUM(Children[Gewicht])']
    ..hyperlink = Hyperlink(url: 'Unterlagen/plan.pdf', absolute: false);
  layouts[0].children.first
    ..hidden = true
    ..numbering = TopicNumbering(depth: 2, styles: ['1', 'a', 'i', '1', '1'])
    ..branchLine = BranchLineStyle.elbow
    ..width = 42.5
    ..childSpacing = 6
    ..siblingSpacing = 3.5;
  layouts[1].children.first.faded = true;
  layouts[2]
    ..offsetPinned = true
    ..offsetX = -80
    ..offsetY = 25;

  map.relationships[1]
    ..lineShape = RelationshipLineShape.straight
    ..endArrow = ArrowHead.openArrow
    ..dash = LineDash.dash
    ..lineWidth = 1.5
    ..control1 = const MmPoint(10, -5)
    ..control2 = const MmPoint(-12.5, 4)
    ..autoRoute = false;
  map.relationships.add(Relationship(
    id: newMmapId(),
    fromId: task.id,
    toId: styled.id,
    dependency: TaskDependency.finishToStart,
  ));
  map.boundaries.first
    ..shape = BoundaryShape.scallops
    ..dash = LineDash.roundDot
    ..lineWidth = 2;
  map
    ..designId = 'kaktus'
    ..markerList = MarkerList.standard()
    ..metadata.created = DateTime(2026, 11, 2, 8, 30);

  // Welle 3.
  rich
    ..moreLinks = [Hyperlink(url: 'https://example.org/zweiter-link')]
    ..comments = [
      TopicComment(
        text: 'Passt so',
        author: 'Kim',
        email: 'kim@example.org',
        dateTime: DateTime(2026, 11, 3, 10, 15),
      ),
    ]
    ..smartFill = [
      SmartFillRule(
        property: 'Gewicht',
        op: SmartFillOp.greater,
        value: 1,
        color: 0xffff0000,
      ),
    ];
  styled.label = 'Anker';
  task
    ..reminder = TopicReminder(
      due: DateTime(2026, 11, 19, 9),
      subject: 'Packen',
      leadMinutes: 30,
      recurrence: ReminderRecurrence.weekly,
    )
    ..task.resourceLoads = {'Elke': 50};
  layouts[1].ignoreFilters = true;
  final rolled = layouts[3];
  // Werte im Map-Kalender unten (7 Stunden je Werktag).
  rolled.children[0].task
    ..startDate = DateTime(2026, 11, 9)
    ..dueDate = DateTime(2026, 11, 9, 7)
    ..durationMinutes = 420;
  rolled.task
    ..rollup = true
    ..computed = true
    ..startDate = DateTime(2026, 11, 9)
    ..dueDate = DateTime(2026, 11, 9, 7)
    ..durationMinutes = 420
    ..effortMinutes = 420;
  map.boundaries.add(Boundary(
    topicId: layouts[4].id,
    shape: BoundaryShape.summaryElbow,
    summary: Topic(id: newMmapId(), text: 'Zusammenfassung')
      ..children = [Topic(id: newMmapId(), text: 'Detail')],
  ));
  final sig = customIconSignatureFor(customIconPng);
  task.icons = [...task.icons, customIconKey(sig)];
  map
    ..customIcons = {sig: customIconPng}
    ..backgroundImage = MapBackgroundImage(
      binId: rich.image!.binId,
      tile: BackgroundTile.noFlip,
      transparency: 20,
    )
    ..calendar = MapCalendar.of(
      workdays: [true, true, true, true, true, true, false],
      workHours: 7,
      holidays: [DateTime(2026, 12, 24)],
    )
    ..views = MapViews(
      visibility: ElementVisibility(
        hidden: {MapElementClass.revision, MapElementClass.comments},
      ),
      queries: [
        SavedQuery(
          id: newMmapId(),
          name: 'Offen',
          query: TopicQuery(tags: {'Packen'}, pastDue: true),
        ),
      ],
      slides: [MapSlide(id: newMmapId(), name: 'Aufgabe', topicId: task.id, viewIndex: 2)],
      analyses: [
        AnalysisView(
          name: 'Wichtig/Dringend',
          x: AnalysisAxis(name: 'Dringend'),
          y: AnalysisAxis(name: 'Wichtig'),
          placements: {task.id: const AnalysisPlacement(x: 70, y: 30)},
        ),
      ],
    );
  return map;
}

/// Merkmale, die [map] nicht nutzt (für Tests: muss leer sein).
Set<MapFeature> unusedFeatures(MindMap map) => {
      for (final f in MapFeature.values)
        if (countFeature(map, f) == 0) f,
    };
