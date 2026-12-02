// Liest .mmap-Dateien in das Areole-Modell.
//
// Jedes Modellobjekt behält sein XML-Element als `source`; das gesamte
// Paket (ZIP-Einträge, geparstes Dokument) landet in `MindMap.package`.
// Der Writer (mmap_writer.dart) nutzt dieselben Lesefunktionen, um nur
// tatsächlich geänderte Felder zu patchen.

import 'dart:typed_data';

import 'package:xml/xml.dart';

import '../../model/mind_map.dart';
import 'mmap_background.dart';
import 'mmap_annotations.dart';
import 'mmap_markers.dart';
import 'mmap_package.dart';
import 'mmap_planning.dart';
import 'mmap_input.dart';
import 'mmap_structure.dart';
import 'mmap_views.dart';
import 'mmap_xml.dart';

/// Einstieg: .mmap-Bytes → [MindMap].
class MmapReader {
  MmapReader._();

  /// Liest eine .mmap aus Bytes. Wirft [FormatException] bei kaputten Dateien.
  static MindMap read(Uint8List bytes) =>
      readPackage(MmapPackage.decode(bytes));

  /// Baut das Modell aus einem bereits dekodierten Paket.
  static MindMap readPackage(MmapPackage package) {
    // ap:Map (.mmap), ap:MapTemplate (.mmat) und ap:MapPart (.mmmp) haben
    // denselben Aufbau rund um ap:OneTopic.
    final mapEl = package.document.rootElement;
    if (mapEl.name.namespaceUri != apNs) {
      throw FormatException('Document.xml beginnt mit '
          '<${mapEl.name.qualified}> statt <ap:Map> - keine .mmap-Mindmap.');
    }
    final rootEl = apPath(mapEl, ['OneTopic', 'Topic']);
    if (rootEl == null) {
      throw const FormatException('Die Map hat kein Zentralthema (ap:OneTopic).');
    }
    final boundaries = <Boundary>[];
    final root = _readTree(rootEl, boundaries, isRoot: true);
    final map = MindMap(root: root, source: mapEl)..package = package;
    map.floatingTopics = [
      for (final f in apChildren(apChild(rootEl, 'FloatingTopics'), 'Topic'))
        _readTree(f, boundaries),
    ];
    map.boundaries = boundaries;
    map.relationships = [
      for (final r in apChildren(apChild(mapEl, 'Relationships'), 'Relationship'))
        readRelationship(r),
    ];
    map.metadata = readMetadata(apChild(mapEl, 'DocumentGroup'));
    map.backgroundColor = parseMmColor(
        apPath(mapEl, ['StyleGroup', 'BackgroundFill'])?.getAttribute('FillColor'));
    map.markerList = MmapMarkers.read(apChild(mapEl, 'MarkersSetGroup'));
    map.customIcons = readCustomIconImages(package);
    // Tag-Farben (nur Darstellung, wie die Referenz hinterlegt).
    for (final m in apChildren(
        apPath(mapEl, ['MarkersSetGroup', 'TextLabelMarkers']),
        'TextLabelMarker')) {
      final name = apChild(m, 'Name')?.getAttribute('Name');
      final color = parseMmColor(
          apChild(m, 'TextLabelColor')?.getAttribute('FillColor'));
      if (name == null || color == null) continue;
      map.tagColors[name] = color;
      map.tagColors[markerDisplayName(name)] = color;
    }
    map
      ..backgroundImage = readBackgroundImage(apChild(mapEl, 'StyleGroup'))
      ..style = readMapStyle(mapEl)
      ..designId = readDesignId(mapEl)
      ..taskHighlights = readTaskHighlightAll(rootEl)
      ..taskHighlightColors = readTaskHighlightColors(rootEl)
      ..views = readMapViews(mapEl)
      ..calendar = readMapCalendar(rootEl);
    return map;
  }

  /// Übernimmt nach dem Speichern die XML-Quellen aus [written] (frisch
  /// gelesene, gerade geschriebene Datei) in das weiterbearbeitete Modell
  /// [target] - Zuordnung über die IDs. So bekommen neue Themen ihre
  /// Datei-Elemente nur einmal, und das Paket kennt neue Bins.
  static void adoptSources(MindMap target, MindMap written) {
    final topics = <String, Topic>{};
    written.visitTopics((t, _, _) => topics[t.id] = t);

    target.visitTopics((t, _, _) {
      final w = topics[t.id];
      if (w != null) {
        t.source = w.source;
        final img = t.image, wImg = w.image;
        if (img != null && wImg != null && img.binId == wImg.binId) {
          img.source = wImg.source;
        }
        if (t.attachments.length == w.attachments.length) {
          for (var i = 0; i < t.attachments.length; i++) {
            if (t.attachments[i].binId == w.attachments[i].binId) {
              t.attachments[i].source = w.attachments[i].source;
            }
          }
        }
      }
    });
    final rels = {for (final r in written.relationships) r.id: r};
    for (final r in target.relationships) {
      final w = rels[r.id];
      if (w != null) {
        r.source = w.source;
        r.labelId = w.labelId;
      }
    }
    final bounds = {for (final b in written.boundaries) b.topicId: b};
    for (final b in target.boundaries) {
      final w = bounds[b.topicId];
      if (w != null) {
        b.source = w.source;
        b.id = w.id;
      }
    }
    final markers = target.markerList, wMarkers = written.markerList;
    if (markers != null && wMarkers != null && markers.sameAs(wMarkers)) {
      target.markerList = wMarkers;
    }
    target
      ..source = written.source
      ..package = written.package;
  }

  static Topic _readTree(XmlElement e, List<Boundary> boundaries,
      {bool isRoot = false}) {
    final t = readTopicFields(e);
    t.children = [
      for (final c in apChildren(apChild(e, 'SubTopics'), 'Topic'))
        _readTree(c, boundaries),
    ];
    // Beim Zentralthema sind FloatingTopics die freien Themen der Map,
    // sonst Callouts des Themas.
    if (!isRoot) {
      t.callouts = [
        for (final c in apChildren(apChild(e, 'FloatingTopics'), 'Topic'))
          _readTree(c, boundaries),
      ];
    }
    final b = readBoundary(apChild(e, 'OneBoundary'), t.id);
    if (b != null) {
      // Zusammenfassung an der Klammer (eigener Unterbaum).
      final s = summaryTopicElement(apChild(apChild(e, 'OneBoundary'), 'Boundary')!);
      if (s != null) b.summary = _readTree(s, boundaries);
      boundaries.add(b);
    }
    return t;
  }

  /// Liest die eigenen Felder eines `ap:Topic` (ohne Kinder und Callouts).
  static Topic readTopicFields(XmlElement e) {
    final t = Topic(id: e.getAttribute('OId') ?? '', source: e);
    final text = apChild(e, 'Text');
    t.textMissing = text == null;
    if (text != null) {
      t.text = text.getAttribute('PlainText') ?? '';
      t.font = readFont(apChild(text, 'Font'));
      t.fontRanges = [
        for (final r in apChildren(text, 'FontRange'))
          FontRange(
            from: parseMmInt(r.getAttribute('From')) ?? 0,
            to: parseMmInt(r.getAttribute('To')) ?? 0,
            font: readFont(r),
          ),
      ];
    }
    final notes = apPath(e, ['NotesGroup', 'NotesXhtmlData']);
    if (notes != null) {
      t.notesXhtml = notes.children.map((c) => c.toXmlString()).join();
    }
    final link = apChild(e, 'Hyperlink');
    final url = link?.getAttribute('Url');
    if (url != null) {
      t.hyperlink = Hyperlink(
        url: url,
        absolute: parseMmBool(link!.getAttribute('Absolute')) ?? false,
      );
    }
    t.attachments = [
      for (final a in apChildren(apChild(e, 'AttachmentGroup'), 'AttachmentData'))
        Attachment(
          name: a.getAttribute('FileName') ?? '',
          binId: binIdFromUri(corUriText(a) ?? ''),
          source: a,
        ),
    ];
    final image = apPath(e, ['OneImage', 'Image']);
    if (image != null) {
      final size = apChild(image, 'ImageSize');
      t.image = TopicImage(
        binId: binIdFromUri(corUriText(apChild(image, 'ImageData')) ?? ''),
        width: parseMmFloat(size?.getAttribute('Width')),
        height: parseMmFloat(size?.getAttribute('Height')),
        source: image,
      );
    }
    t.imagePosition = imagePositionFromUrn(
        apChild(e, 'TopicLayout')?.getAttribute('TopicTextAndImagePosition'));
    t.icons = readTopicIcons(e);
    t.comments = readComments(e);
    t.tags = [
      for (final l in apChildren(apChild(e, 'TextLabels'), 'TextLabel'))
        if (l.getAttribute('TextLabelName') != null)
          l.getAttribute('TextLabelName')!,
    ];
    t.task = readTask(apChild(e, 'Task'))..rollup = readTaskRollup(e);
    t.properties = readProperties(apChild(e, 'BusinessDataGroup'));
    t.formulas = [
      for (final f in apChildren(apChild(e, 'TopicFormulas'), 'Formula'))
        if (f.getAttribute('FormulaText') != null) f.getAttribute('FormulaText')!,
    ];
    t.smartFill = [
      for (final c in apChildren(apChild(e, 'ConditionalRules'), 'ConditionalRule'))
        if (c.getAttribute('FormulaText') case final f?)
          SmartFillRule.parse(f,
                  parseMmColor(c.getAttribute('TargetTopicFillColor')) ?? 0) ??
              SmartFillRule.raw(
                  f, parseMmColor(c.getAttribute('TargetTopicFillColor')) ?? 0),
    ];
    final color = apChild(e, 'Color');
    t.fillColor = parseMmColor(color?.getAttribute('FillColor'));
    t.lineColor = parseMmColor(color?.getAttribute('LineColor'));
    t.shape = shapeFromUrn(
        apChild(e, 'SubTopicShape')?.getAttribute('SubTopicShape') ??
            apChild(e, 'LabelFloatingTopicShape')
                ?.getAttribute('LabelFloatingTopicShape'));
    final callout = apChild(e, 'CalloutFloatingTopicShape')
        ?.getAttribute('CalloutFloatingTopicShape');
    if (callout != null && t.shape == TopicShape.inherit) {
      t.shape = calloutShapeFromUrn(callout);
    }
    t.layout = layoutFromXml(apChild(e, 'SubTopicsShape'));
    t.collapsed = parseMmBool(
            apChild(topicViewGroup(e), 'Collapsed')?.getAttribute('Collapsed')) ??
        false;
    // Filterzustand (Ansichten): ausgeblendet / abgeblendet.
    final visibility = apChild(topicViewGroup(e), 'Visibility');
    t.hidden = parseMmBool(visibility?.getAttribute('Hidden')) ?? false;
    t.faded = parseMmBool(visibility?.getAttribute('Faded')) ?? false;
    final offset = apChild(e, 'Offset');
    if (offset != null) {
      // Fehlende Attribute haben laut XSD den Wert 0.
      t.offsetX = parseMmFloat(offset.getAttribute('CX')) ?? 0;
      t.offsetY = parseMmFloat(offset.getAttribute('CY')) ?? 0;
      t.offsetPinned = offset.getAttribute('OffsetPriority') != null;
    }
    t.numbering = readNumbering(e);
    readInputFields(e, t);
    readTopicFormat(e, t);
    readTopicViews(e, t);
    return t;
  }

  /// `ap:TopicViewGroup` mit `ViewIndex="0"` (sonst das erste).
  static XmlElement? topicViewGroup(XmlElement topic) {
    final groups = apChildren(topic, 'TopicViewGroup').toList();
    for (final g in groups) {
      if ((g.getAttribute('ViewIndex') ?? '0') == '0') return g;
    }
    return groups.firstOrNull;
  }

  static bool isStockIcon(XmlElement icon) {
    final type = icon.getAttribute('xsi:type') ??
        icon.getAttribute('type', namespaceUri: xsiNs);
    return type != null && type.endsWith('StockIcon');
  }

  static FontSpec readFont(XmlElement? f) {
    if (f == null) return FontSpec();
    return FontSpec(
      family: f.getAttribute('Name'),
      size: parseMmFloat(f.getAttribute('Size')),
      bold: parseMmBool(f.getAttribute('Bold')),
      italic: parseMmBool(f.getAttribute('Italic')),
      underline: parseMmBool(f.getAttribute('Underline')),
      strikethrough: parseMmBool(f.getAttribute('Strikethrough')),
      color: parseMmColor(f.getAttribute('Color')),
    );
  }

  static TaskInfo readTask(XmlElement? e) {
    if (e == null) return TaskInfo();
    final prio = e.getAttribute('TaskPriority');
    final hours = parseMmInt(e.getAttribute('DurationHours'));
    final minutes = parseMmInt(e.getAttribute('DurationMinutes'));
    final resources = e.getAttribute('Resources');
    // Wie die Referenz: mehrere Ressourcen mit Semikolon, sonst mit Komma
    // getrennt (Namen mit Komma brauchen Semikolons).
    final names = resources == null || resources.trim().isEmpty
        ? <String>[]
        : resources
              .split(resources.contains(';') ? ';' : ',')
              .map((r) => r.trim())
              .where((r) => r.isNotEmpty)
              .toList();
    final loadValues = (e.getAttribute('ResourcesLoad') ?? '')
        .split(',')
        .map((v) => int.tryParse(v.trim()))
        .toList();
    final loads = <String, int>{
      for (var i = 0; i < names.length && i < loadValues.length; i++)
        if (loadValues[i] case final v? when v != 100) names[i]: v,
    };
    return TaskInfo(
      percentage: parseMmInt(e.getAttribute('TaskPercentage')),
      priority: prio == null ? null : int.tryParse(prio.replaceAll(RegExp(r'\D'), '')),
      startDate: parseMmDate(e.getAttribute('StartDate')),
      dueDate: parseMmDate(e.getAttribute('DeadlineDate')),
      durationMinutes:
          minutes ?? (hours == null ? null : hours * 60),
      effortMinutes: parseMmInt(e.getAttribute('EffortMinutes')),
      resources: names,
      resourceLoads: loads,
      milestone: parseMmBool(e.getAttribute('Milestone')) ?? false,
      // Aufgerollte (berechnete) Werte sind in der Datei schreibgeschützt.
      computed: parseMmBool(e.getAttribute('StartDateReadOnly')) == true ||
          parseMmBool(e.getAttribute('DeadlineDateReadOnly')) == true,
    );
  }

  /// Benutzerdefinierte Eigenschaften (`ap:CustomProperty`).
  static List<CustomProperty> readProperties(XmlElement? businessDataGroup) {
    final group = apPath(
        businessDataGroup, ['CustomPropertiesBusinessData', 'CustomPropertyGroup']);
    if (group == null) return [];
    return [
      for (final p in apChildren(group, 'CustomProperty')) readProperty(p),
    ];
  }

  static CustomProperty readProperty(XmlElement p) {
    final v = apChild(p, 'CustomPropertyValue');
    final type = v?.getAttribute('Type') ?? '';
    final format = v?.getAttribute('Format') ?? '';
    String value;
    String kind;
    if (format.endsWith(':Boolean')) {
      kind = 'boolean';
      final i = v?.getAttribute('Integer') ?? v?.getAttribute('Number');
      value = i == null ? '' : ((double.tryParse(i) ?? 0) != 0).toString();
    } else if (type.endsWith(':Number')) {
      kind = format.endsWith(':Currency') ? 'currency' : 'number';
      value = v?.getAttribute('Number') ?? '';
    } else if (type.endsWith(':Integer')) {
      kind = 'number';
      value = v?.getAttribute('Integer') ?? '';
    } else if (type.endsWith(':DateTime')) {
      kind = 'date';
      value = v?.getAttribute('DateTime') ?? '';
    } else {
      kind = 'text';
      value = v?.getAttribute('Text') ?? v?.getAttribute('Color') ?? '';
    }
    return CustomProperty(
      name: p.getAttribute('CustomPropertyName') ?? '',
      value: value,
      type: kind,
    );
  }

  static Relationship readRelationship(XmlElement r) {
    String ref(String index) {
      for (final g in apChildren(r, 'ConnectionGroup')) {
        if (g.getAttribute('Index') == index) {
          return apPath(g, ['Connection', 'ObjectReference'])
                  ?.getAttribute('OIdRef') ??
              '';
        }
      }
      return '';
    }

    final label = apPath(r, ['FloatingTopics', 'Topic', 'Text']);
    final rel = Relationship(
      id: r.getAttribute('OId') ?? '',
      fromId: ref('0'),
      toId: ref('1'),
      label: label?.getAttribute('PlainText') ?? '',
      color: parseMmColor(apChild(r, 'Color')?.getAttribute('LineColor')),
      source: r,
    );
    readRelationshipDetails(r, rel);
    // Beschriftung als Verbindungsende (nicht das Abhängigkeits-Symbol).
    if (rel.dependency == null) {
      rel.labelId = apPath(r, ['FloatingTopics', 'Topic'])?.getAttribute('OId');
    }
    return rel;
  }

  /// Umrandung aus `ap:OneBoundary` (source = das OneBoundary-Element).
  static Boundary? readBoundary(XmlElement? oneBoundary, String topicId) {
    final b = apChild(oneBoundary, 'Boundary');
    if (b == null) return null;
    final color = apChild(b, 'Color');
    final boundary = Boundary(
      topicId: topicId,
      id: b.getAttribute('OId'),
      fillColor: parseMmColor(color?.getAttribute('FillColor')),
      lineColor: parseMmColor(color?.getAttribute('LineColor')),
      source: oneBoundary,
    );
    readBoundaryDetails(b, boundary);
    return boundary;
  }

  static MapMetadata readMetadata(XmlElement? group) {
    final m = MapMetadata();
    if (group == null) return m;
    final description = apChild(group, 'Description');
    m.title = description?.getAttribute('Subject');
    m.description = description?.getAttribute('Comments');
    m.author = apChild(group, 'Author')?.getAttribute('UserName');
    m.company = apChild(group, 'CreatorCompany')?.getAttribute('Name');
    m.keywords = apChild(group, 'Keywords')?.getAttribute('Keywords');
    final stamps = apChild(group, 'DateTimeStamps');
    m.created = parseMmDate(stamps?.getAttribute('Created'));
    m.modified = parseMmDate(stamps?.getAttribute('LastModified'));
    return m;
  }
}

// ---------------------------------------------------------------------------
// Form und Layout
// ---------------------------------------------------------------------------

const _shapeUrns = {
  '${kUrn}Rectangle': TopicShape.rectangle,
  '${kUrn}RoundedRectangle': TopicShape.roundedRectangle,
  '${kUrn}Line': TopicShape.line,
  '${kUrn}Oval': TopicShape.ellipse,
  '${kUrn}Circle': TopicShape.circle,
  '${kUrn}Capsule': TopicShape.capsule,
  '${kUrn}Hexagon': TopicShape.hexagon,
  '${kUrn}None': TopicShape.none,
  '${kUrn}Octagon': TopicShape.octagon,
  '${kUrn}Diamond': TopicShape.diamond,
  '${kUrn}Data': TopicShape.data,
  '${kUrn}Database': TopicShape.database,
  '${kUrn}PredefinedProcess': TopicShape.predefinedProcess,
  '${kUrn}Document': TopicShape.document,
};

/// `SubTopicShape`-URN → Form. Unbekannte Formen (Raute, Datenbank …) gelten
/// als `inherit` und bleiben beim Speichern unangetastet in der Datei.
TopicShape shapeFromUrn(String? urn) => _shapeUrns[urn] ?? TopicShape.inherit;

/// Form → `SubTopicShape`-URN (null für `inherit`).
String? urnForShape(TopicShape shape) => switch (shape) {
      TopicShape.rectangle => '${kUrn}Rectangle',
      TopicShape.roundedRectangle => '${kUrn}RoundedRectangle',
      TopicShape.line => '${kUrn}Line',
      TopicShape.ellipse => '${kUrn}Oval',
      TopicShape.capsule => '${kUrn}Capsule',
      TopicShape.hexagon => '${kUrn}Hexagon',
      TopicShape.none => '${kUrn}None',
      TopicShape.octagon => '${kUrn}Octagon',
      TopicShape.circle => '${kUrn}Circle',
      TopicShape.diamond => '${kUrn}Diamond',
      TopicShape.data => '${kUrn}Data',
      TopicShape.database => '${kUrn}Database',
      TopicShape.predefinedProcess => '${kUrn}PredefinedProcess',
      TopicShape.document => '${kUrn}Document',
      TopicShape.inherit => null,
    };

/// Form einer Anmerkung (`CalloutFloatingTopicShape`): Sprechblasen der
/// Referenz entsprechen den gewöhnlichen Formen.
TopicShape calloutShapeFromUrn(String? urn) => switch (urn) {
      '${kUrn}RectangleBalloon' => TopicShape.rectangle,
      '${kUrn}RoundedRectangleBalloon' => TopicShape.roundedRectangle,
      '${kUrn}OvalBalloon' => TopicShape.ellipse,
      '${kUrn}CalloutLine' => TopicShape.line,
      _ => shapeFromUrn(urn),
    };

/// Form → `CalloutFloatingTopicShape`-URN (Sprechblasen wie die Referenz).
String? urnForCalloutShape(TopicShape shape) => switch (shape) {
      TopicShape.rectangle => '${kUrn}RectangleBalloon',
      TopicShape.roundedRectangle => '${kUrn}RoundedRectangleBalloon',
      TopicShape.ellipse => '${kUrn}OvalBalloon',
      TopicShape.line => '${kUrn}CalloutLine',
      TopicShape.circle => '${kUrn}OvalBalloon',
      _ => urnForShape(shape),
    };

const _imagePositionUrns = {
  '${kUrn}TextRightImageLeft': ImagePosition.left,
  '${kUrn}TextLeftImageRight': ImagePosition.right,
  '${kUrn}TextBottomImageTop': ImagePosition.above,
  '${kUrn}TextTopImageBottom': ImagePosition.below,
};

/// `TopicTextAndImagePosition`-URN → Bildlage (null = nicht gesetzt).
ImagePosition? imagePositionFromUrn(String? urn) => _imagePositionUrns[urn];

/// Bildlage → `TopicTextAndImagePosition`-URN.
String urnForImagePosition(ImagePosition p) =>
    _imagePositionUrns.entries.firstWhere((e) => e.value == p).key;

/// Layout aus `ap:SubTopicsShape`.
///
/// Das Format kennt kein Layout-Feld, sondern beschreibt die Anordnung über
/// Wachstumsrichtung und Ausrichtung:
/// - `SubTopicsGrowth=Vertical` → Organigramm (`VerticalGrowthDirection` Up/Down)
/// - `SubTopicsAlignment=Line` → Zeitleiste
/// - `SubTopicsAlignment=Bottom` → Baum (Unterthemen unter dem Elternthema)
/// - `SubTopicsGrowthDirection` Right/Left/LeftAndRight → rechts/links/Map
TopicLayout layoutFromXml(XmlElement? shape) {
  if (shape == null) return TopicLayout.inherit;
  final growth = shape.getAttribute('SubTopicsGrowth');
  final direction = shape.getAttribute('SubTopicsGrowthDirection');
  final vertical = shape.getAttribute('SubTopicsVerticalGrowthDirection');
  final alignment = shape.getAttribute('SubTopicsAlignment');
  if (growth == '${kUrn}Vertical') {
    return vertical == '${kUrn}Up'
        ? TopicLayout.orgChartUp
        : TopicLayout.orgChartDown;
  }
  if (alignment == '${kUrn}Line') return TopicLayout.timeline;
  if (alignment == '${kUrn}Bottom') {
    return direction == '${kUrn}Left'
        ? TopicLayout.treeLeft
        : TopicLayout.treeRight;
  }
  if (growth == '${kUrn}Horizontal' || growth == null) {
    switch (direction) {
      case '${kUrn}Right':
        return TopicLayout.right;
      case '${kUrn}Left':
        return TopicLayout.left;
      case '${kUrn}LeftAndRight':
        return TopicLayout.map;
    }
  }
  return TopicLayout.inherit;
}

/// Attribute von `ap:SubTopicsShape`, die das Layout bestimmen.
const layoutAttributes = [
  'SubTopicsGrowth',
  'SubTopicsGrowthDirection',
  'SubTopicsVerticalGrowthDirection',
  'SubTopicsAlignment',
];

/// Attributwerte für ein Layout (leer bei `inherit`).
Map<String, String> layoutAttributeValues(TopicLayout layout) {
  const h = '${kUrn}Horizontal';
  return switch (layout) {
    TopicLayout.map => {
        'SubTopicsGrowth': h,
        'SubTopicsGrowthDirection': '${kUrn}LeftAndRight',
        'SubTopicsAlignment': '${kUrn}Center',
      },
    TopicLayout.right => {
        'SubTopicsGrowth': h,
        'SubTopicsGrowthDirection': '${kUrn}Right',
        'SubTopicsAlignment': '${kUrn}Center',
      },
    TopicLayout.left => {
        'SubTopicsGrowth': h,
        'SubTopicsGrowthDirection': '${kUrn}Left',
        'SubTopicsAlignment': '${kUrn}Center',
      },
    TopicLayout.treeRight => {
        'SubTopicsGrowth': h,
        'SubTopicsGrowthDirection': '${kUrn}Right',
        'SubTopicsAlignment': '${kUrn}Bottom',
      },
    TopicLayout.treeLeft => {
        'SubTopicsGrowth': h,
        'SubTopicsGrowthDirection': '${kUrn}Left',
        'SubTopicsAlignment': '${kUrn}Bottom',
      },
    TopicLayout.orgChartDown => {
        'SubTopicsGrowth': '${kUrn}Vertical',
        'SubTopicsVerticalGrowthDirection': '${kUrn}Down',
        'SubTopicsAlignment': '${kUrn}Center',
      },
    TopicLayout.orgChartUp => {
        'SubTopicsGrowth': '${kUrn}Vertical',
        'SubTopicsVerticalGrowthDirection': '${kUrn}Up',
        'SubTopicsAlignment': '${kUrn}Center',
      },
    TopicLayout.timeline => {
        'SubTopicsGrowth': h,
        'SubTopicsGrowthDirection': '${kUrn}Right',
        'SubTopicsAlignment': '${kUrn}Line',
      },
    TopicLayout.inherit => const {},
  };
}
