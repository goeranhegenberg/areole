// Vollständigkeit von `.areole` und `diffMapsDeep`: Dart hat in Flutter
// keine Reflexion, deshalb liest dieser Test die Felder aller Modellklassen
// aus `lib/model/*.dart` und verlangt für jedes Feld entweder
//
//   * eine Änderung (Mutator), die `diffMapsDeep` erkennt, die eine
//     `.areole`-Runde exakt übersteht und die `MindMap.deepCopy` (Undo) und
//     die Ansichts-Projektion (`projectMap`) mitnehmen, oder
//   * eine begründete Ausnahme (opake Quellen des Format-Layers …).
//
// Kommt ein neues Modellfeld (oder eine neue Modellklasse) hinzu, schlägt der
// Test fehl, bis es hier eingetragen ist – vergessene Felder fallen so auf.

import 'dart:io';
import 'dart:typed_data';

import 'package:areole/features/views/projection.dart';
import 'package:areole/format/areole/areole_format.dart';
import 'package:areole/format/model_compare.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../_shared/feature_maps.dart';

const _areole = AreoleFormat();

/// Ein Eintrag: Mutator oder Begründung, warum das Feld nicht in die Datei
/// gehört.
sealed class _Field {
  const _Field();
}

class _Mut extends _Field {
  const _Mut(this.change);
  final void Function(MindMap m) change;
}

class _Skip extends _Field {
  const _Skip(this.reason);
  final String reason;
}

const _source = _Skip('opake Quelle des Format-Layers (Original-XML/JSON), '
    'wird nie formatübergreifend übernommen');

/// Klassen, die nicht zum gespeicherten Map-Modell gehören.
const _notModel = {
  'ForeignSource': 'Hülle für opake Quellen des Format-Layers',
  'MediaItem': 'Medienspeicher; Bytes und Namen prüft _mediaDiff über die '
      'Verweise (Bild, Anhang, Hintergrundbild)',
  'MemoryMedia': 'Medienspeicher (siehe MediaItem)',
  'MapMedia': 'Schnittstelle des Medienspeichers (siehe MediaItem)',
  'TaskRollup': 'abgeleitete Berechnung, keine Daten',
  'TaskHighlight': 'abgeleitete Hervorhebung eines Zweigs, keine Daten',
  'TaskHighlighter': 'abgeleitete Berechnung, keine Daten',
};

// ---------------------------------------------------------------- Testmap

Topic _task(MindMap m) => m.root.children[0];
Topic _styled(MindMap m) => m.root.children[1];
Topic _rich(MindMap m) => m.root.children[2];
TopicQuery _q(MindMap m) => m.views.queries.first.query;
MapSlide _slide(MindMap m) => m.views.slides.first;
AnalysisView _analysis(MindMap m) => m.views.analyses.first;
MapStyle _style(MindMap m) => m.style!;
TopicStyleDefaults _main(MindMap m) => m.style!.main;
MarkerList _markers(MindMap m) => m.markerList!;
Boundary _summaryBoundary(MindMap m) =>
    m.boundaries.firstWhere((b) => b.summary != null);

/// Map mit allen Merkmalen plus Werte für Felder, die die Merkmal-Map nicht
/// setzt (Kennungen, Feinheiten der Ansichten, Stil-Listen …).
MindMap _richMap() {
  final m = fullFeatureMap();
  m.style ??= MapStyle();
  m.style!
    ..orgChart = [TopicStyleDefaults(fillColor: 0xff112233)]
    ..timeline = [TopicStyleDefaults(lineColor: 0xff445566)]
    ..flowchart = false;
  _rich(m).moreLinks.first.id = 'L-1';
  m.relationships.first.labelId = 'LABEL-1';
  _summaryBoundary(m).id = 'B-1';
  _markers(m)
    ..resources.add(NamedMarkerDef(name: 'Kim', id: 'R-1', availability: 20))
    ..fillColors.add(ColorMarkerDef(color: 0xffe2f4fd, name: 'Hellblau'))
    ..textColors.add(ColorMarkerDef(color: 0xff101820, name: 'Dunkel'));
  _task(m).reminder!.snoozeUntil = DateTime(2026, 11, 19, 8, 45);
  _slide(m)
    ..offsetX = 5
    ..offsetY = -3
    ..scale = 1.5;
  _analysis(m).extra = {'analyticsfocus': '1'};
  return m;
}

// ---------------------------------------------------------------- Felder

final _fields = <String, Map<String, _Field>>{
  'MindMap': {
    'root': _Mut((m) => m.root = Topic(id: 'R2', text: 'Neue Wurzel')),
    'floatingTopics': _Mut((m) => m.floatingTopics.add(Topic(id: 'F2', text: 'frei'))),
    'relationships': _Mut((m) => m.relationships.removeLast()),
    'boundaries': _Mut((m) => m.boundaries.removeLast()),
    'metadata': _Mut((m) => m.metadata = MapMetadata()),
    'backgroundColor': _Mut((m) => m.backgroundColor = 0xff000001),
    'backgroundImage': _Mut((m) => m.backgroundImage = null),
    'markerList': _Mut((m) => m.markerList = null),
    'tagColors': _Mut((m) => m.tagColors = {'Packen': 0xff00ff00}),
    'customIcons': _Mut((m) => m.customIcons = {
          ...m.customIcons,
          'ZZZZ': Uint8List.fromList([...customIconPng, 0]),
        }),
    'style': _Mut((m) => m.style = null),
    'designId': _Mut((m) => m.designId = 'tinte'),
    'styleOverride': const _Skip('opake StyleGroup eines zugewiesenen '
        '.mmas-Designs, nur für den .mmap-Writer; die sichtbaren Werte stehen '
        'in style/designId'),
    'taskHighlights': _Mut((m) => m.taskHighlights = !m.taskHighlights),
    'taskHighlightColors': _Mut((m) => m.taskHighlightColors =
        const TaskHighlightColors(completed: 0xff00ff00)),
    'views': _Mut((m) => m.views = MapViews()),
    'calendar': _Mut((m) => m.calendar = null),
    'source': _source,
    'package': const _Skip('Paket/Medienspeicher des Formats; Inhalte prüft '
        '_mediaDiff'),
  },
  'Topic': {
    'id': _Mut((m) => _rich(m).id = 'NEUE-ID'),
    'text': _Mut((m) => _rich(m).text = 'anders'),
    'textMissing': _Mut((m) => _rich(m).textMissing = true),
    'font': _Mut((m) => _rich(m).font = FontSpec(size: 31)),
    'fontRanges': _Mut((m) => _rich(m).fontRanges = [
          FontRange(from: 1, to: 2, font: FontSpec(italic: true)),
        ]),
    'notesXhtml': _Mut((m) => _rich(m).notesXhtml = null),
    'hyperlink': _Mut((m) => _rich(m).hyperlink = null),
    'moreLinks': _Mut((m) => _rich(m).moreLinks = []),
    'label': _Mut((m) => _rich(m).label = 'Sprungziel'),
    'reminder': _Mut((m) => _task(m).reminder = null),
    'attachments': _Mut((m) => _rich(m).attachments = []),
    'image': _Mut((m) => _rich(m).image = null),
    'imagePosition': _Mut((m) => _rich(m).imagePosition = ImagePosition.below),
    'icons': _Mut((m) => _rich(m).icons = ['custom:XYZ']),
    'comments': _Mut((m) => _rich(m).comments = []),
    'tags': _Mut((m) => _rich(m).tags = ['neu']),
    'task': _Mut((m) => _task(m).task = TaskInfo()),
    'properties': _Mut((m) => _rich(m).properties = []),
    'formulas': _Mut((m) => _rich(m).formulas = []),
    'fillColor': _Mut((m) => _rich(m).fillColor = 0xff123456),
    'lineColor': _Mut((m) => _rich(m).lineColor = 0xff654321),
    'smartFill': _Mut((m) => _rich(m).smartFill = []),
    'shape': _Mut((m) => _rich(m).shape = TopicShape.document),
    'layout': _Mut((m) => _rich(m).layout = TopicLayout.timeline),
    'collapsed': _Mut((m) => _rich(m).collapsed = true),
    'hidden': _Mut((m) => _rich(m).hidden = true),
    'faded': _Mut((m) => _rich(m).faded = true),
    'ignoreFilters': _Mut((m) => _rich(m).ignoreFilters = true),
    'offsetX': _Mut((m) => _rich(m).offsetX = 12.5),
    'offsetY': _Mut((m) => _rich(m).offsetY = -7),
    'offsetPinned': _Mut((m) => _rich(m).offsetPinned = true),
    'numbering': _Mut((m) => _rich(m).numbering = TopicNumbering(depth: 3)),
    'branchLine': _Mut((m) => _rich(m).branchLine = BranchLineStyle.arc),
    'width': _Mut((m) => _rich(m).width = 55),
    'childSpacing': _Mut((m) => _rich(m).childSpacing = 4),
    'siblingSpacing': _Mut((m) => _rich(m).siblingSpacing = 2),
    'callouts': _Mut((m) => _rich(m).callouts = []),
    'children': _Mut((m) => _rich(m).children = [Topic(id: 'K1', text: 'Kind')]),
    'source': _source,
  },
  'TopicNumbering': {
    'depth': _Mut((m) => _numbered(m).numbering!.depth = 4),
    'styles': _Mut((m) => _numbered(m).numbering!.styles = ['A', 'a', '', '', '']),
    'separators': _Mut((m) => _numbered(m).numbering!.separators = ['-', '-', '', '', '']),
    'levelTexts': _Mut((m) => _numbered(m).numbering!.levelTexts = ['Kap.', '', '', '', '']),
    'repeat': _Mut((m) => _numbered(m).numbering!.repeat = 0),
    'source': _source,
  },
  'FontSpec': {
    'family': _Mut((m) => _styled(m).font.family = 'Arial'),
    'size': _Mut((m) => _styled(m).font.size = 9),
    'bold': _Mut((m) => _styled(m).font.bold = false),
    'italic': _Mut((m) => _styled(m).font.italic = true),
    'underline': _Mut((m) => _styled(m).font.underline = false),
    'strikethrough': _Mut((m) => _styled(m).font.strikethrough = true),
    'color': _Mut((m) => _styled(m).font.color = 0xff00ff00),
  },
  'FontRange': {
    'from': _Mut((m) => _styled(m).fontRanges.first.from = 1),
    'to': _Mut((m) => _styled(m).fontRanges.first.to = 2),
    'font': _Mut((m) => _styled(m).fontRanges.first.font = FontSpec(size: 20)),
  },
  'TaskInfo': {
    'percentage': _Mut((m) => _task(m).task.percentage = 75),
    'priority': _Mut((m) => _task(m).task.priority = 9),
    'startDate': _Mut((m) => _task(m).task.startDate = DateTime(2027)),
    'dueDate': _Mut((m) => _task(m).task.dueDate = DateTime(2027, 2)),
    'durationMinutes': _Mut((m) => _task(m).task.durationMinutes = 1),
    'effortMinutes': _Mut((m) => _task(m).task.effortMinutes = 2),
    'resources': _Mut((m) => _task(m).task.resources = ['Ute']),
    'milestone': _Mut((m) => _task(m).task.milestone = false),
    'rollup': _Mut((m) => _task(m).task.rollup = true),
    'computed': _Mut((m) => _task(m).task.computed = true),
    'resourceLoads': _Mut((m) => _task(m).task.resourceLoads = {'Elke': 25}),
  },
  'Hyperlink': {
    'url': _Mut((m) => _rich(m).moreLinks.first.url = 'https://example.org/x'),
    'absolute': _Mut((m) => _rich(m).moreLinks.first.absolute = false),
    'id': _Mut((m) => _rich(m).moreLinks.first.id = 'L-2'),
  },
  'TopicImage': {
    'binId': _Mut((m) => _rich(m).image!.binId = _rich(m).attachments.first.binId),
    'width': _Mut((m) => _rich(m).image!.width = 33),
    'height': _Mut((m) => _rich(m).image!.height = 44),
    'source': _source,
  },
  'Attachment': {
    'name': _Mut((m) => _rich(m).attachments.first.name = 'anders.txt'),
    'binId': _Mut((m) => _rich(m).attachments.first.binId = _rich(m).image!.binId),
    'source': _source,
  },
  'TopicComment': {
    'text': _Mut((m) => _rich(m).comments.first.text = 'Nein'),
    'author': _Mut((m) => _rich(m).comments.first.author = 'Bo'),
    'email': _Mut((m) => _rich(m).comments.first.email = ''),
    'dateTime': _Mut((m) => _rich(m).comments.first.dateTime = DateTime(2027)),
  },
  'CustomProperty': {
    'name': _Mut((m) => _rich(m).properties.first.name = 'Masse'),
    'value': _Mut((m) => _rich(m).properties.first.value = '2'),
    'type': _Mut((m) => _rich(m).properties.first.type = 'text'),
  },
  'Relationship': {
    'id': _Mut((m) => m.relationships.first.id = 'REL-NEU'),
    'fromId': _Mut((m) => m.relationships.first.fromId = _styled(m).id),
    'toId': _Mut((m) => m.relationships.first.toId = _styled(m).id),
    'label': _Mut((m) => m.relationships.first.label = 'anders'),
    'color': _Mut((m) => m.relationships.first.color = 0xff000000),
    'lineShape': _Mut((m) => m.relationships.first.lineShape = RelationshipLineShape.curved),
    'startArrow': _Mut((m) => m.relationships.first.startArrow = ArrowHead.oval),
    'endArrow': _Mut((m) => m.relationships.first.endArrow = ArrowHead.diamond),
    'dash': _Mut((m) => m.relationships.first.dash = LineDash.longDash),
    'lineWidth': _Mut((m) => m.relationships.first.lineWidth = 3),
    'control1': _Mut((m) => m.relationships.first.control1 = const MmPoint(1, 2)),
    'control2': _Mut((m) => m.relationships.first.control2 = const MmPoint(3, 4)),
    'autoRoute': _Mut((m) => m.relationships.first.autoRoute = false),
    'dependency': _Mut((m) => m.relationships.first.dependency = TaskDependency.startToStart),
    'labelId': _Mut((m) => m.relationships.first.labelId = 'LABEL-2'),
    'source': _source,
  },
  'MmPoint': {
    'x': _Mut((m) => m.relationships[1].control1 = MmPoint(99, m.relationships[1].control1!.y)),
    'y': _Mut((m) => m.relationships[1].control1 = MmPoint(m.relationships[1].control1!.x, 99)),
  },
  'Boundary': {
    'topicId': _Mut((m) => m.boundaries.first.topicId = _task(m).id),
    'id': _Mut((m) => _summaryBoundary(m).id = 'B-2'),
    'summary': _Mut((m) => _summaryBoundary(m).summary!.text = 'Fazit'),
    'fillColor': _Mut((m) => m.boundaries.first.fillColor = 0xff000002),
    'lineColor': _Mut((m) => m.boundaries.first.lineColor = 0xff000003),
    'shape': _Mut((m) => m.boundaries.first.shape = BoundaryShape.waves),
    'dash': _Mut((m) => m.boundaries.first.dash = LineDash.solid),
    'lineWidth': _Mut((m) => m.boundaries.first.lineWidth = 0.5),
    'source': _source,
  },
  'MapBackgroundImage': {
    'binId': _Mut((m) => m.backgroundImage!.binId = _rich(m).attachments.first.binId),
    'tile': _Mut((m) => m.backgroundImage!.tile = BackgroundTile.watermark),
    'transparency': _Mut((m) => m.backgroundImage!.transparency = 60),
    'source': _source,
  },
  'MapMetadata': {
    'title': _Mut((m) => m.metadata.title = 'Neu'),
    'author': _Mut((m) => m.metadata.author = 'Kim'),
    'company': _Mut((m) => m.metadata.company = 'X'),
    'keywords': _Mut((m) => m.metadata.keywords = 'k'),
    'description': _Mut((m) => m.metadata.description = 'd'),
    'created': _Mut((m) => m.metadata.created = DateTime(2020)),
    'modified': _Mut((m) => m.metadata.modified = DateTime(2021, 1, 1, 12)),
  },
  'TopicStyleDefaults': {
    for (final (name, change) in <(String, void Function(TopicStyleDefaults))>[
      ('fillColor', (s) => s.fillColor = 0xff010101),
      ('lineColor', (s) => s.lineColor = 0xff020202),
      ('fontColor', (s) => s.fontColor = 0xff030303),
      ('fontSize', (s) => s.fontSize = 17),
      ('fontFamily', (s) => s.fontFamily = 'Georgia'),
      ('bold', (s) => s.bold = true),
      ('shape', (s) => s.shape = TopicShape.hexagon),
      ('branchLine', (s) => s.branchLine = BranchLineStyle.angle),
      ('italic', (s) => s.italic = true),
      ('marginLeft', (s) => s.marginLeft = 1),
      ('marginRight', (s) => s.marginRight = 2),
      ('marginTop', (s) => s.marginTop = 3),
      ('marginBottom', (s) => s.marginBottom = 4),
      ('padding', (s) => s.padding = 5),
      ('width', (s) => s.width = 60),
      ('siblingDistance', (s) => s.siblingDistance = 7),
      ('centerText', (s) => s.centerText = true),
    ])
      name: _Mut((m) => change(_main(m))),
  },
  'MapStyle': {
    for (final level in [
      'central', 'main', 'sub', 'deep', 'callout', 'floating', 'calloutSub', //
      'floatingSub', 'floatingDeep',
    ])
      level: _Mut((m) => _styleLevel(m, level).fillColor = 0xff0a0b0c),
    'orgChart': _Mut((m) => _style(m).orgChart = []),
    'timeline': _Mut((m) => _style(m).timeline = []),
    'hideCollapseSign': _Mut((m) => _style(m).hideCollapseSign = true),
    'relationshipColor': _Mut((m) => _style(m).relationshipColor = 0xff0d0e0f),
    'relationshipDash': _Mut((m) => _style(m).relationshipDash = LineDash.dashDot),
    'relationshipWidth': _Mut((m) => _style(m).relationshipWidth = 2.5),
    'relationshipShape': _Mut((m) => _style(m).relationshipShape = RelationshipLineShape.angled),
    'relationshipStart': _Mut((m) => _style(m).relationshipStart = ArrowHead.stealth),
    'relationshipEnd': _Mut((m) => _style(m).relationshipEnd = ArrowHead.openArrow),
    'boundaryShape': _Mut((m) => _style(m).boundaryShape = BoundaryShape.zigzag),
    'boundaryDash': _Mut((m) => _style(m).boundaryDash = LineDash.squareDot),
    'boundaryWidth': _Mut((m) => _style(m).boundaryWidth = 1.25),
    'flowchart': _Mut((m) => _style(m).flowchart = true),
  },
  'MarkerList': {
    'groups': _Mut((m) => _markers(m).groups.removeLast()),
    'singleIcons': _Mut((m) => _markers(m).singleIcons.clear()),
    'fillColors': _Mut((m) => _markers(m).fillColors.clear()),
    'textColors': _Mut((m) => _markers(m).textColors.clear()),
    'progress': _Mut((m) => _markers(m).progress.clear()),
    'priorities': _Mut((m) => _markers(m).priorities.clear()),
    'resources': _Mut((m) => _markers(m).resources.clear()),
    'singleIconsName': _Mut((m) => _markers(m).singleIconsName = 'S'),
    'fillColorsName': _Mut((m) => _markers(m).fillColorsName = 'F'),
    'textColorsName': _Mut((m) => _markers(m).textColorsName = 'T'),
    'progressName': _Mut((m) => _markers(m).progressName = 'P'),
    'priorityName': _Mut((m) => _markers(m).priorityName = 'Q'),
    'resourcesName': _Mut((m) => _markers(m).resourcesName = 'R'),
    'source': _source,
  },
  'IconMarkerGroup': {
    'name': _Mut((m) => _markers(m).groups.first.name = 'Gruppe'),
    'markers': _Mut((m) => _markers(m).groups.first.markers.removeLast()),
    'exclusive': _Mut((m) => _markers(m).groups.first.exclusive = !_markers(m).groups.first.exclusive),
    'id': _Mut((m) => _markers(m).groups.first.id = 'G-1'),
    'source': _source,
  },
  'IconMarkerDef': {
    'urn': _Mut((m) => _markers(m).groups.first.markers.first.urn = 'custom:ABC'),
    'name': _Mut((m) => _markers(m).groups.first.markers.first.name = 'Bedeutung'),
    'id': _Mut((m) => _markers(m).groups.first.markers.first.id = 'I-1'),
    'source': _source,
  },
  'ColorMarkerDef': {
    'color': _Mut((m) => _markers(m).fillColors.first.color = 0xff0f0f0f),
    'name': _Mut((m) => _markers(m).fillColors.first.name = 'Farbe'),
    'id': _Mut((m) => _markers(m).fillColors.first.id = 'C-1'),
    'source': _source,
  },
  'ValueMarkerDef': {
    'value': _Mut((m) => _markers(m).priorities.first.value = 8),
    'name': _Mut((m) => _markers(m).priorities.first.name = 'Hoch'),
    'id': _Mut((m) => _markers(m).priorities.first.id = 'V-1'),
    'source': _source,
  },
  'NamedMarkerDef': {
    'name': _Mut((m) => _markers(m).resources.last.name = 'Kai'),
    'id': _Mut((m) => _markers(m).resources.last.id = 'R-2'),
    'availability': _Mut((m) => _markers(m).resources.last.availability = 30),
    'source': _source,
  },
  'SmartFillRule': {
    'property': _Mut((m) => _rich(m).smartFill.first.property = 'Preis'),
    'op': _Mut((m) => _rich(m).smartFill.first.op = SmartFillOp.lessOrEqual),
    'value': _Mut((m) => _rich(m).smartFill.first.value = 2.5),
    'color': _Mut((m) => _rich(m).smartFill.first.color = 0xff00ff00),
    'understood': _Mut((m) => _rich(m).smartFill = [SmartFillRule.raw('[Text]="x"', 0xff112233)]),
    'sourceText': _Mut((m) => _rich(m).smartFill = [SmartFillRule.parse(' [Gewicht] > 1', 0xffff0000)!]),
  },
  'TopicReminder': {
    'due': _Mut((m) => _task(m).reminder!.due = DateTime(2027, 1, 1, 7)),
    'subject': _Mut((m) => _task(m).reminder!.subject = 'Anders'),
    'leadMinutes': _Mut((m) => _task(m).reminder!.leadMinutes = 0),
    'recurrence': _Mut((m) => _task(m).reminder!.recurrence = ReminderRecurrence.yearly),
    'snoozeUntil': _Mut((m) => _task(m).reminder!.snoozeUntil = null),
    'dismissed': _Mut((m) => _task(m).reminder!.dismissed = true),
    'source': _source,
  },
  'MapCalendar': {
    'workdayMask': _Mut((m) => m.calendar = MapCalendar(
        workdayMask: 0x0F, workHours: m.calendar!.workHours, holidays: m.calendar!.holidays)),
    'workHours': _Mut((m) => m.calendar = MapCalendar(
        workdayMask: m.calendar!.workdayMask, workHours: 6, holidays: m.calendar!.holidays)),
    'holidays': _Mut((m) => m.calendar = MapCalendar(
        workdayMask: m.calendar!.workdayMask, workHours: m.calendar!.workHours,
        holidays: [DateTime(2026, 12, 25)])),
  },
  'TaskHighlightColors': {
    'pastDue': _Mut((m) => m.taskHighlightColors =
        m.taskHighlightColors.withColor(TaskHighlightKind.pastDue, null)),
    'atRisk': _Mut((m) => m.taskHighlightColors =
        m.taskHighlightColors.withColor(TaskHighlightKind.atRisk, 0xff123456)),
    'completed': _Mut((m) => m.taskHighlightColors =
        m.taskHighlightColors.withColor(TaskHighlightKind.completed, null)),
  },
  'MapViews': {
    'visibility': _Mut((m) => m.views.visibility = ElementVisibility(hidden: {})),
    'queries': _Mut((m) => m.views.queries = []),
    'slides': _Mut((m) => m.views.slides = []),
    'analyses': _Mut((m) => m.views.analyses = []),
    'usedViewIndices': const _Skip('aus der .mmap gelesene belegte '
        'Ansichts-Indizes (Grundansicht, Fenster), nur für den .mmap-Writer; '
        'Folien tragen ihren viewIndex selbst'),
  },
  'ElementVisibility': {
    'hidden': _Mut((m) => m.views.visibility.hidden.add(MapElementClass.icons)),
  },
  'SavedQuery': {
    'id': _Mut((m) => m.views.queries.first.id = 'Q-NEU'),
    'name': _Mut((m) => m.views.queries.first.name = 'Erledigt'),
    'query': _Mut((m) => m.views.queries.first.query = TopicQuery()),
    'source': _source,
  },
  'TopicQuery': {
    'icons': _Mut((m) => _q(m).icons.add('custom:ABC')),
    'tags': _Mut((m) => _q(m).tags.add('Neu')),
    'priorities': _Mut((m) => _q(m).priorities.add(3)),
    'percentages': _Mut((m) => _q(m).percentages.add(50)),
    'resources': _Mut((m) => _q(m).resources.add('Kim')),
    'categories': _Mut((m) => _q(m).categories.add('Kat')),
    'markersMatchAll': _Mut((m) => _q(m).markersMatchAll = true),
    'start': _Mut((m) => _q(m).start = QueryDate.thisWeek),
    'startFrom': _Mut((m) => _q(m).startFrom = DateTime(2026, 1, 2)),
    'startTo': _Mut((m) => _q(m).startTo = DateTime(2026, 1, 3)),
    'end': _Mut((m) => _q(m).end = QueryDate.custom),
    'endFrom': _Mut((m) => _q(m).endFrom = DateTime(2026, 2, 2)),
    'endTo': _Mut((m) => _q(m).endTo = DateTime(2026, 2, 3)),
    'duration': _Mut((m) => _q(m).duration = 4),
    'durationUnit': _Mut((m) => _q(m).durationUnit = QueryDurationUnit.week),
    'durationCompare': _Mut((m) => _q(m).durationCompare = QueryCompare.lessThan),
    'effort': _Mut((m) => _q(m).effort = 5),
    'effortUnit': _Mut((m) => _q(m).effortUnit = QueryDurationUnit.minute),
    'effortCompare': _Mut((m) => _q(m).effortCompare = QueryCompare.equalTo),
    'milestone': _Mut((m) => _q(m).milestone = true),
    'pastDue': _Mut((m) => _q(m).pastDue = false),
    'atRisk': _Mut((m) => _q(m).atRisk = true),
    'critical': _Mut((m) => _q(m).critical = true),
    'properties': _Mut((m) => _q(m).properties.add(QueryProperty.alert)),
    'propertiesMatchAll': _Mut((m) => _q(m).propertiesMatchAll = true),
    'expandMatches': _Mut((m) => _q(m).expandMatches = false),
    'text': _Mut((m) => _q(m).text = 'Zelt'),
  },
  'MapSlide': {
    'id': _Mut((m) => _slide(m).id = 'S-NEU'),
    'name': _Mut((m) => _slide(m).name = 'Titel'),
    'topicId': _Mut((m) => _slide(m).topicId = null),
    'viewIndex': _Mut((m) => _slide(m).viewIndex = 7),
    'offsetX': _Mut((m) => _slide(m).offsetX = 0.5),
    'offsetY': _Mut((m) => _slide(m).offsetY = null),
    'scale': _Mut((m) => _slide(m).scale = 2),
    'source': _source,
  },
  'AnalysisView': {
    'name': _Mut((m) => _analysis(m).name = 'Aufwand/Nutzen'),
    'type': _Mut((m) => _analysis(m).type = AnalysisType.twoAxis),
    'settings': _Mut((m) => _analysis(m).settings = 'markertype=bands'),
    'x': _Mut((m) => _analysis(m).x = AnalysisAxis(name: 'Aufwand')),
    'y': _Mut((m) => _analysis(m).y = AnalysisAxis(name: 'Nutzen')),
    'areas': _Mut((m) => _analysis(m).areas = ['A', 'B', 'C', 'D']),
    'icons': _Mut((m) => _analysis(m).icons = List.filled(4, 'StockIcon-3.jpg')),
    'level': _Mut((m) => _analysis(m).level = '1:2:3:4:5:6:7:8'),
    'extra': _Mut((m) => _analysis(m).extra = {'analyticsglg': 'x'}),
    'placements': _Mut((m) => _analysis(m).placements = {}),
  },
  'AnalysisAxis': {
    'name': _Mut((m) => _analysis(m).x.name = 'Kosten'),
    'high': _Mut((m) => _analysis(m).x.high = 'Viel'),
    'low': _Mut((m) => _analysis(m).x.low = 'Wenig'),
    'highIsGood': _Mut((m) => _analysis(m).x.highIsGood = false),
  },
  'AnalysisPlacement': {
    for (final (name, change) in <(String, AnalysisPlacement Function(AnalysisPlacement))>[
      ('x', (p) => p.copyWith(x: 12)),
      ('y', (p) => p.copyWith(y: 88)),
      ('status', (p) => p.copyWith(status: AnalysisPlacement.used)),
    ])
      name: _Mut((m) {
        final a = _analysis(m);
        final k = a.placements.keys.first;
        a.placements[k] = change(a.placements[k]!);
      }),
  },
};

Topic _numbered(MindMap m) =>
    m.allTopics.firstWhere((t) => t.numbering != null);

TopicStyleDefaults _styleLevel(MindMap m, String level) => switch (level) {
      'central' => _style(m).central,
      'main' => _style(m).main,
      'sub' => _style(m).sub,
      'deep' => _style(m).deep,
      'callout' => _style(m).callout,
      'floating' => _style(m).floating,
      'calloutSub' => _style(m).calloutSub,
      'floatingSub' => _style(m).floatingSub,
      _ => _style(m).floatingDeep,
    };

// ---------------------------------------------------------------- Scanner

/// Klassen und Felder aus `lib/model/*.dart` (Instanzfelder auf der ersten
/// Einrückungsebene; private Klassen zählen nicht).
Map<String, Set<String>> scanModelFields() {
  final out = <String, Set<String>>{};
  final classStart =
      RegExp(r'^(?:abstract |final |sealed |base |interface )*class (\w+)');
  final field = RegExp(
      r'^  (?:final |late )*([A-Za-z_][\w<>?, ]*?) ([a-zA-Z_]\w*)(?: = .*)?;\s*(?://.*)?$');
  final files = Directory(p.join('lib', 'model'))
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  for (final f in files) {
    String? current;
    for (final line in f.readAsLinesSync()) {
      final c = classStart.firstMatch(line);
      if (c != null) {
        current = c.group(1)!.startsWith('_') ? null : c.group(1);
        if (current != null) out[current] = {};
        continue;
      }
      if (line.startsWith('}')) {
        current = null;
        continue;
      }
      if (current == null) continue;
      if (RegExp(r'^  (static|return|const|factory|@|//)').hasMatch(line)) continue;
      final m = field.firstMatch(line);
      if (m == null) continue;
      final type = m.group(1)!;
      if (type.endsWith(' get') || type == 'return') continue;
      out[current]!.add(m.group(2)!);
    }
  }
  return out;
}

// ---------------------------------------------------------------- Medien

/// Unterschiede der Medien, auf die die Map verweist (Bytes und Namen).
List<String> _mediaDiff(MindMap a, MindMap b) {
  final d = <String>[];
  for (final id in a.referencedMediaIds) {
    final x = a.media?.read(id), y = b.media?.read(id);
    if (x == null || y == null || !listEquals<int>(x, y)) d.add('media $id');
  }
  return d;
}

/// Projektion, die nichts ausblendet, aber jedes Thema neu aufbaut
/// (`expandAll`); verglichen wird mit einer Kopie ohne zugeklappte Zweige.
List<String> _projectionDiff(MindMap m) {
  final expected = m.deepCopy();
  void open(Topic t) {
    t.collapsed = false;
    t.callouts.forEach(open);
    t.children.forEach(open);
  }

  open(expected.root);
  expected.floatingTopics.forEach(open);
  return diffMapsDeep(
      expected, projectMap(m, hideFiltered: false, expandAll: true));
}

void main() {
  final scanned = scanModelFields();

  test('Scanner findet die Modellklassen und ihre Felder', () {
    expect(scanned['Topic'], containsAll(['label', 'ignoreFilters', 'children']));
    expect(scanned['Relationship'], containsAll(['control1', 'labelId']));
    expect(scanned['MindMap'], containsAll(['views', 'customIcons', 'package']));
    expect(scanned.containsKey('_Rolled'), isFalse);
  });

  test('jedes Modellfeld ist eingetragen (Mutator oder Begründung)', () {
    final problems = <String>[];
    for (final e in scanned.entries) {
      if (_notModel.containsKey(e.key)) continue;
      final known = _fields[e.key];
      if (known == null) {
        problems.add('neue Modellklasse ${e.key}: Felder in .areole und '
            'diffMapsDeep aufnehmen und hier eintragen');
        continue;
      }
      for (final f in e.value.difference(known.keys.toSet())) {
        problems.add('neues Feld ${e.key}.$f: in .areole (areole_json.dart, '
            'Schema, Doku) und diffMapsDeep aufnehmen und hier eintragen');
      }
      for (final f in known.keys.toSet().difference(e.value)) {
        problems.add('${e.key}.$f gibt es nicht mehr – Eintrag entfernen');
      }
    }
    for (final k in _fields.keys) {
      if (!scanned.containsKey(k)) problems.add('Klasse $k gibt es nicht mehr');
    }
    expect(problems, isEmpty, reason: problems.join('\n'));
  });

  test('die reiche Testmap übersteht .areole und deepCopy exakt', () {
    final m = _richMap();
    final back = _areole.read(_areole.write(m));
    expect(diffMapsDeep(m, back), isEmpty);
    expect(_mediaDiff(m, back), isEmpty);
    expect(diffMapsDeep(m, m.deepCopy()), isEmpty);
    expect(_projectionDiff(m), isEmpty);
  });

  group('jede Änderung wird erkannt und übersteht .areole', () {
    for (final cls in _fields.entries) {
      for (final f in cls.value.entries) {
        final field = f.value;
        if (field is! _Mut) continue;
        test('${cls.key}.${f.key}', () {
          final base = _richMap();
          final changed = base.deepCopy();
          field.change(changed);
          expect(diffMapsDeep(base, changed), isNotEmpty,
              reason: 'diffMapsDeep übersieht ${cls.key}.${f.key}');
          final back = _areole.read(_areole.write(changed));
          final diff = [...diffMapsDeep(changed, back), ..._mediaDiff(changed, back)];
          expect(diff, isEmpty,
              reason: '.areole verliert ${cls.key}.${f.key}: ${diff.take(5)}');
          expect(diffMapsDeep(changed, changed.deepCopy()), isEmpty,
              reason: 'deepCopy (Undo) verliert ${cls.key}.${f.key}');
          expect(_projectionDiff(changed), isEmpty,
              reason: 'projectMap verliert ${cls.key}.${f.key}');
        });
      }
    }
  });
}
