// Was FreeMind/Freeplane selbst darstellt: ein `node`-Element → Areole-Werte
// („nativ") und zurück. Reader und Writer nutzen dieselben Funktionen; der
// Writer liest nach dem Schreiben nativ zurück und legt nur die Abweichungen
// als unsichtbare Areole-Zusatzdaten ab (`freeplane_extras.dart`).

import 'package:xml/xml.dart';

import '../../model/mind_map.dart';
import '../codec/icon_mapping.dart';
import 'freeplane_html.dart';
import 'freeplane_icons.dart';
import 'freeplane_xml.dart';

/// Zweig-Link in derselben Map wie in Areole (`LinkTarget.topicUrl`).
String topicLinkUrl(String id) =>
    "#xpointer(/descendant-or-self::ap:Topic[@OId='$id'])";

final _topicLink =
    RegExp(r"^#xpointer\(/descendant-or-self::ap:Topic\[@OId='([^']+)'\]\)$");

/// Zweig-ID eines Areole-Links in dieselbe Map, sonst null.
String? topicIdOfLink(String url) => _topicLink.firstMatch(url)?.group(1);

/// Seite eines Hauptzweigs ohne genaue Lage: ± dieser Wert in mm.
const sideHintMm = 40.0;

/// Ein gelesener bzw. zu schreibender Zweig samt den Verbindungen, die von
/// ihm ausgehen, und seinen Umrandungen (in Freeplane hängen beide am Knoten).
class FpItem {
  FpItem(this.topic, {List<Relationship>? rels, List<Boundary>? bounds})
      : rels = rels ?? [],
        bounds = bounds ?? [];
  final Topic topic;
  final List<Relationship> rels;
  final List<Boundary> bounds;
}

/// Lage eines Knotens im Baum.
enum FpPlace { root, main, floating, deep }

/// Wörter, die Freeplane statt Text speichert (`LOCALIZED_TEXT`).
const _localized = {'new_mindmap': 'Neue Mindmap', 'new_node': 'Neuer Knoten'};

// ---------------------------------------------------------------- Lesen

/// Liest die nativen Werte von [e] (ohne Unterknoten).
FpItem readNative(XmlElement e, FpPlace place) {
  final t = Topic(id: e.getAttribute('ID') ?? '');
  // Text
  final nodeRc = kid(e, 'richcontent', attr: 'TYPE', value: 'NODE');
  final html = nodeRc == null ? null : htmlOf(nodeRc);
  if (e.getAttribute('TEXT') != null) {
    t.text = e.getAttribute('TEXT')!;
  } else if (html != null) {
    final r = htmlToRich(html);
    t
      ..text = r.text
      ..fontRanges = r.ranges;
  } else if (nodeRc != null) {
    t.text = plainOf(nodeRc);
  } else if (e.getAttribute('LOCALIZED_TEXT') != null) {
    final k = e.getAttribute('LOCALIZED_TEXT')!;
    t.text = _localized[k] ?? k;
  }
  // Schrift
  final font = kid(e, 'font');
  bool? flag(String n) => switch (font?.getAttribute(n)) {
        'true' => true,
        'false' => false,
        _ => null,
      };
  t.font = FontSpec(
    family: font?.getAttribute('NAME'),
    size: double.tryParse(font?.getAttribute('SIZE') ?? ''),
    bold: flag('BOLD'),
    italic: flag('ITALIC'),
    underline: flag('UNDERLINED'),
    strikethrough: flag('STRIKETHROUGH'),
    color: parseFpColor(e.getAttribute('COLOR')),
  );
  // Farben, Form, Linie
  final edge = kid(e, 'edge');
  t
    ..fillColor = parseFpColor(e.getAttribute('BACKGROUND_COLOR'))
    ..lineColor = parseFpColor(edge?.getAttribute('COLOR'))
    ..shape = shapeFromFp(e.getAttribute('STYLE'))
    ..branchLine = branchFromFp(edge?.getAttribute('STYLE'))
    ..width = parseFpLength(e.getAttribute('MAX_WIDTH'))
    ..layout = layoutFromFp(e.getAttribute('CHILD_NODES_LAYOUT'))
    ..collapsed = e.getAttribute('FOLDED') == 'true' && place != FpPlace.root;
  // Notiz, Link, Tags
  final note = kid(e, 'richcontent', attr: 'TYPE', value: 'NOTE');
  if (note != null) t.notesXhtml = richcontentToNote(note);
  final link = e.getAttribute('LINK');
  if (link != null && link.isNotEmpty) t.hyperlink = linkFromFp(link);
  final tags = e.getAttribute('TAGS');
  if (tags != null) {
    t.tags = [for (final s in tags.split('\n')) if (s.isNotEmpty) s];
  }
  // Symbole, Fortschritt, Priorität
  _readIcons(e, t);
  // Termin
  final rem = hook(e, 'plugins/TimeManagementReminder.xml');
  final at = int.tryParse(
      kid(rem ?? XmlElement(XmlName.qualified('x')), 'Parameters')?.getAttribute('REMINDUSERAT') ?? '');
  if (at != null) t.task.dueDate = DateTime.fromMillisecondsSinceEpoch(at);
  // Attribute → Eigenschaften
  t.properties = [for (final a in kids(e, 'attribute')) propertyFromFp(a)];
  // Lage
  _readPosition(e, t, place);
  // Verbindungen und Umrandung
  final item = FpItem(t);
  var i = 0;
  for (final a in kids(e, 'arrowlink')) {
    item.rels.add(relationshipFromFp(a, t.id, i++));
  }
  final cloud = kid(e, 'cloud');
  if (cloud != null) item.bounds.add(boundaryFromFp(cloud, t.id));
  return item;
}

void _readIcons(XmlElement e, Topic t) {
  final names = [for (final i in kids(e, 'icon')) i.getAttribute('BUILTIN') ?? ''];
  int? pct;
  final ext = kids(e, 'hook')
      .where((h) => h.getAttribute('NAME') == 'ExternalObject')
      .map((h) => extendedProgressOf(h.getAttribute('URI')))
      .whereType<int>()
      .firstOrNull;
  final rest = <String>[];
  for (final n in names) {
    final p = progressIcons.indexOf(n);
    if (p >= 0) {
      pct ??= p * 25;
      continue;
    }
    final prio = priorityOfIcon(n);
    if (prio != null && t.task.priority == null) {
      t.task.priority = prio;
      continue;
    }
    rest.add(n);
  }
  if (ext != null) pct = ext;
  // Bei 100 % setzt Freeplane zusätzlich einen Haken – er gehört zum
  // Fortschritt, nicht zu den Symbolen.
  if (pct == 100) rest.remove(doneIcon);
  t.task.percentage = pct;
  t.icons = [
    for (final n in rest)
      ?freeplaneIcons.toAreole(n),
  ];
}

void _readPosition(XmlElement e, Topic t, FpPlace place) {
  final free = hook(e, 'FreeNode') != null;
  final hgap = parseFpLength(e.getAttribute('HGAP_QUANTITY') ?? e.getAttribute('HGAP'));
  final vshift =
      parseFpLength(e.getAttribute('VSHIFT_QUANTITY') ?? e.getAttribute('VSHIFT'));
  final side = sideOf(e.getAttribute('POSITION'));
  if (place == FpPlace.floating) {
    t
      ..offsetX = hgap ?? 0
      ..offsetY = vshift ?? 0;
    return;
  }
  if (free) {
    final sign = side == false ? -1.0 : 1.0;
    t
      ..offsetPinned = true
      ..offsetX = hgap ?? sign * sideHintMm
      ..offsetY = vshift ?? 0;
    return;
  }
  if (place == FpPlace.main && side != null) {
    t
      ..offsetX = side ? sideHintMm : -sideHintMm
      ..offsetY = 0;
  }
}

/// `POSITION` → true = rechts, false = links, null = automatisch.
bool? sideOf(String? position) => switch (position) {
      'right' || 'bottom_or_right' => true,
      'left' || 'top_or_left' => false,
      _ => null,
    };

/// Ist der Knoten ein freier („schwebender") Knoten am Hauptthema?
bool isFloatingNode(XmlElement e) =>
    hook(e, 'FreeNode') != null &&
    (e.getAttribute('LOCALIZED_STYLE_REF') == 'defaultstyle.floating' ||
        e.getAttribute('STYLE_REF') == 'defaultstyle.floating');

Hyperlink linkFromFp(String link) {
  if (link.startsWith('#') && !link.startsWith('#xpointer')) {
    return Hyperlink(url: topicLinkUrl(link.substring(1)), absolute: false);
  }
  final hasScheme = RegExp(r'^[A-Za-z][A-Za-z0-9+.-]+:').hasMatch(link);
  final absPath = link.startsWith('/') || link.startsWith(r'\');
  return Hyperlink(url: link, absolute: hasScheme || absPath);
}

TopicShape shapeFromFp(String? s) => switch (s) {
      'fork' => TopicShape.line,
      'bubble' => TopicShape.roundedRectangle,
      'oval' => TopicShape.ellipse,
      'rectangle' => TopicShape.rectangle,
      'wide_hexagon' || 'narrow_hexagon' => TopicShape.hexagon,
      _ => TopicShape.inherit, // as_parent, combined, unbekannt
    };

/// Form → `STYLE`. [freemind] = nur Werte, die FreeMind 1.0 kennt (`fork`,
/// `bubble`; andere bringen FreeMind beim Zeichnen zum Absturz).
String? shapeToFp(TopicShape s, {bool freemind = false}) {
  if (freemind) {
    return switch (s) {
      TopicShape.inherit => null,
      TopicShape.line || TopicShape.none => 'fork',
      _ => 'bubble',
    };
  }
  return switch (s) {
    TopicShape.line || TopicShape.none => 'fork',
    TopicShape.roundedRectangle || TopicShape.capsule => 'bubble',
    TopicShape.ellipse => 'oval',
    TopicShape.rectangle => 'rectangle',
    TopicShape.hexagon || TopicShape.octagon => 'wide_hexagon',
    TopicShape.circle => 'oval',
    TopicShape.inherit => null,
    // Flussdiagramm-Formen kennt das Format nicht.
    _ => 'rectangle',
  };
}

BranchLineStyle? branchFromFp(String? s) => switch (s) {
      'linear' => BranchLineStyle.straight,
      'bezier' => BranchLineStyle.curve,
      'sharp_bezier' => BranchLineStyle.arc,
      'sharp_linear' => BranchLineStyle.angle,
      'horizontal' => BranchLineStyle.elbow,
      'hide_edge' => BranchLineStyle.none,
      _ => null,
    };

/// Linienart → `edge STYLE`. [freemind] = nur die vier Werte von FreeMind
/// 1.0 (`horizontal`/`hide_edge` lassen FreeMind beim Zeichnen abbrechen).
String? branchToFp(BranchLineStyle? s, {bool freemind = false}) {
  final v = switch (s) {
    BranchLineStyle.straight => 'linear',
    BranchLineStyle.curve => 'bezier',
    BranchLineStyle.arc => 'sharp_bezier',
    BranchLineStyle.angle => 'sharp_linear',
    BranchLineStyle.elbow ||
    BranchLineStyle.roundedElbow ||
    BranchLineStyle.shearedElbow =>
      'horizontal',
    BranchLineStyle.none => 'hide_edge',
    null => null,
  };
  if (freemind && (v == 'horizontal' || v == 'hide_edge')) return null;
  return v;
}

TopicLayout layoutFromFp(String? s) {
  if (s == null) return TopicLayout.inherit;
  final parts = s.split('_');
  if (parts.length < 3) return TopicLayout.inherit;
  final (orient, sides) = (parts[0], parts[1]);
  if (orient == 'TOPTOBOTTOM') {
    return switch (sides) {
      'BOTHSIDES' => TopicLayout.map,
      'RIGHT' => TopicLayout.right,
      'LEFT' => TopicLayout.left,
      _ => TopicLayout.inherit,
    };
  }
  if (orient == 'LEFTTORIGHT') {
    return switch (sides) {
      'BOTTOM' => TopicLayout.orgChartDown,
      'TOP' => TopicLayout.orgChartUp,
      _ => TopicLayout.inherit,
    };
  }
  return TopicLayout.inherit;
}

String? layoutToFp(TopicLayout l) => switch (l) {
      TopicLayout.map => 'TOPTOBOTTOM_BOTHSIDES_AUTO',
      TopicLayout.right || TopicLayout.treeRight => 'TOPTOBOTTOM_RIGHT_AUTO',
      TopicLayout.left || TopicLayout.treeLeft => 'TOPTOBOTTOM_LEFT_AUTO',
      TopicLayout.orgChartDown => 'LEFTTORIGHT_BOTTOM_AUTO',
      TopicLayout.orgChartUp => 'LEFTTORIGHT_TOP_AUTO',
      TopicLayout.timeline => 'LEFTTORIGHT_BOTHSIDES_CENTERED',
      TopicLayout.inherit => null,
    };

const _numberObject = 'org.freeplane.features.format.FormattedNumber';
const _dateObject = 'org.freeplane.features.format.FormattedDate';

CustomProperty propertyFromFp(XmlElement a) {
  final name = a.getAttribute('NAME') ?? '';
  final value = a.getAttribute('VALUE') ?? '';
  final obj = a.getAttribute('OBJECT');
  if (obj != null) {
    final parts = obj.split('|');
    if (parts.first == _numberObject && parts.length > 1) {
      return CustomProperty(name: name, value: parts[1], type: 'number');
    }
    if (parts.first == _dateObject && parts.length > 1) {
      final m = RegExp(r'^(\d{4}-\d\d-\d\d)(?:T(\d\d:\d\d)(:\d\d)?)?').firstMatch(parts[1]);
      if (m != null) {
        final time = m.group(2) == null ? '00:00:00' : '${m.group(2)}${m.group(3) ?? ':00'}';
        return CustomProperty(name: name, value: '${m.group(1)}T$time', type: 'date');
      }
    }
  }
  return CustomProperty(name: name, value: value);
}

/// Eigenschaft → `attribute`-Attribute (NAME, VALUE, OBJECT).
Map<String, String> propertyToFp(CustomProperty p) {
  final out = {'NAME': p.name, 'VALUE': p.value};
  if (p.type == 'number' || p.type == 'currency') {
    final v = double.tryParse(p.value.trim().replaceFirst(RegExp(r'\.$'), ''));
    if (v != null) out['OBJECT'] = '$_numberObject|${p.value}';
  } else if (p.type == 'date') {
    final d = DateTime.tryParse(p.value);
    if (d != null) {
      final o = d.timeZoneOffset;
      final sign = o.isNegative ? '-' : '+';
      final hh = o.inHours.abs().toString().padLeft(2, '0');
      final mm = (o.inMinutes.abs() % 60).toString().padLeft(2, '0');
      String two(int v) => v.toString().padLeft(2, '0');
      final day = '${d.year.toString().padLeft(4, '0')}-${two(d.month)}-${two(d.day)}';
      final time = '${two(d.hour)}:${two(d.minute)}';
      final kind = d.hour == 0 && d.minute == 0 && d.second == 0 ? 'date' : 'datetime';
      out['VALUE'] = kind == 'date' ? day : '$day $time';
      out['OBJECT'] = '$_dateObject|${day}T$time$sign$hh$mm|$kind';
    }
  }
  return out;
}

Relationship relationshipFromFp(XmlElement a, String fromId, int index) {
  ArrowHead? head(String? v) => switch (v?.toUpperCase()) {
        'DEFAULT' => ArrowHead.arrow,
        'NONE' => ArrowHead.none,
        _ => null,
      };
  MmPoint? incl(String? v) {
    if (v == null) return null;
    final parts = v.split(';').where((s) => s.trim().isNotEmpty).toList();
    if (parts.length < 2) return null;
    final x = parseFpLength(parts[0]), y = parseFpLength(parts[1]);
    return x == null || y == null ? null : MmPoint(_r(x), _r(y));
  }

  return Relationship(
    id: '$fromId~$index',
    fromId: fromId,
    toId: a.getAttribute('DESTINATION') ?? '',
    label: a.getAttribute('MIDDLE_LABEL') ?? '',
    color: parseFpColor(a.getAttribute('COLOR')),
    lineShape: switch (a.getAttribute('SHAPE')) {
      'CUBIC_CURVE' => RelationshipLineShape.bezier,
      'LINE' => RelationshipLineShape.straight,
      'LINEAR_PATH' => RelationshipLineShape.angled,
      'EDGE_LIKE' => RelationshipLineShape.curved,
      _ => null,
    },
    startArrow: head(a.getAttribute('STARTARROW')),
    endArrow: head(a.getAttribute('ENDARROW')),
    dash: switch (a.getAttribute('DASH')) {
      '' => LineDash.solid,
      '3 3' => LineDash.roundDot,
      '7 7' => LineDash.dash,
      '2 7' => LineDash.squareDot,
      '2 7 7 7' => LineDash.dashDot,
      _ => null,
    },
    lineWidth: double.tryParse(a.getAttribute('WIDTH') ?? ''),
    control1: incl(a.getAttribute('STARTINCLINATION')),
    control2: incl(a.getAttribute('ENDINCLINATION')),
  );
}

double _r(double v) => (v * 100).roundToDouble() / 100;

/// Areole-Verbindung → `arrowlink`-Attribute. [freemind] = Pfeile wie
/// FreeMind (`Default`/`None`), sonst wie Freeplane (`DEFAULT`/`NONE`).
Map<String, String?> relationshipToFp(Relationship r, String toFpId, {bool freemind = false}) {
  String? head(ArrowHead? h) => switch (h) {
        null => null,
        ArrowHead.none => freemind ? 'None' : 'NONE',
        _ => freemind ? 'Default' : 'DEFAULT',
      };
  // Ganze Pixel ohne Einheit wie FreeMind („368;0;"); FreeMind bricht bei
  // „28 pt" mit NumberFormatException ab, Freeplane liest beides.
  String? incl(MmPoint? p) =>
      p == null ? null : '${(p.x * 96 / 25.4).round()};${(p.y * 96 / 25.4).round()};';
  return {
    'DESTINATION': toFpId,
    'MIDDLE_LABEL': r.label.isEmpty ? null : r.label,
    'COLOR': r.color == null ? null : fpOpaque(r.color!),
    'SHAPE': switch (r.lineShape) {
      RelationshipLineShape.bezier => 'CUBIC_CURVE',
      RelationshipLineShape.straight => 'LINE',
      RelationshipLineShape.angled || RelationshipLineShape.rightAngle => 'LINEAR_PATH',
      RelationshipLineShape.curved => 'EDGE_LIKE',
      null => null,
    },
    'STARTARROW': head(r.startArrow),
    'ENDARROW': head(r.endArrow),
    'DASH': switch (r.dash) {
      null => null,
      LineDash.solid => '',
      LineDash.roundDot => '3 3',
      LineDash.squareDot => '2 7',
      LineDash.dash || LineDash.longDash => '7 7',
      LineDash.dashDot || LineDash.longDashDot || LineDash.longDashDotDot => '2 7 7 7',
    },
    'WIDTH': r.lineWidth == null ? null : '${r.lineWidth!.round().clamp(1, 99)}',
    'STARTINCLINATION': incl(r.control1),
    'ENDINCLINATION': incl(r.control2),
  };
}

Boundary boundaryFromFp(XmlElement c, String topicId) => Boundary(
      topicId: topicId,
      fillColor: parseFpColor(c.getAttribute('COLOR')),
      shape: switch (c.getAttribute('SHAPE')) {
        'ARC' => BoundaryShape.scallops,
        'STAR' => BoundaryShape.zigzag,
        'RECT' => BoundaryShape.rectangle,
        'ROUND_RECT' => BoundaryShape.curvedRectangle,
        _ => null,
      },
    );

Map<String, String?> boundaryToFp(Boundary b) => {
      'COLOR': b.fillColor == null ? null : fpOpaque(b.fillColor!),
      'SHAPE': switch (b.shape) {
        null => null,
        BoundaryShape.scallops || BoundaryShape.waves || BoundaryShape.curvedLine => 'ARC',
        BoundaryShape.zigzag => 'STAR',
        BoundaryShape.rectangle || BoundaryShape.lines => 'RECT',
        _ => 'ROUND_RECT',
      },
    };

/// Symbole in Freeplane-Reihenfolge: Fortschritt (+ Haken bei 100 %),
/// Priorität, dann die Areole-Symbole. Liefert außerdem das Zehntel für den
/// erweiterten Fortschritt (null = keiner nötig).
(List<String>, int?) iconsToFp(Topic t, {required bool extendedAllowed}) {
  final out = <String>[];
  int? tenth;
  final pct = t.task.percentage;
  if (pct != null) {
    final p = pct.clamp(0, 100);
    if (p % 25 == 0) {
      out.add(progressIcons[p ~/ 25]);
    } else {
      final te = (p / 10).round();
      out.add(progressIconForTenth(te));
      if (extendedAllowed) tenth = te;
    }
    if (out.first == '100%') out.add(doneIcon);
  }
  final prio = t.task.priority;
  if (prio != null && prio >= 1 && prio <= 9) out.add('full-$prio');
  for (final i in t.icons) {
    final f = freeplaneIcons.toForeign(i);
    if (f != null) out.add(f);
  }
  return (out, tenth);
}

/// Areole-Symbole, die Freeplane nicht kennt (für die Verlustliste).
int unmappedIcons(MindMap map) => freeplaneIcons.unmappedCount(map);

/// Name eines Areole-Symbols (für Fehlermeldungen/Tests).
String iconName(String urn) => areoleIconName(urn);
