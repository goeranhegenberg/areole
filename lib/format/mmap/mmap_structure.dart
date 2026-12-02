// Struktur-Elemente im .mmap-Format: Verbindungs-Details (Kontrollpunkte,
// Pfeile, Linienform), Umrandungs-Form, Nummerierung (`cor:Custom`
// Mm5Numbering), Map-Design (`ap:StyleGroup`) und Areole-Design-Kennung.
//
// Lesen und Patchen liegen hier zusammen, damit Reader und Writer nur je
// einen Aufruf brauchen. Der Writer patcht wie überall nur Felder, deren
// Modellwert sich vom aus der Quelle gelesenen Wert unterscheidet.

import 'package:xml/xml.dart';

import '../../model/mind_map.dart';
import 'mmap_ids.dart';
import 'mmap_reader.dart';
import 'mmap_xml.dart';

/// URI der Aufgaben-Abhängigkeiten an `ap:Relationship` (so schreibt es
/// Referenz 17: `cor:Custom … cst0:DependencyType="FinishToStart"`).
const taskDependencyUri = 'http://schemas.iaresearch.com/PTMAddin';

/// URI, unter der Areole das gewählte Map-Design an `ap:Map` ablegt.
const areoleDesignUri = 'http://schemas.intsode.com/Areole/MapDesign/2026';

// ---------------------------------------------------------------------------
// URN-Zuordnungen
// ---------------------------------------------------------------------------

String _pascal(String s) => s[0].toUpperCase() + s.substring(1);

T? _enumFromUrn<T extends Enum>(List<T> values, String? urn,
    [String Function(T)? name]) {
  if (urn == null) return null;
  for (final v in values) {
    if (urn == '$kUrn${name?.call(v) ?? _pascal(v.name)}') return v;
  }
  return null;
}

String _urn<T extends Enum>(T v, [String Function(T)? name]) =>
    '$kUrn${name?.call(v) ?? _pascal(v.name)}';

String _arrowName(ArrowHead a) => switch (a) {
      ArrowHead.none => 'NoArrow',
      ArrowHead.arrow => 'Arrow',
      ArrowHead.openArrow => 'OpenArrow',
      ArrowHead.stealth => 'StealthArrow',
      ArrowHead.diamond => 'DiamondArrow',
      ArrowHead.oval => 'OvalArrow',
    };

ArrowHead? arrowFromUrn(String? urn) =>
    _enumFromUrn(ArrowHead.values, urn, _arrowName);
String urnForArrow(ArrowHead a) => _urn(a, _arrowName);

RelationshipLineShape? lineShapeFromUrn(String? urn) =>
    _enumFromUrn(RelationshipLineShape.values, urn);
String urnForLineShape(RelationshipLineShape s) => _urn(s);

LineDash? dashFromUrn(String? urn) => _enumFromUrn(LineDash.values, urn);
String urnForDash(LineDash d) => _urn(d);

BoundaryShape? boundaryShapeFromUrn(String? urn) =>
    _enumFromUrn(BoundaryShape.values, urn);
String urnForBoundaryShape(BoundaryShape s) => _urn(s);

BranchLineStyle? branchLineFromUrn(String? urn) =>
    _enumFromUrn(BranchLineStyle.values, urn);
String urnForBranchLine(BranchLineStyle s) => _urn(s);

/// Form aus einer Standardformat-Angabe; null wenn nicht angegeben.
TopicShape? _shapeOrNull(String? urn) {
  if (urn == null) return null;
  return switch (urn) {
    '${kUrn}RectangleBalloon' => TopicShape.rectangle,
    '${kUrn}RoundedRectangleBalloon' => TopicShape.roundedRectangle,
    '${kUrn}OvalBalloon' => TopicShape.ellipse,
    '${kUrn}CalloutLine' => TopicShape.line,
    _ => shapeFromUrn(urn),
  };
}

// ---------------------------------------------------------------------------
// Verbindungen
// ---------------------------------------------------------------------------

XmlElement? _connectionGroup(XmlElement rel, String index) {
  for (final g in apChildren(rel, 'ConnectionGroup')) {
    if (g.getAttribute('Index') == index) return g;
  }
  return null;
}

MmPoint? _point(XmlElement? connection) {
  if (connection == null) return null;
  final x = parseMmFloat(connection.getAttribute('CX'));
  final y = parseMmFloat(connection.getAttribute('CY'));
  if (x == null && y == null) return null;
  return MmPoint(x ?? 0, y ?? 0);
}

/// Ergänzt die Struktur-Felder einer gelesenen Verbindung.
void readRelationshipDetails(XmlElement r, Relationship rel) {
  final g0 = _connectionGroup(r, '0');
  final g1 = _connectionGroup(r, '1');
  rel
    ..control1 = _point(apChild(g0, 'Connection'))
    ..control2 = _point(apChild(g1, 'Connection'))
    ..startArrow = arrowFromUrn(
        apChild(g0, 'ConnectionStyle')?.getAttribute('ConnectionShape'))
    ..endArrow = arrowFromUrn(
        apChild(g1, 'ConnectionStyle')?.getAttribute('ConnectionShape'));
  final line = apChild(r, 'LineStyle');
  rel
    ..dash = dashFromUrn(line?.getAttribute('LineDashStyle'))
    ..lineWidth = parseMmFloat(line?.getAttribute('LineWidth'))
    ..autoRoute =
        parseMmBool(apChild(r, 'AutoRoute')?.getAttribute('AutoRouting'))
    ..lineShape = lineShapeFromUrn(
        apChild(r, 'RelationshipLineShape')?.getAttribute('LineShape'))
    ..dependency = readTaskDependency(r);
}

/// Setzt ein Attribut auf einem (bei Bedarf neu angelegten) Kind; entfernt
/// das Kind wieder, wenn es danach keine Attribute außer `Dirty` mehr hat.
void _patchValue(
  XmlElement parent,
  String local,
  List<String> order,
  String attribute,
  String? value,
) {
  var el = apChild(parent, local);
  if (value == null) {
    if (el == null) return;
    el.removeAttribute(attribute);
    if (!hasOtherAttributes(el, const {'Dirty'}) && !hasChildElements(el)) {
      removeApChildren(parent, local);
    }
    return;
  }
  el ??= ensureApChild(parent, local, order);
  el.setAttribute(attribute, value);
}

/// Patcht die Struktur-Felder von [el] (Kopie des Originals oder neu), wo
/// sich [r] von [orig] unterscheidet. Die ConnectionGroups existieren bereits.
void patchRelationshipDetails(XmlElement el, Relationship r, Relationship? orig) {
  void connection(String index, MmPoint? p, MmPoint? old) {
    if (p == old) return;
    final conn = apChild(_connectionGroup(el, index), 'Connection');
    if (conn == null) return;
    conn.setAttribute('CX', p == null ? null : formatMmFloat(p.x));
    conn.setAttribute('CY', p == null ? null : formatMmFloat(p.y));
  }

  connection('0', r.control1, orig?.control1);
  connection('1', r.control2, orig?.control2);

  void arrow(String index, ArrowHead? a, ArrowHead? old) {
    if (a == old) return;
    final g = _connectionGroup(el, index);
    if (g == null) return;
    _patchValue(g, 'ConnectionStyle', const ['Connection', 'ConnectionStyle'],
        'ConnectionShape', a == null ? null : urnForArrow(a));
  }

  arrow('0', r.startArrow, orig?.startArrow);
  arrow('1', r.endArrow, orig?.endArrow);

  if (r.dash != orig?.dash) {
    _patchValue(el, 'LineStyle', relationshipChildOrder, 'LineDashStyle',
        r.dash == null ? null : urnForDash(r.dash!));
  }
  if (r.lineWidth != orig?.lineWidth) {
    _patchValue(el, 'LineStyle', relationshipChildOrder, 'LineWidth',
        r.lineWidth == null ? null : formatMmFloat(r.lineWidth!));
  }
  if (r.autoRoute != orig?.autoRoute) {
    _patchValue(el, 'AutoRoute', relationshipChildOrder, 'AutoRouting',
        r.autoRoute == null ? null : formatMmBool(r.autoRoute!));
  }
  if (r.lineShape != orig?.lineShape) {
    _patchValue(el, 'RelationshipLineShape', relationshipChildOrder,
        'LineShape', r.lineShape == null ? null : urnForLineShape(r.lineShape!));
  }
  patchTaskDependency(el, r.dependency, orig?.dependency);
}

// ---------------------------------------------------------------------------
// Aufgaben-Abhängigkeiten (Gantt)
// ---------------------------------------------------------------------------

/// Abhängigkeit einer Verbindung, null = gewöhnliche Verbindung.
TaskDependency? readTaskDependency(XmlElement relationship) {
  final c = corCustom(relationship, taskDependencyUri);
  final v = c == null ? null : customAttr(c, 'DependencyType');
  if (v == null) return null;
  for (final d in TaskDependency.values) {
    if (_pascal(d.name) == v) return d;
  }
  return null;
}

/// Schreibt bzw. entfernt die Abhängigkeit wie Referenz 17: `cor:Custom`
/// mit `DependencyType` und - nur bei neu angelegten Abhängigkeiten - das
/// kleine Abhängigkeits-Symbol als leeres Thema in `ap:FloatingTopics`
/// (`DependencyIcon="TRUE"`).
void patchTaskDependency(
  XmlElement el,
  TaskDependency? d,
  TaskDependency? orig,
) {
  if (d == orig) return;
  final existing = corCustom(el, taskDependencyUri);
  if (d == null) {
    if (existing != null) el.children.remove(existing);
    final ft = apChild(el, 'FloatingTopics');
    if (ft != null) {
      ft.children.removeWhere(
        (t) => t is XmlElement && corCustom(t, taskDependencyUri) != null,
      );
      if (!hasChildElements(ft)) removeApChildren(el, 'FloatingTopics');
    }
    return;
  }
  final value = _pascal(d.name);
  if (existing != null) {
    final attr = existing.attributes
        .where(
          (a) => a.name.local == 'DependencyType' && a.name.prefix != 'xmlns',
        )
        .firstOrNull;
    if (attr != null) {
      attr.value = value;
      existing.setAttribute('Dirty', dirtyTrue);
      return;
    }
    el.children.remove(existing);
  }
  insertOrdered(
    el,
    newCorCustom(taskDependencyUri, {'DependencyType': value}),
    relationshipChildOrder,
  );
  if (apChild(el, 'FloatingTopics') == null) {
    final ft = ensureApChild(
      el,
      'FloatingTopics',
      relationshipChildOrder,
      create: () => newAp('FloatingTopics'),
    );
    ft.children.add(_dependencyIconTopic());
  }
}

XmlElement _dependencyIconTopic() {
  const margin = '0.10000000149011612';
  Map<String, String> shape(String attr) => {
        attr: '${kUrn}None',
        'Dirty': dirtyTrue,
        'LeftMargin': margin,
        'RightMargin': margin,
        'TopMargin': margin,
        'BottomMargin': margin,
      };
  return newAp('Topic', {
    'Dirty': dirtyTrue,
    'OId': newMmapId(),
    'Gen': bitsetZero,
  })
    ..children.addAll([
      newCorCustom(taskDependencyUri, {'DependencyIcon': 'TRUE'}),
      newAp('TopicViewGroup', {'ViewIndex': '0'}),
      newAp('Text', {'Dirty': dirtyTrue, 'PlainText': '', 'ReadOnly': 'false'})
        ..children.add(newAp('Font')),
      newAp('Color', {'Dirty': dirtyTrue, 'FillColor': 'ffffffff'}),
      newAp('SubTopicShape', shape('SubTopicShape')),
      newAp('LabelFloatingTopicShape', shape('LabelFloatingTopicShape')),
      newAp('CalloutFloatingTopicShape', shape('CalloutFloatingTopicShape')),
    ]);
}

// ---------------------------------------------------------------------------
// Umrandungen
// ---------------------------------------------------------------------------

/// Ergänzt Form und Linie einer gelesenen Umrandung (`ap:Boundary`).
void readBoundaryDetails(XmlElement boundary, Boundary b) {
  final line = apChild(boundary, 'LineStyle');
  b
    ..shape = boundaryShapeFromUrn(
        apChild(boundary, 'BoundaryShape')?.getAttribute('BoundaryShape'))
    ..dash = dashFromUrn(line?.getAttribute('LineDashStyle'))
    ..lineWidth = parseMmFloat(line?.getAttribute('LineWidth'));
}

void patchBoundaryDetails(XmlElement boundary, Boundary b, Boundary? orig) {
  if (b.shape != orig?.shape) {
    _patchValue(boundary, 'BoundaryShape', boundaryChildOrder, 'BoundaryShape',
        b.shape == null ? null : urnForBoundaryShape(b.shape!));
  }
  if (b.dash != orig?.dash) {
    _patchValue(boundary, 'LineStyle', boundaryChildOrder, 'LineDashStyle',
        b.dash == null ? null : urnForDash(b.dash!));
  }
  if (b.lineWidth != orig?.lineWidth) {
    _patchValue(boundary, 'LineStyle', boundaryChildOrder, 'LineWidth',
        b.lineWidth == null ? null : formatMmFloat(b.lineWidth!));
  }
}

// ---------------------------------------------------------------------------
// Zweig-Format (Linienform, Breite, Abstände)
// ---------------------------------------------------------------------------

/// Liest Linienform, Breite und Abstände eines Themas.
void readTopicFormat(XmlElement e, Topic t) {
  final sub = apChild(e, 'SubTopicsShape');
  t
    ..branchLine =
        branchLineFromUrn(sub?.getAttribute('SubTopicsConnectionStyle'))
    ..childSpacing = parseMmFloat(sub?.getAttribute('DistanceFromParent'))
    ..siblingSpacing =
        parseMmFloat(sub?.getAttribute('DistanceBetweenSiblings'))
    ..width = parseMmFloat(apChild(e, 'TopicLayout')?.getAttribute('Width'));
}

/// Patcht Linienform, Breite und Abstände, wo sie sich geändert haben.
void patchTopicFormat(XmlElement e, Topic t, Topic o) {
  if (t.branchLine != o.branchLine) {
    _patchValue(e, 'SubTopicsShape', topicChildOrder,
        'SubTopicsConnectionStyle',
        t.branchLine == null ? null : urnForBranchLine(t.branchLine!));
  }
  if (t.childSpacing != o.childSpacing) {
    _patchValue(e, 'SubTopicsShape', topicChildOrder, 'DistanceFromParent',
        t.childSpacing == null ? null : formatMmFloat(t.childSpacing!));
  }
  if (t.siblingSpacing != o.siblingSpacing) {
    _patchValue(e, 'SubTopicsShape', topicChildOrder,
        'DistanceBetweenSiblings',
        t.siblingSpacing == null ? null : formatMmFloat(t.siblingSpacing!));
  }
  if (t.width != o.width) {
    _patchValue(e, 'TopicLayout', topicChildOrder, 'Width',
        t.width == null ? null : formatMmFloat(t.width!));
  }
}

// ---------------------------------------------------------------------------
// cor:Custom (Nummerierung, Areole-Design)
// ---------------------------------------------------------------------------

/// Nummerierung eines Themas aus `cor:Custom` (Mm5Numbering).
TopicNumbering? readNumbering(XmlElement topic) {
  final c = corCustom(topic, numberingUri);
  if (c == null) return null;
  List<String> split(String? v, List<String> fallback) =>
      v == null ? fallback : v.split('*');
  return TopicNumbering(
    depth: int.tryParse(customAttr(c, 'Depth') ?? '') ?? 1,
    styles: split(customAttr(c, 'Numbering'), ['1', '1', '1', '1', '1']),
    separators: split(customAttr(c, 'Separators'), ['.', '.', '.', '.', '']),
    levelTexts: [
      for (var i = 1; i <= 5; i++) customAttr(c, 'Level${i}Text') ?? '',
    ],
    repeat: int.tryParse(customAttr(c, 'Repeat') ?? '') ?? 3,
    source: c,
  );
}

Map<String, String> _numberingAttributes(TopicNumbering n) => {
      'Depth': '${n.depth}',
      for (var i = 0; i < 5; i++)
        'Level${i + 1}Text': i < n.levelTexts.length ? n.levelTexts[i] : '',
      'Numbering': n.styles.join('*'),
      'Separators': n.separators.join('*'),
      'Repeat': '${n.repeat}',
    };

/// Schreibt/entfernt die Nummerierung am Thema [e], falls geändert.
void patchNumbering(XmlElement e, TopicNumbering? n, TopicNumbering? orig) {
  if (n == null && orig == null) return;
  if (n != null && n.sameAs(orig)) return;
  final existing = corCustom(e, numberingUri);
  if (n == null) {
    if (existing != null) e.children.remove(existing);
    return;
  }
  if (existing != null) {
    // Vorhandene Attribute (Präfix der Datei) aktualisieren.
    for (final entry in _numberingAttributes(n).entries) {
      final attr = existing.attributes
          .where((a) => a.name.local == entry.key && a.name.prefix != 'xmlns')
          .firstOrNull;
      if (attr != null) {
        attr.value = entry.value;
      } else {
        final prefix = existing.attributes
                .where((a) =>
                    a.name.prefix == 'xmlns' && a.value == numberingUri)
                .firstOrNull
                ?.name
                .local ??
            'cst0';
        existing.attributes.add(
            XmlAttribute(XmlName.qualified('$prefix:${entry.key}'), entry.value));
      }
    }
    existing.setAttribute('Dirty', dirtyTrue);
    return;
  }
  insertOrdered(e, newCorCustom(numberingUri, _numberingAttributes(n)),
      topicChildOrder);
}

/// Areole-Design-Kennung aus `ap:Map`.
String? readDesignId(XmlElement map) {
  final c = corCustom(map, areoleDesignUri);
  return c == null ? null : customAttr(c, 'Design');
}

void patchDesignId(XmlElement map, String? id, String? orig) {
  if (id == orig) return;
  final existing = corCustom(map, areoleDesignUri);
  if (id == null) {
    if (existing != null) map.children.remove(existing);
    return;
  }
  if (existing != null) {
    final attr = existing.attributes
        .where((a) => a.name.local == 'Design' && a.name.prefix != 'xmlns')
        .firstOrNull;
    if (attr != null) {
      attr.value = id;
      return;
    }
    map.children.remove(existing);
  }
  insertOrdered(map, newCorCustom(areoleDesignUri, {'Design': id}), mapChildOrder);
}

// ---------------------------------------------------------------------------
// Map-Design (ap:StyleGroup)
// ---------------------------------------------------------------------------

const _topicDefaultsOrder = [
  'DefaultColor',
  'DefaultText',
  'DefaultSubTopicShape',
  'DefaultLabelFloatingTopicShape',
  'DefaultCalloutFloatingTopicShape',
  'DefaultTopicLayout',
  'DefaultSubTopicsShape',
  'DefaultSubTopicsVisibility',
];

const _relationshipDefaultsOrder = [
  'DefaultColor',
  'DefaultLineStyle',
  'DefaultConnectionStyle',
  'DefaultRelationshipLineShape',
];

const _boundaryDefaultsOrder = ['DefaultLineStyle', 'DefaultBoundaryShape'];

/// Welche Formangabe eine Gruppe nutzt.
enum _ShapeKind { topic, callout, label }

/// Gruppe für eine Objektart (`RootSubTopicDefaultsGroup Level=n` …).
XmlElement? _group(XmlElement style, String local, {String? level}) {
  for (final g in apChildren(style, local)) {
    if (level == null || (g.getAttribute('Level') ?? '0') == level) return g;
  }
  return null;
}

TopicStyleDefaults _readTopicDefaults(XmlElement? g, _ShapeKind kind) {
  if (g == null) return TopicStyleDefaults();
  final color = apChild(g, 'DefaultColor');
  final text = apChild(g, 'DefaultText');
  final font = apChild(text, 'Font');
  final shapeEl = switch (kind) {
    _ShapeKind.topic => apChild(g, 'DefaultSubTopicShape'),
    _ShapeKind.callout => apChild(g, 'DefaultCalloutFloatingTopicShape'),
    _ShapeKind.label => apChild(g, 'DefaultLabelFloatingTopicShape'),
  };
  final shapeAttr = switch (kind) {
    _ShapeKind.topic => 'SubTopicShape',
    _ShapeKind.callout => 'CalloutFloatingTopicShape',
    _ShapeKind.label => 'LabelFloatingTopicShape',
  };
  final layout = apChild(g, 'DefaultTopicLayout');
  final sub = apChild(g, 'DefaultSubTopicsShape');
  double? mm(XmlElement? e, String a) => parseMmFloat(e?.getAttribute(a));
  final align = text?.getAttribute('TextAlignment');
  return TopicStyleDefaults(
    fillColor: parseMmColor(color?.getAttribute('FillColor')),
    lineColor: parseMmColor(color?.getAttribute('LineColor')),
    fontColor: parseMmColor(font?.getAttribute('Color')),
    fontSize: parseMmFloat(font?.getAttribute('Size')),
    fontFamily: font?.getAttribute('Name'),
    bold: parseMmBool(font?.getAttribute('Bold')),
    shape: _shapeOrNull(shapeEl?.getAttribute(shapeAttr)),
    branchLine: branchLineFromUrn(sub?.getAttribute('SubTopicsConnectionStyle')),
    italic: parseMmBool(font?.getAttribute('Italic')),
    marginLeft: mm(shapeEl, 'LeftMargin'),
    marginRight: mm(shapeEl, 'RightMargin'),
    marginTop: mm(shapeEl, 'TopMargin'),
    marginBottom: mm(shapeEl, 'BottomMargin'),
    padding: mm(layout, 'Padding'),
    width: mm(layout, 'Width'),
    siblingDistance: mm(sub, 'DistanceBetweenSiblings'),
    centerText: align == null ? null : align == '${kUrn}Center',
  );
}

/// Alle Gruppen [local] nach `Level` sortiert (0, 1, 2 …).
List<XmlElement> _levels(XmlElement style, String local) {
  final all = apChildren(style, local).toList()
    ..sort((a, b) => (int.tryParse(a.getAttribute('Level') ?? '0') ?? 0)
        .compareTo(int.tryParse(b.getAttribute('Level') ?? '0') ?? 0));
  return all;
}

/// Liest den von Areole genutzten Teil von `ap:StyleGroup`.
MapStyle? readMapStyle(XmlElement map) {
  final style = apChild(map, 'StyleGroup');
  if (style == null) return null;
  final rel = apChild(style, 'RelationshipDefaultsGroup');
  final relLine = apChild(rel, 'DefaultLineStyle');
  ArrowHead? relArrow(String index) {
    final styles = apChildren(rel, 'DefaultConnectionStyle').toList();
    for (var i = 0; i < styles.length; i++) {
      if ((styles[i].getAttribute('Index') ?? '$i') == index) {
        return arrowFromUrn(styles[i].getAttribute('ConnectionShape'));
      }
    }
    return null;
  }

  final bnd = apChild(style, 'BoundaryDefaultsGroup');
  final bndLine = apChild(bnd, 'DefaultLineStyle');
  return MapStyle(
    central:
        _readTopicDefaults(apChild(style, 'RootTopicDefaultsGroup'), _ShapeKind.topic),
    main: _readTopicDefaults(
        _group(style, 'RootSubTopicDefaultsGroup', level: '0'), _ShapeKind.topic),
    sub: _readTopicDefaults(
        _group(style, 'RootSubTopicDefaultsGroup', level: '1'), _ShapeKind.topic),
    deep: _readTopicDefaults(
        _group(style, 'RootSubTopicDefaultsGroup', level: '2'), _ShapeKind.topic),
    callout: _readTopicDefaults(
        apChild(style, 'CalloutTopicDefaultsGroup'), _ShapeKind.callout),
    floating: _readTopicDefaults(
        apChild(style, 'LabelTopicDefaultsGroup'), _ShapeKind.label),
    calloutSub: _readTopicDefaults(
        _group(style, 'CalloutSubTopicDefaultsGroup', level: '0'),
        _ShapeKind.topic),
    floatingSub: _readTopicDefaults(
        _group(style, 'LabelSubTopicDefaultsGroup', level: '0'),
        _ShapeKind.topic),
    floatingDeep: _readTopicDefaults(
        _group(style, 'LabelSubTopicDefaultsGroup', level: '1'),
        _ShapeKind.topic),
    orgChart: [
      if (apChild(style, 'OrgChartTopicDefaultsGroup') case final g?)
        _readTopicDefaults(g, _ShapeKind.topic),
      for (final g in _levels(style, 'OrgChartSubTopicDefaultsGroup'))
        _readTopicDefaults(g, _ShapeKind.topic),
    ],
    timeline: [
      for (final g in _levels(style, 'TimelineSubTopicDefaultsGroup'))
        _readTopicDefaults(g, _ShapeKind.topic),
    ],
    hideCollapseSign: parseMmBool(
        apChild(style, 'Structure')?.getAttribute('HideCollapseSign')),
    relationshipColor:
        parseMmColor(apChild(rel, 'DefaultColor')?.getAttribute('LineColor')),
    relationshipDash: dashFromUrn(relLine?.getAttribute('LineDashStyle')),
    relationshipWidth: parseMmFloat(relLine?.getAttribute('LineWidth')),
    relationshipShape: lineShapeFromUrn(
        apChild(rel, 'DefaultRelationshipLineShape')?.getAttribute('LineShape')),
    relationshipStart: relArrow('0'),
    relationshipEnd: relArrow('1'),
    boundaryShape: boundaryShapeFromUrn(
        apChild(bnd, 'DefaultBoundaryShape')?.getAttribute('BoundaryShape')),
    boundaryDash: dashFromUrn(bndLine?.getAttribute('LineDashStyle')),
    boundaryWidth: parseMmFloat(bndLine?.getAttribute('LineWidth')),
    flowchart: apChild(apChild(style, 'RootTopicDefaultsGroup'),
                    'DefaultSubTopicsShape')
                ?.getAttribute('SubTopicsAlignment') ==
            '${kUrn}Flow'
        ? true
        : null,
  );
}

XmlElement _ensureGroup(XmlElement style, String local, {String? level}) {
  final existing = _group(style, local, level: level);
  if (existing != null) return existing;
  final g = newAp(local, {'Level': ?level});
  if (level != null) {
    // Nach der letzten Gruppe gleichen Namens einsortieren.
    final same = apChildren(style, local).toList();
    if (same.isNotEmpty) {
      style.children.insert(style.children.indexOf(same.last) + 1, g);
      return g;
    }
  }
  insertOrdered(style, g, styleGroupChildOrder);
  return g;
}

String? _fmtColor(int? c) => c == null ? null : formatMmColor(c);

void _patchTopicDefaults(XmlElement style, String local, String? level,
    _ShapeKind kind, TopicStyleDefaults n, TopicStyleDefaults o) {
  if (n.sameAs(o)) return;
  final g = _ensureGroup(style, local, level: level);
  void color(String attr, int? v, int? old) {
    if (v == old) return;
    _patchValue(g, 'DefaultColor', _topicDefaultsOrder, attr, _fmtColor(v));
  }

  color('FillColor', n.fillColor, o.fillColor);
  color('LineColor', n.lineColor, o.lineColor);
  if (n.fontColor != o.fontColor ||
      n.fontSize != o.fontSize ||
      n.fontFamily != o.fontFamily ||
      n.bold != o.bold) {
    final text = ensureApChild(g, 'DefaultText', _topicDefaultsOrder,
        create: () => newAp('DefaultText', {'Dirty': dirtyTrue})
          ..children.add(newAp('Font')));
    var font = apChild(text, 'Font');
    if (font == null) {
      font = newAp('Font');
      text.children.insert(0, font);
    }
    if (n.fontColor != o.fontColor) {
      font.setAttribute('Color', _fmtColor(n.fontColor));
    }
    if (n.fontSize != o.fontSize) {
      font.setAttribute(
          'Size', n.fontSize == null ? null : formatMmFloat(n.fontSize!));
    }
    if (n.fontFamily != o.fontFamily) font.setAttribute('Name', n.fontFamily);
    if (n.bold != o.bold) {
      font.setAttribute('Bold', n.bold == null ? null : formatMmBool(n.bold!));
    }
  }
  if (n.shape != o.shape) {
    final urn = n.shape == null ? null : urnForShape(n.shape!);
    switch (kind) {
      case _ShapeKind.topic:
        _patchValue(g, 'DefaultSubTopicShape', _topicDefaultsOrder,
            'SubTopicShape', urn);
      case _ShapeKind.callout:
        final balloon = switch (n.shape) {
          TopicShape.rectangle => '${kUrn}RectangleBalloon',
          TopicShape.roundedRectangle => '${kUrn}RoundedRectangleBalloon',
          TopicShape.ellipse => '${kUrn}OvalBalloon',
          TopicShape.line => '${kUrn}CalloutLine',
          _ => urn,
        };
        _patchValue(g, 'DefaultCalloutFloatingTopicShape', _topicDefaultsOrder,
            'CalloutFloatingTopicShape', balloon);
      case _ShapeKind.label:
        _patchValue(g, 'DefaultLabelFloatingTopicShape', _topicDefaultsOrder,
            'LabelFloatingTopicShape', urn);
    }
  }
  if (n.branchLine != o.branchLine) {
    _patchValue(g, 'DefaultSubTopicsShape', _topicDefaultsOrder,
        'SubTopicsConnectionStyle',
        n.branchLine == null ? null : urnForBranchLine(n.branchLine!));
  }
}

/// Schreibt Änderungen an [style] in die `ap:StyleGroup` von [map].
void patchMapStyle(XmlElement map, MapStyle? style) {
  if (style == null) return;
  final orig = readMapStyle(map) ?? MapStyle();
  if (style.sameAs(orig)) return;
  final sg = ensureApChild(map, 'StyleGroup', mapChildOrder,
      create: () => newAp('StyleGroup'));
  _patchTopicDefaults(sg, 'RootTopicDefaultsGroup', null, _ShapeKind.topic,
      style.central, orig.central);
  _patchTopicDefaults(sg, 'RootSubTopicDefaultsGroup', '0', _ShapeKind.topic,
      style.main, orig.main);
  _patchTopicDefaults(sg, 'RootSubTopicDefaultsGroup', '1', _ShapeKind.topic,
      style.sub, orig.sub);
  _patchTopicDefaults(sg, 'RootSubTopicDefaultsGroup', '2', _ShapeKind.topic,
      style.deep, orig.deep);
  _patchTopicDefaults(sg, 'CalloutTopicDefaultsGroup', null, _ShapeKind.callout,
      style.callout, orig.callout);
  _patchTopicDefaults(sg, 'LabelTopicDefaultsGroup', null, _ShapeKind.label,
      style.floating, orig.floating);

  final relChanged = style.relationshipColor != orig.relationshipColor ||
      style.relationshipDash != orig.relationshipDash ||
      style.relationshipWidth != orig.relationshipWidth ||
      style.relationshipShape != orig.relationshipShape ||
      style.relationshipStart != orig.relationshipStart ||
      style.relationshipEnd != orig.relationshipEnd;
  if (relChanged) {
    final g = _ensureGroup(sg, 'RelationshipDefaultsGroup');
    if (style.relationshipColor != orig.relationshipColor) {
      _patchValue(g, 'DefaultColor', _relationshipDefaultsOrder, 'LineColor',
          _fmtColor(style.relationshipColor));
    }
    if (style.relationshipDash != orig.relationshipDash) {
      _patchValue(g, 'DefaultLineStyle', _relationshipDefaultsOrder,
          'LineDashStyle',
          style.relationshipDash == null ? null : urnForDash(style.relationshipDash!));
    }
    if (style.relationshipWidth != orig.relationshipWidth) {
      _patchValue(g, 'DefaultLineStyle', _relationshipDefaultsOrder, 'LineWidth',
          style.relationshipWidth == null
              ? null
              : formatMmFloat(style.relationshipWidth!));
    }
    if (style.relationshipShape != orig.relationshipShape) {
      _patchValue(g, 'DefaultRelationshipLineShape', _relationshipDefaultsOrder,
          'LineShape',
          style.relationshipShape == null
              ? null
              : urnForLineShape(style.relationshipShape!));
    }
    void arrow(int index, ArrowHead? a, ArrowHead? old) {
      if (a == old) return;
      final styles = apChildren(g, 'DefaultConnectionStyle').toList();
      XmlElement? el;
      for (var i = 0; i < styles.length; i++) {
        if ((styles[i].getAttribute('Index') ?? '$i') == '$index') el = styles[i];
      }
      if (el == null) {
        if (a == null) return;
        el = newAp('DefaultConnectionStyle', {'Index': '$index'});
        if (styles.isNotEmpty && index > 0) {
          g.children.insert(g.children.indexOf(styles.last) + 1, el);
        } else {
          insertOrdered(g, el, _relationshipDefaultsOrder);
        }
      }
      el.setAttribute('ConnectionShape', a == null ? null : urnForArrow(a));
    }

    arrow(0, style.relationshipStart, orig.relationshipStart);
    arrow(1, style.relationshipEnd, orig.relationshipEnd);
  }

  if (style.flowchart != orig.flowchart) {
    // Flussdiagramm/Konzept-Map wie die leeren Vorlagen der Referenz.
    final g = _ensureGroup(sg, 'RootTopicDefaultsGroup');
    _patchValue(g, 'DefaultSubTopicsShape', _topicDefaultsOrder,
        'SubTopicsAlignment',
        style.flowchart == true ? '${kUrn}Flow' : '${kUrn}Center');
  }

  final bndChanged = style.boundaryShape != orig.boundaryShape ||
      style.boundaryDash != orig.boundaryDash ||
      style.boundaryWidth != orig.boundaryWidth;
  if (bndChanged) {
    final g = _ensureGroup(sg, 'BoundaryDefaultsGroup');
    if (style.boundaryShape != orig.boundaryShape) {
      _patchValue(g, 'DefaultBoundaryShape', _boundaryDefaultsOrder,
          'BoundaryShape',
          style.boundaryShape == null
              ? null
              : urnForBoundaryShape(style.boundaryShape!));
    }
    if (style.boundaryDash != orig.boundaryDash) {
      _patchValue(g, 'DefaultLineStyle', _boundaryDefaultsOrder, 'LineDashStyle',
          style.boundaryDash == null ? null : urnForDash(style.boundaryDash!));
    }
    if (style.boundaryWidth != orig.boundaryWidth) {
      _patchValue(g, 'DefaultLineStyle', _boundaryDefaultsOrder, 'LineWidth',
          style.boundaryWidth == null
              ? null
              : formatMmFloat(style.boundaryWidth!));
    }
  }
}
