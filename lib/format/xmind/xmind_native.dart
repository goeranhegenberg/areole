// Was XMind selbst darstellt: ein Topic-Objekt aus `content.json` ↔
// Areole-Werte („nativ"). Reader und Writer nutzen dieselben Funktionen; der
// Writer liest nach dem Schreiben nativ zurück und legt nur die Abweichungen
// als unsichtbare Areole-Zusatzdaten ab (`xmind_extras.dart`).
//
// Grundsatz beim Schreiben: Felder, deren Wert gleich dem aus der Quelle
// gelesenen ist, bleiben in der Quelle unangetastet – unverändert gespeichert
// ergibt dieselbe Datei.

import '../../model/mind_map.dart';
import 'xmind_html.dart';
import 'xmind_icons.dart';
import 'xmind_json.dart';

// ---------------------------------------------------------------- Medien

/// Zuordnung Medien-ID ↔ Pfad im ZIP (`resources/<datei>`), für Lesen und
/// Schreiben gemeinsam.
class XmindMedia {
  final Map<String, String> pathById = {};
  final Map<String, String> idByPath = {};

  void register(String id, String path) {
    pathById[id] = path;
    idByPath[path] = id;
  }

  /// Medien-ID zu einem Verweis `xap:resources/x.png` (auch XMind 8:
  /// `xap:attachments/…`), null = unbekannt.
  String? idOf(String xap) {
    if (!xap.startsWith(xapPrefix)) return null;
    final path = Uri.decodeFull(xap.substring(xapPrefix.length));
    return idByPath[path];
  }

  /// Verweis `xap:resources/…` zu einer Medien-ID.
  String xapOf(String id) => '$xapPrefix${pathById[id] ?? 'resources/$id'}';

  /// Dateiname (ohne Ordner) eines Mediums.
  String fileNameOf(String id) => (pathById[id] ?? id).split('/').last;
}

// ---------------------------------------------------------------- Tabellen

const _shapes = <(TopicShape, String)>[
  (TopicShape.rectangle, 'org.xmind.topicShape.rect'),
  (TopicShape.roundedRectangle, 'org.xmind.topicShape.roundedRect'),
  (TopicShape.line, 'org.xmind.topicShape.underline'),
  (TopicShape.ellipse, 'org.xmind.topicShape.ellipse'),
  (TopicShape.capsule, 'org.xmind.topicShape.ellipserect'),
  (TopicShape.hexagon, 'org.xmind.topicShape.hexagon'),
  (TopicShape.none, 'org.xmind.topicShape.noBorder'),
  // Nur lesen (ähnliche Formen):
  (TopicShape.rectangle, 'org.xmind.topicShape.handDrawnRect'),
  (TopicShape.roundedRectangle, 'org.xmind.topicShape.handDrawnRoundedRect'),
  (TopicShape.ellipse, 'org.xmind.topicShape.handDrawnEllipse'),
  (TopicShape.ellipse, 'org.xmind.topicShape.circle'),
  (TopicShape.line, 'org.xmind.topicShape.handDrawnUnderline'),
  (TopicShape.line, 'org.xmind.topicShape.doubleunderline'),
  (TopicShape.hexagon, 'org.xmind.topicShape.roundedhexagon'),
  (TopicShape.capsule, 'org.xmind.topicShape.ellipticrectangle'),
];

const _branchLines = <(BranchLineStyle, String)>[
  (BranchLineStyle.none, 'org.xmind.branchConnection.none'),
  (BranchLineStyle.straight, 'org.xmind.branchConnection.straight'),
  (BranchLineStyle.curve, 'org.xmind.branchConnection.curve'),
  (BranchLineStyle.elbow, 'org.xmind.branchConnection.elbow'),
  (BranchLineStyle.roundedElbow, 'org.xmind.branchConnection.roundedElbow'),
  (BranchLineStyle.arc, 'org.xmind.branchConnection.bight'),
  (BranchLineStyle.angle, 'org.xmind.branchConnection.fold'),
  (BranchLineStyle.shearedElbow, 'org.xmind.branchConnection.roundedfold'),
  (BranchLineStyle.curve, 'org.xmind.branchConnection.arrowedCurve'),
];

const _layouts = <(TopicLayout, String)>[
  (TopicLayout.map, 'org.xmind.ui.map.clockwise'),
  (TopicLayout.right, 'org.xmind.ui.logic.right'),
  (TopicLayout.left, 'org.xmind.ui.logic.left'),
  (TopicLayout.treeRight, 'org.xmind.ui.tree.right'),
  (TopicLayout.treeLeft, 'org.xmind.ui.tree.left'),
  (TopicLayout.orgChartDown, 'org.xmind.ui.org-chart.down'),
  (TopicLayout.orgChartUp, 'org.xmind.ui.org-chart.up'),
  (TopicLayout.timeline, 'org.xmind.ui.timeline.horizontal'),
  (TopicLayout.map, 'org.xmind.ui.map.unbalanced'),
  (TopicLayout.map, 'org.xmind.ui.map.anticlockwise'),
  (TopicLayout.map, 'org.xmind.ui.map'),
  (TopicLayout.timeline, 'org.xmind.ui.timeline.vertical'),
];

const _boundaryShapes = <(BoundaryShape, String)>[
  (BoundaryShape.curvedRectangle, 'org.xmind.boundaryShape.roundedRect'),
  (BoundaryShape.rectangle, 'org.xmind.boundaryShape.rect'),
  (BoundaryShape.scallops, 'org.xmind.boundaryShape.scallops'),
  (BoundaryShape.waves, 'org.xmind.boundaryShape.waves'),
  (BoundaryShape.zigzag, 'org.xmind.boundaryShape.polygon'),
  (BoundaryShape.curvedLine, 'org.xmind.boundaryShape.roundedPolygon'),
];

const _relShapes = <(RelationshipLineShape, String)>[
  (RelationshipLineShape.bezier, 'org.xmind.relationshipShape.curved'),
  (RelationshipLineShape.straight, 'org.xmind.relationshipShape.straight'),
  (RelationshipLineShape.angled, 'org.xmind.relationshipShape.angled'),
  (RelationshipLineShape.rightAngle, 'org.xmind.relationshipShape.zigzag'),
  (RelationshipLineShape.curved, 'org.xmind.relationshipShape.quad'),
];

const _arrows = <(ArrowHead, String)>[
  (ArrowHead.none, 'org.xmind.arrowShape.none'),
  (ArrowHead.arrow, 'org.xmind.arrowShape.triangle'),
  (ArrowHead.stealth, 'org.xmind.arrowShape.spearhead'),
  (ArrowHead.openArrow, 'org.xmind.arrowShape.normal'),
  (ArrowHead.diamond, 'org.xmind.arrowShape.diamond'),
  (ArrowHead.oval, 'org.xmind.arrowShape.dot'),
];

const _dashes = <(LineDash, String)>[
  (LineDash.solid, 'solid'),
  (LineDash.dash, 'dash'),
  (LineDash.roundDot, 'dot'),
  (LineDash.dashDot, 'dash-dot'),
  (LineDash.solid, 'handdrawn-solid'),
  (LineDash.dash, 'handdrawn-dash'),
  (LineDash.squareDot, 'dot'),
  (LineDash.longDash, 'dash'),
  (LineDash.longDashDot, 'dash-dot'),
  (LineDash.longDashDotDot, 'dash-dot'),
];

T? _toModel<T>(List<(T, String)> table, Object? v) {
  if (v is! String) return null;
  for (final (m, x) in table) {
    if (x == v) return m;
  }
  return null;
}

String? _toXmind<T>(List<(T, String)> table, T? v) {
  if (v == null) return null;
  for (final (m, x) in table) {
    if (m == v) return x;
  }
  return null;
}

TopicLayout layoutOfStructure(Object? v) =>
    _toModel(_layouts, v) ?? TopicLayout.inherit;
String? structureOfLayout(TopicLayout l) => _toXmind(_layouts, l);
TopicShape? shapeOfClass(Object? v) => _toModel(_shapes, v);
String? classOfShape(TopicShape s) => _toXmind(_shapes, s);
BranchLineStyle? branchLineOfClass(Object? v) => _toModel(_branchLines, v);
String? classOfBranchLine(BranchLineStyle? s) => _toXmind(_branchLines, s);

// ---------------------------------------------------------------- Links

/// Zweig-Link in Areole (wie `LinkTarget.topicUrl`).
String topicLinkUrl(String id) =>
    "#xpointer(/descendant-or-self::ap:Topic[@OId='$id'])";

final _topicLink =
    RegExp(r"^#xpointer\(/descendant-or-self::ap:Topic\[@OId='([^']+)'\]\)$");

/// `href` zu einem Areole-Link.
String hrefOfLink(Hyperlink l) {
  final m = _topicLink.firstMatch(l.url);
  if (m != null) return 'xmind:#${m.group(1)}';
  final u = l.url;
  if (l.absolute && RegExp(r'^[A-Za-z]:[\\/]').hasMatch(u)) {
    return 'file:///${u.replaceAll(r'\', '/')}';
  }
  if (l.absolute && u.startsWith(r'\\')) {
    return 'file:${u.replaceAll(r'\', '/')}';
  }
  return u;
}

/// Areole-Link zu einem `href` (kein `xap:`).
Hyperlink linkOfHref(String href) {
  if (href.startsWith('xmind:#')) {
    return Hyperlink(url: topicLinkUrl(href.substring(7)), absolute: false);
  }
  final drive = RegExp(r'^file:///([A-Za-z]:/.*)$').firstMatch(href);
  if (drive != null) {
    return Hyperlink(url: drive.group(1)!.replaceAll('/', r'\'), absolute: true);
  }
  if (href.startsWith('file://') && !href.startsWith('file:///')) {
    return Hyperlink(url: href.substring(5).replaceAll('/', r'\'), absolute: true);
  }
  final hasScheme = RegExp(r'^[A-Za-z][A-Za-z0-9+.-]*:').hasMatch(href);
  return Hyperlink(url: href, absolute: hasScheme);
}

// ---------------------------------------------------------------- Stil

Map<String, Object?> _props(Map<String, Object?> j) =>
    jObj(jObj(j['style'])?['properties']) ?? const {};

FontSpec fontOfProps(Map<String, Object?> p) {
  bool? weight(Object? v) {
    final s = jStr(v);
    if (s == null || s == 'inherited') return null;
    if (s == 'bold' || s == 'bolder') return true;
    if (s == 'normal' || s == 'lighter') return false;
    final n = int.tryParse(s);
    return n == null ? null : n >= 600;
  }

  final deco = jStr(p['fo:text-decoration']);
  final style = jStr(p['fo:font-style']);
  final family = jStr(p['fo:font-family']);
  return FontSpec(
    family: family == null || family == 'inherited'
        ? null
        : family.split(',').first.trim().replaceAll(RegExp(r'''^['"]|['"]$'''), ''),
    size: xmindPt(p['fo:font-size']),
    bold: weight(p['fo:font-weight']),
    italic: style == null || style == 'inherited' ? null : style == 'italic',
    underline: deco == null || deco == 'inherited' ? null : deco.contains('underline'),
    strikethrough:
        deco == null || deco == 'inherited' ? null : deco.contains('line-through'),
    color: xmindColor(p['fo:color']),
  );
}

void _fontToProps(FontSpec f, Map<String, Object?> p) {
  void put(String k, Object? v) => v == null ? p.remove(k) : p[k] = v;
  put('fo:font-family', f.family);
  put('fo:font-size', f.size == null ? null : ptText(f.size!));
  put('fo:font-weight', f.bold == null ? null : (f.bold! ? 'bold' : 'normal'));
  put('fo:font-style', f.italic == null ? null : (f.italic! ? 'italic' : 'normal'));
  if (f.underline == null && f.strikethrough == null) {
    p.remove('fo:text-decoration');
  } else {
    final parts = [
      if (f.underline == true) 'underline',
      if (f.strikethrough == true) 'line-through',
    ];
    p['fo:text-decoration'] = parts.isEmpty ? 'none' : parts.join(' ');
  }
  put('fo:color', f.color == null ? null : xmindColorText(f.color!));
}

String _fontKey(FontSpec f) => [
      f.family, f.size, f.bold, f.italic, f.underline, f.strikethrough, f.color, //
    ].join('|');

// ---------------------------------------------------------------- Lesen

/// Liest die Felder eines Topic-Objekts, die XMind selbst trägt (ohne
/// Unterzweige, ohne Areole-Zusatzdaten). [floating]: freier Zweig (dann gilt
/// `position` als Lage).
Topic readNativeTopic(Map<String, Object?> j, XmindMedia media,
    {bool floating = false}) {
  final title = jStr(j['title']);
  final t = Topic(id: jStr(j['id']) ?? newXmindId(), text: title ?? '');

  // Notiz.
  final notes = jObj(j['notes']);
  if (notes != null) {
    final real = jStr(jObj(notes['realHTML'])?['content']);
    final zen = jObj(notes['html'])?['content'];
    final plain = jStr(jObj(notes['plain'])?['content']);
    String? x;
    if (real != null && real.trim().isNotEmpty) {
      x = xhtmlFromXmindHtml(real);
    } else if (zen != null) {
      x = xhtmlFromZenParagraphs(zen);
    }
    if (x == null && plain != null && plain.trim().isNotEmpty) {
      x = xhtmlFromXmindPlain(plain);
    }
    t.notesXhtml = x;
  }

  // Link bzw. Anhang.
  final href = jStr(j['href']);
  if (href != null && href.isNotEmpty) {
    if (href.startsWith(xapPrefix)) {
      final id = media.idOf(href);
      if (id != null) {
        t.attachments = [
          Attachment(
              name: (title ?? '').isNotEmpty ? title! : media.fileNameOf(id),
              binId: id),
        ];
      }
    } else {
      t.hyperlink = linkOfHref(href);
    }
  }

  // Bild.
  final img = jObj(j['image']);
  final src = jStr(img?['src']);
  if (img != null && src != null) {
    final id = media.idOf(src);
    if (id != null) {
      final w = jNum(img['width']), h = jNum(img['height']);
      t.image = TopicImage(
        binId: id,
        width: w == null ? null : pxToMm(w),
        height: h == null ? null : pxToMm(h),
      );
      t.imagePosition = switch (jStr(img['align'])) {
        'left' => ImagePosition.left,
        'right' => ImagePosition.right,
        'top' => ImagePosition.above,
        'bottom' => ImagePosition.below,
        _ => null,
      };
    }
  }

  // Marker.
  for (final m in jObjs(j['markers'])) {
    final id = jStr(m['markerId']);
    if (id == null) continue;
    final prio = priorityOfMarker(id);
    final prog = progressOfMarker(id);
    final icon = xmindIcons.toAreole(id);
    if (prio != null) {
      t.task.priority ??= prio;
    } else if (prog != null) {
      t.task.percentage ??= prog;
    } else if (icon != null && !t.icons.contains(icon)) {
      t.icons.add(icon);
    }
  }

  // Aufgabe (XMind ab 2023: Kontrollkästchen bzw. Fortschritt).
  final task = taskExtension(j);
  if (task != null && t.task.percentage == null) {
    final progress = jNum(task['progress']);
    final status = jStr(task['status']);
    if (progress != null) {
      t.task.percentage = (progress * 100).round().clamp(0, 100);
    } else if (status != null) {
      t.task.percentage = status == 'done' ? 100 : 0;
    }
  }

  t.tags = [for (final l in (j['labels'] is List ? j['labels'] as List : const [])) if (l is String) l];

  // Stil.
  final p = _props(j);
  t
    ..fillColor = xmindColor(p['svg:fill'])
    ..lineColor = xmindColor(p['line-color'])
    ..shape = shapeOfClass(p['shape-class']) ?? TopicShape.inherit
    ..branchLine = branchLineOfClass(p['line-class'])
    ..font = fontOfProps(p)
    ..layout = layoutOfStructure(j['structureClass'])
    ..collapsed = j['branch'] == 'folded';

  if (floating) {
    final pos = jObj(j['position']);
    final x = jNum(pos?['x']), y = jNum(pos?['y']);
    if (x != null && y != null) {
      t
        ..offsetX = pxToMm(x)
        ..offsetY = pxToMm(y);
    }
  }
  return t;
}

/// Inhalt der Aufgaben-Erweiterung `org.xmind.ui.task`, null = keine.
Map<String, Object?>? taskExtension(Map<String, Object?> j) {
  for (final e in jObjs(j['extensions'])) {
    if (e['provider'] == 'org.xmind.ui.task') return jObj(e['content']) ?? {};
  }
  return null;
}

bool _hasTaskMarker(Map<String, Object?> j) => jObjs(j['markers'])
    .any((m) => progressOfMarker(jStr(m['markerId']) ?? '') != null);

// ---------------------------------------------------------------- Schreiben

/// Schreibt die nativen Felder von [t] in eine Kopie von [src] (null = neues
/// Topic). Unterzweige, Umrandungen und Zusatzdaten setzt der Aufrufer.
Map<String, Object?> writeNativeTopic(
    Topic t, Map<String, Object?>? src, XmindMedia media,
    {bool floating = false, Map<String, Object?>? fallbackPosition}) {
  final base = src == null ? null : readNativeTopic(src, media, floating: floating);
  final out = jCopy(src)..['id'] = t.id;

  // Titel.
  if (base == null || base.text != t.text) {
    out
      ..['title'] = t.text
      ..remove('titleUnedited')
      ..remove('attributedTitle');
  }

  // Notiz.
  if (base == null ? t.notesXhtml != null : base.notesXhtml != t.notesXhtml) {
    final n = t.notesXhtml;
    if (n == null) {
      out.remove('notes');
    } else {
      out['notes'] = {
        'plain': {'content': xmindPlainFromXhtml(n)},
        'realHTML': {'content': xmindHtmlFromXhtml(n)},
      };
    }
  }

  // Link bzw. erster Anhang (XMind kennt nur ein `href`).
  String? hrefOf(Topic x) => x.hyperlink != null
      ? hrefOfLink(x.hyperlink!)
      : x.attachments.isNotEmpty
          ? media.xapOf(x.attachments.first.binId)
          : null;
  final href = hrefOf(t);
  if (base == null || hrefOf(base) != href) {
    if (href == null) {
      out.remove('href');
    } else {
      out['href'] = href;
    }
    out.remove('attributedTitle');
  }

  // Bild.
  String imageKey(Topic x) => x.image == null
      ? ''
      : '${x.image!.binId}|${x.image!.width}|${x.image!.height}|${x.imagePosition}';
  if (base == null || imageKey(base) != imageKey(t)) {
    final img = t.image;
    if (img == null) {
      out.remove('image');
    } else {
      final old = jObj(src?['image']);
      final keep = old != null && base?.image?.binId == img.binId;
      final m = keep ? jCopy(old) : <String, Object?>{};
      m['src'] = media.xapOf(img.binId);
      void size(String k, double? mm) =>
          mm == null ? m.remove(k) : m[k] = jsonNum(mmToPx(mm));
      size('width', img.width);
      size('height', img.height);
      final align = switch (t.imagePosition) {
        ImagePosition.left => 'left',
        ImagePosition.right => 'right',
        ImagePosition.above => 'top',
        ImagePosition.below => 'bottom',
        null => null,
      };
      if (align == null) {
        m.remove('align');
      } else {
        m['align'] = align;
      }
      out['image'] = m;
    }
  }

  // Marker, Priorität, Fortschritt.
  final viaStatus = src != null && taskExtension(src) != null && !_hasTaskMarker(src);
  String markerKey(Topic x) =>
      '${x.task.priority}|${x.task.percentage}|${x.icons.join(',')}';
  if (base == null || markerKey(base) != markerKey(t)) {
    final old = jObjs(src?['markers']);
    final oldIds = [for (final m in old) jStr(m['markerId']) ?? ''];
    String reuse(String areoleUrn, String fallback) {
      for (final id in oldIds) {
        if (xmindIcons.toAreole(id) == areoleUrn) return id;
      }
      return fallback;
    }

    final ids = <String>[];
    final p = t.task.priority;
    if (p != null && p >= 1 && p <= 9) ids.add('priority-$p');
    final pct = t.task.percentage;
    final statusFits = viaStatus && (pct == 0 || pct == 100 || pct == null);
    if (pct != null && !statusFits) ids.add(markerForProgress(pct));
    for (final icon in t.icons) {
      final x = xmindIcons.toForeign(icon);
      if (x != null) {
        final id = reuse(icon, x);
        if (!ids.contains(id)) ids.add(id);
      }
    }
    final markers = <Map<String, Object?>>[];
    for (final id in ids) {
      final i = oldIds.indexOf(id);
      markers.add(i >= 0 ? old[i] : {'markerId': id});
    }
    // Marker, die Areole nicht kennt, bleiben erhalten.
    for (var i = 0; i < old.length; i++) {
      if (!isMappedMarker(oldIds[i])) markers.add(old[i]);
    }
    if (markers.isEmpty) {
      out.remove('markers');
    } else {
      out['markers'] = markers;
    }
    // Kontrollkästchen der Aufgabe nachführen.
    if (viaStatus && base?.task.percentage != pct) {
      final exts = [for (final e in jObjs(out['extensions'])) jCopy(e)];
      for (final e in exts) {
        if (e['provider'] != 'org.xmind.ui.task') continue;
        final c = jCopy(jObj(e['content']));
        if (pct == null) {
          c.remove('status');
          c.remove('progress');
        } else if (statusFits) {
          c['status'] = pct == 100 ? 'done' : 'todo';
          c.remove('progress');
        }
        e['content'] = c;
      }
      exts.removeWhere((e) =>
          e['provider'] == 'org.xmind.ui.task' && (jObj(e['content']) ?? {}).isEmpty);
      if (exts.isEmpty) {
        out.remove('extensions');
      } else {
        out['extensions'] = exts;
      }
    }
  }

  // Labels.
  if (base == null ? t.tags.isNotEmpty : base.tags.join('\u0000') != t.tags.join('\u0000')) {
    if (t.tags.isEmpty) {
      out.remove('labels');
    } else {
      out['labels'] = List<String>.of(t.tags);
    }
  }

  // Stil (Farben, Form, Linie, Schrift).
  final changes = <String, Object?>{};
  void style(String key, Object? now, Object? before, Object? value) {
    if (base != null && now == before) return;
    changes[key] = value;
  }

  style('svg:fill', t.fillColor, base?.fillColor,
      t.fillColor == null ? null : xmindColorText(t.fillColor!));
  style('line-color', t.lineColor, base?.lineColor,
      t.lineColor == null ? null : xmindColorText(t.lineColor!));
  style('shape-class', t.shape, base?.shape,
      t.shape == TopicShape.inherit ? null : classOfShape(t.shape));
  style('line-class', t.branchLine, base?.branchLine, classOfBranchLine(t.branchLine));
  final fontChanged = base == null
      ? _fontKey(t.font) != _fontKey(FontSpec())
      : _fontKey(base.font) != _fontKey(t.font);
  if (changes.isNotEmpty || fontChanged) {
    final st = jCopy(jObj(out['style']));
    final props = jCopy(jObj(st['properties']));
    for (final e in changes.entries) {
      if (e.value == null) {
        props.remove(e.key);
      } else {
        props[e.key] = e.value;
      }
    }
    if (fontChanged) _fontToProps(t.font, props);
    if (props.isEmpty && st.length <= 2) {
      out.remove('style');
    } else {
      st
        ..['id'] = st['id'] ?? newXmindId()
        ..['properties'] = props;
      out['style'] = st;
    }
  }

  // Anordnung, eingeklappt.
  if (base == null ? t.layout != TopicLayout.inherit : base.layout != t.layout) {
    final s = structureOfLayout(t.layout);
    if (s == null) {
      out.remove('structureClass');
    } else {
      out['structureClass'] = s;
    }
  }
  if (base == null ? t.collapsed : base.collapsed != t.collapsed) {
    if (t.collapsed) {
      out['branch'] = 'folded';
    } else {
      out.remove('branch');
    }
  }

  // Lage freier Zweige.
  if (floating &&
      (base == null || base.offsetX != t.offsetX || base.offsetY != t.offsetY)) {
    if (t.offsetX != null || t.offsetY != null) {
      out['position'] = {
        'x': jsonNum(mmToPx(t.offsetX ?? 0)),
        'y': jsonNum(mmToPx(t.offsetY ?? 0)),
      };
    } else {
      // XMind braucht eine Lage; Areole merkt sich „automatisch" in den
      // Zusatzdaten.
      out['position'] = fallbackPosition ?? const {'x': 0, 'y': 300};
    }
  }
  return out;
}

// ---------------------------------------------------------------- Umrandungen
//
// XMind legt Umrandungen am Topic ab, das sie trägt: `range: "master"` = das
// Topic selbst samt Unterzweigen (Hauptthema, freie Zweige, XMind 8), sonst am
// Elternthema mit `range: "(i,j)"` über die Unterzweige i bis j. So legt
// XMind 27 eine Umrandung um einen einzelnen Zweig an: `(i,i)` am Eltern.
// Areole umrandet immer genau einen Zweig: „master" und `(i,i)` passen, echte
// Bereiche (i < j) bleiben roh in der Quelle.

/// Umrandungen in `boundaries` von [j]: `master` (Index null) bzw. einzelner
/// Unterzweig `(i,i)`. Bereiche über mehrere Zweige fehlen.
List<(int?, Map<String, Object?>)> boundaryEntries(Map<String, Object?> j) {
  final out = <(int?, Map<String, Object?>)>[];
  for (final b in jObjs(j['boundaries'])) {
    if (b['range'] == 'master') {
      out.add((null, b));
      continue;
    }
    final i = singleRangeIndex(b['range']);
    if (i != null) out.add((i, b));
  }
  return out;
}

/// `(3,3)` → 3, sonst null.
int? singleRangeIndex(Object? range) {
  final m = RegExp(r'^\s*\(\s*(\d+)\s*,\s*(\d+)\s*\)\s*$').firstMatch('$range');
  if (m == null || m.group(1) != m.group(2)) return null;
  return int.parse(m.group(1)!);
}

/// Bereich über mehrere Zweige (`(0,2)`) – Areole stellt ihn nicht dar.
bool isPartialRange(Object? range) =>
    range != 'master' && singleRangeIndex(range) == null;

Boundary boundaryOfJson(Map<String, Object?> b, String topicId) {
  final p = _props(b);
  return Boundary(
    topicId: topicId,
    fillColor: xmindColor(p['svg:fill']),
    lineColor: xmindColor(p['line-color']),
    shape: _toModel(_boundaryShapes, p['shape-class']),
    dash: _toModel(_dashes, p['line-pattern']),
    lineWidth: xmindPt(p['line-width']),
    source: ForeignSource(xmindFormatId, b),
  );
}

String _boundaryKey(Boundary b) =>
    [b.fillColor, b.lineColor, b.shape, b.dash, b.lineWidth].join('|');

/// Rohdaten einer gelesenen Umrandung, null = neu in Areole.
Map<String, Object?>? boundarySource(Boundary b) {
  final s = b.source;
  return s is ForeignSource && s.formatId == xmindFormatId ? jObj(s.raw) : null;
}

/// Umrandung [b] als XMind-Objekt mit Bereich [range].
Map<String, Object?> writeNativeBoundary(Boundary b, String range) {
  final raw = boundarySource(b);
  if (raw != null &&
      raw['range'] == range &&
      _boundaryKey(boundaryOfJson(raw, b.topicId)) == _boundaryKey(b)) {
    return raw;
  }
  final m = jCopy(raw)
    ..['id'] = jStr(raw?['id']) ?? newXmindId()
    ..['range'] = range;
  final st = jCopy(jObj(m['style']));
  final props = jCopy(jObj(st['properties']));
  void put(String k, Object? v) => v == null ? props.remove(k) : props[k] = v;
  // XMind legt die Deckkraft der Umrandung selbst fest; die genaue Farbe
  // samt Transparenz merken sich die Zusatzdaten.
  put('svg:fill',
      b.fillColor == null ? null : xmindColorText(b.fillColor! | 0xff000000));
  put('line-color', b.lineColor == null ? null : xmindColorText(b.lineColor!));
  put('shape-class', _toXmind(_boundaryShapes, b.shape));
  put('line-pattern', _toXmind(_dashes, b.dash));
  put('line-width', b.lineWidth == null ? null : ptText(b.lineWidth!));
  if (props.isEmpty) {
    m.remove('style');
  } else {
    m['style'] = st
      ..['id'] = st['id'] ?? newXmindId()
      ..['properties'] = props;
  }
  return m;
}

// ---------------------------------------------------------------- Verbindungen

Relationship readNativeRelationship(Map<String, Object?> r) {
  final p = _props(r);
  MmPoint? point(Object? v) {
    final m = jObj(v);
    final x = jNum(m?['x']), y = jNum(m?['y']);
    return x == null || y == null ? null : MmPoint(pxToMm(x), pxToMm(y));
  }

  final cp = jObj(r['controlPoints']);
  final c1 = point(cp?['0']), c2 = point(cp?['1']);
  return Relationship(
    id: jStr(r['id']) ?? newXmindId(),
    fromId: jStr(r['end1Id']) ?? '',
    toId: jStr(r['end2Id']) ?? '',
    label: jStr(r['title']) ?? '',
    color: xmindColor(p['line-color']),
    lineShape: _toModel(_relShapes, p['shape-class']),
    startArrow: _toModel(_arrows, p['arrow-begin-class']),
    endArrow: _toModel(_arrows, p['arrow-end-class']),
    dash: _toModel(_dashes, p['line-pattern']),
    lineWidth: xmindPt(p['line-width']),
    control1: c1,
    control2: c2,
    autoRoute: c1 != null && c2 != null ? false : null,
    source: ForeignSource(xmindFormatId, r),
  );
}

String _relKey(Relationship r) => [
      r.fromId, r.toId, r.label, r.color, r.lineShape, r.startArrow, //
      r.endArrow, r.dash, r.lineWidth, r.control1, r.control2, r.autoRoute,
    ].join('|');

Map<String, Object?> writeNativeRelationship(Relationship r) {
  final raw = r.source is ForeignSource &&
          (r.source! as ForeignSource).formatId == xmindFormatId
      ? jObj((r.source! as ForeignSource).raw)
      : null;
  final base = raw == null ? null : readNativeRelationship(raw);
  if (raw != null && base != null && _relKey(base) == _relKey(r)) return raw;
  final m = jCopy(raw)
    ..['id'] = r.id
    ..['end1Id'] = r.fromId
    ..['end2Id'] = r.toId;
  if (r.label.isEmpty) {
    m.remove('title');
  } else {
    m['title'] = r.label;
  }
  if (r.control1 != null && r.control2 != null && r.autoRoute != true) {
    Map<String, Object?> pt(MmPoint p) =>
        {'x': jsonNum(mmToPx(p.x)), 'y': jsonNum(mmToPx(p.y))};
    m['controlPoints'] = {'0': pt(r.control1!), '1': pt(r.control2!)};
  } else {
    m.remove('controlPoints');
  }
  final st = jCopy(jObj(m['style']));
  final props = jCopy(jObj(st['properties']));
  void put(String k, Object? v) => v == null ? props.remove(k) : props[k] = v;
  put('line-color', r.color == null ? null : xmindColorText(r.color!));
  put('shape-class', _toXmind(_relShapes, r.lineShape));
  put('arrow-begin-class', _toXmind(_arrows, r.startArrow));
  put('arrow-end-class', _toXmind(_arrows, r.endArrow));
  put('line-pattern', _toXmind(_dashes, r.dash));
  put('line-width', r.lineWidth == null ? null : ptText(r.lineWidth!));
  if (props.isEmpty) {
    m.remove('style');
  } else {
    m['style'] = st
      ..['id'] = st['id'] ?? newXmindId()
      ..['properties'] = props;
  }
  return m;
}

// ---------------------------------------------------------------- Design

/// Hintergrund und Standardformate je Ebene aus dem Theme des Blatts.
({Argb? background, MapStyle? style}) readNativeTheme(Map<String, Object?>? theme) {
  if (theme == null || theme.isEmpty) return (background: null, style: null);
  Map<String, Object?> props(String k) =>
      jObj(jObj(theme[k])?['properties']) ?? const {};
  TopicStyleDefaults level(String k) {
    final p = props(k);
    final fill = xmindColor(p['svg:fill']);
    var font = xmindColor(p['fo:color']);
    // XMind wählt die Schriftfarbe auf dunklen Flächen selbst (`inherited`).
    if (font == null && fill != null && _isDark(fill)) font = 0xffffffff;
    final f = fontOfProps(p);
    return TopicStyleDefaults(
      fillColor: fill,
      lineColor: xmindColor(p['line-color']) ?? xmindColor(p['border-line-color']),
      fontColor: font,
      fontSize: f.size,
      fontFamily: f.family,
      bold: f.bold,
      shape: shapeOfClass(p['shape-class']),
      branchLine: branchLineOfClass(p['line-class']),
    );
  }

  const levels = ['centralTopic', 'mainTopic', 'subTopic', 'floatingTopic', //
    'calloutTopic', 'relationship', 'boundary'];
  final bg = xmindColor(props('map')['svg:fill']);
  if (!levels.any((k) => theme[k] is Map)) return (background: bg, style: null);
  final rel = props('relationship'), bound = props('boundary');
  final sub = level('subTopic');
  final style = MapStyle(
    central: level('centralTopic'),
    main: level('mainTopic'),
    sub: sub,
    deep: sub.copy(),
    floating: level('floatingTopic'),
    callout: level('calloutTopic'),
    relationshipColor: xmindColor(rel['line-color']),
    relationshipDash: _toModel(_dashes, rel['line-pattern']),
    relationshipWidth: xmindPt(rel['line-width']),
    relationshipShape: _toModel(_relShapes, rel['shape-class']),
    relationshipStart: _toModel(_arrows, rel['arrow-begin-class']),
    relationshipEnd: _toModel(_arrows, rel['arrow-end-class']),
    boundaryShape: _toModel(_boundaryShapes, bound['shape-class']),
    boundaryDash: _toModel(_dashes, bound['line-pattern']),
    boundaryWidth: xmindPt(bound['line-width']),
  );
  return (background: bg, style: style);
}

bool _isDark(Argb c) {
  final r = (c >> 16) & 0xff, g = (c >> 8) & 0xff, b = c & 0xff;
  return 0.299 * r + 0.587 * g + 0.114 * b < 128;
}

/// Theme mit Hintergrund und Design der Map (Änderungen in eine Kopie von
/// [src]); null = kein Theme (XMind nimmt sein Standard-Design).
Map<String, Object?>? writeNativeTheme(
    Argb? background, MapStyle? style, Map<String, Object?>? src) {
  final base = readNativeTheme(src);
  if (src != null &&
      base.background == background &&
      (style == null ? base.style == null : style.sameAs(base.style))) {
    return src;
  }
  if (src == null && background == null && style == null) return null;
  final theme = jCopy(src);
  void patch(String key, Map<String, Object?> values) {
    final part = jCopy(jObj(theme[key]));
    final props = jCopy(jObj(part['properties']));
    for (final e in values.entries) {
      if (e.value == null) {
        props.remove(e.key);
      } else {
        props[e.key] = e.value;
      }
    }
    if (props.isEmpty && part.isEmpty) return;
    part
      ..['id'] = part['id'] ?? newXmindId()
      ..['properties'] = props;
    theme[key] = part;
  }

  String? c(Argb? v) => v == null ? null : xmindColorText(v);
  if (base.background != background || src == null) {
    patch('map', {'svg:fill': c(background)});
  }
  if (style != null && !style.sameAs(base.style)) {
    final b = base.style ?? MapStyle();
    void level(String key, TopicStyleDefaults s, TopicStyleDefaults old) {
      if (src != null && s.sameAs(old)) return;
      patch(key, {
        'svg:fill': c(s.fillColor),
        'line-color': c(s.lineColor),
        'fo:color': c(s.fontColor),
        'fo:font-size': s.fontSize == null ? null : ptText(s.fontSize!),
        'fo:font-family': s.fontFamily,
        'fo:font-weight': s.bold == null ? null : (s.bold! ? 'bold' : 'normal'),
        'shape-class': s.shape == null ? null : classOfShape(s.shape!),
        'line-class': classOfBranchLine(s.branchLine),
      });
    }

    level('centralTopic', style.central, b.central);
    level('mainTopic', style.main, b.main);
    level('subTopic', style.sub, b.sub);
    level('floatingTopic', style.floating, b.floating);
    level('calloutTopic', style.callout, b.callout);
    patch('relationship', {
      'line-color': c(style.relationshipColor),
      'line-pattern': _toXmind(_dashes, style.relationshipDash),
      'line-width':
          style.relationshipWidth == null ? null : ptText(style.relationshipWidth!),
      'shape-class': _toXmind(_relShapes, style.relationshipShape),
      'arrow-begin-class': _toXmind(_arrows, style.relationshipStart),
      'arrow-end-class': _toXmind(_arrows, style.relationshipEnd),
    });
    patch('boundary', {
      'shape-class': _toXmind(_boundaryShapes, style.boundaryShape),
      'line-pattern': _toXmind(_dashes, style.boundaryDash),
      'line-width': style.boundaryWidth == null ? null : ptText(style.boundaryWidth!),
    });
  }
  return theme;
}
