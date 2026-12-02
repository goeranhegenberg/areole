// Inhaltlicher Vergleich von Modellobjekten.
//
// Das Modell hat bewusst kein `==` (Objekte sind veränderlich). Der Writer
// braucht die Vergleiche, um nur geänderte Felder zu patchen; Tests und die
// spätere „Vergleichen"-Funktion nutzen [diffMaps].

import '../model/mind_map.dart';
import 'mmap/mmap_input.dart' show linksEqual;

bool listEquals<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool fontEquals(FontSpec a, FontSpec b) =>
    a.family == b.family &&
    a.size == b.size &&
    a.bold == b.bold &&
    a.italic == b.italic &&
    a.underline == b.underline &&
    a.strikethrough == b.strikethrough &&
    a.color == b.color;

bool fontRangesEqual(List<FontRange> a, List<FontRange> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i].from != b[i].from ||
        a[i].to != b[i].to ||
        !fontEquals(a[i].font, b[i].font)) {
      return false;
    }
  }
  return true;
}

bool taskEquals(TaskInfo a, TaskInfo b) =>
    a.percentage == b.percentage &&
    a.priority == b.priority &&
    a.startDate == b.startDate &&
    a.dueDate == b.dueDate &&
    a.durationMinutes == b.durationMinutes &&
    a.effortMinutes == b.effortMinutes &&
    listEquals(a.resources, b.resources) &&
    a.milestone == b.milestone &&
    a.rollup == b.rollup &&
    a.computed == b.computed &&
    _loadsEqual(a.resourceLoads, b.resourceLoads);

bool _loadsEqual(Map<String, int> a, Map<String, int> b) =>
    a.length == b.length && a.entries.every((e) => b[e.key] == e.value);

bool hyperlinkEquals(Hyperlink? a, Hyperlink? b) {
  if (a == null || b == null) return a == b;
  return a.url == b.url && a.absolute == b.absolute;
}

bool attachmentsEqual(List<Attachment> a, List<Attachment> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i].name != b[i].name || a[i].binId != b[i].binId) return false;
  }
  return true;
}

bool imageEquals(TopicImage? a, TopicImage? b) {
  if (a == null || b == null) return a == b;
  return a.binId == b.binId && a.width == b.width && a.height == b.height;
}

bool propertiesEqual(List<CustomProperty> a, List<CustomProperty> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i].name != b[i].name ||
        a[i].value != b[i].value ||
        a[i].type != b[i].type) {
      return false;
    }
  }
  return true;
}

/// Unterschiede der eigenen Felder zweier Themen (ohne Kinder/Callouts).
List<String> diffTopicFields(Topic a, Topic b, {String path = ''}) {
  final d = <String>[];
  void check(String field, bool equal, Object? va, Object? vb) {
    if (!equal) d.add('$path.$field: $va != $vb');
  }

  check('id', a.id == b.id, a.id, b.id);
  check('text', a.text == b.text, a.text, b.text);
  check('font', fontEquals(a.font, b.font), _font(a.font), _font(b.font));
  check('fontRanges', fontRangesEqual(a.fontRanges, b.fontRanges),
      a.fontRanges.length, b.fontRanges.length);
  check('notes', a.notesXhtml == b.notesXhtml, a.notesXhtml, b.notesXhtml);
  check('hyperlink', hyperlinkEquals(a.hyperlink, b.hyperlink),
      a.hyperlink?.url, b.hyperlink?.url);
  check('moreLinks', linksEqual(a.moreLinks, b.moreLinks),
      a.moreLinks.map((l) => l.url), b.moreLinks.map((l) => l.url));
  check('label', a.label == b.label, a.label, b.label);
  check(
      'reminder',
      a.reminder == null
          ? b.reminder == null
          : a.reminder!.sameAs(b.reminder),
      a.reminder?.due,
      b.reminder?.due);
  check('attachments', attachmentsEqual(a.attachments, b.attachments),
      a.attachments.map((x) => x.name), b.attachments.map((x) => x.name));
  check('image', imageEquals(a.image, b.image), a.image?.binId, b.image?.binId);
  check('imagePosition', a.imagePosition == b.imagePosition, a.imagePosition,
      b.imagePosition);
  check('icons', listEquals(a.icons, b.icons), a.icons, b.icons);
  check('tags', listEquals(a.tags, b.tags), a.tags, b.tags);
  check('comments', a.comments.length == b.comments.length &&
      [for (var i = 0; i < a.comments.length; i++) i]
          .every((i) => a.comments[i].sameAs(b.comments[i])),
      a.comments.map((c) => c.text), b.comments.map((c) => c.text));
  check('task', taskEquals(a.task, b.task), _task(a.task), _task(b.task));
  check('properties', propertiesEqual(a.properties, b.properties),
      a.properties.map((p) => '${p.name}=${p.value}'),
      b.properties.map((p) => '${p.name}=${p.value}'));
  check('formulas', listEquals(a.formulas, b.formulas), a.formulas,
      b.formulas);
  check('fillColor', a.fillColor == b.fillColor, a.fillColor, b.fillColor);
  check('lineColor', a.lineColor == b.lineColor, a.lineColor, b.lineColor);
  check('shape', a.shape == b.shape, a.shape, b.shape);
  check('layout', a.layout == b.layout, a.layout, b.layout);
  check('collapsed', a.collapsed == b.collapsed, a.collapsed, b.collapsed);
  check('hidden', a.hidden == b.hidden, a.hidden, b.hidden);
  check('faded', a.faded == b.faded, a.faded, b.faded);
  check('offsetX', a.offsetX == b.offsetX, a.offsetX, b.offsetX);
  check('offsetY', a.offsetY == b.offsetY, a.offsetY, b.offsetY);
  check('offsetPinned', a.offsetPinned == b.offsetPinned, a.offsetPinned,
      b.offsetPinned);
  check('branchLine', a.branchLine == b.branchLine, a.branchLine,
      b.branchLine);
  check('width', a.width == b.width, a.width, b.width);
  check('childSpacing', a.childSpacing == b.childSpacing, a.childSpacing,
      b.childSpacing);
  check('siblingSpacing', a.siblingSpacing == b.siblingSpacing,
      a.siblingSpacing, b.siblingSpacing);
  check('numbering', (a.numbering == null && b.numbering == null) ||
      (a.numbering?.sameAs(b.numbering) ?? false), a.numbering?.styles,
      b.numbering?.styles);
  return d;
}

String _font(FontSpec f) =>
    '${f.family}/${f.size}/${f.bold}/${f.italic}/${f.underline}/'
    '${f.strikethrough}/${f.color}';

String _task(TaskInfo t) =>
    '${t.percentage}/${t.priority}/${t.startDate}/${t.dueDate}/'
    '${t.durationMinutes}/${t.effortMinutes}/${t.resources}/${t.milestone}';

/// Unterschiede zweier Themenbäume (rekursiv inkl. Callouts).
List<String> diffTopics(Topic a, Topic b, {String path = 'root'}) {
  final d = diffTopicFields(a, b, path: path);
  void children(String kind, List<Topic> ca, List<Topic> cb) {
    if (ca.length != cb.length) {
      d.add('$path.$kind: ${ca.length} != ${cb.length}');
      return;
    }
    for (var i = 0; i < ca.length; i++) {
      d.addAll(diffTopics(ca[i], cb[i], path: '$path/$kind[$i]'));
    }
  }

  children('children', a.children, b.children);
  children('callouts', a.callouts, b.callouts);
  return d;
}

/// Inhaltliche Unterschiede zweier Maps (leer = gleich).
List<String> diffMaps(MindMap a, MindMap b) {
  final d = diffTopics(a.root, b.root);
  if (a.floatingTopics.length != b.floatingTopics.length) {
    d.add('floatingTopics: ${a.floatingTopics.length} != '
        '${b.floatingTopics.length}');
  } else {
    for (var i = 0; i < a.floatingTopics.length; i++) {
      d.addAll(diffTopics(a.floatingTopics[i], b.floatingTopics[i],
          path: 'floating[$i]'));
    }
  }
  if (a.relationships.length != b.relationships.length) {
    d.add('relationships: ${a.relationships.length} != '
        '${b.relationships.length}');
  } else {
    for (var i = 0; i < a.relationships.length; i++) {
      final ra = a.relationships[i], rb = b.relationships[i];
      if (ra.id != rb.id ||
          ra.fromId != rb.fromId ||
          ra.toId != rb.toId ||
          ra.label != rb.label ||
          ra.color != rb.color ||
          ra.lineShape != rb.lineShape ||
          ra.startArrow != rb.startArrow ||
          ra.endArrow != rb.endArrow ||
          ra.dash != rb.dash ||
          ra.lineWidth != rb.lineWidth ||
          ra.control1 != rb.control1 ||
          ra.control2 != rb.control2 ||
          (ra.autoRoute ?? true) != (rb.autoRoute ?? true)) {
        d.add('relationship[$i]: ${ra.fromId}->${ra.toId} "${ra.label}" '
            '!= ${rb.fromId}->${rb.toId} "${rb.label}"');
      }
    }
  }
  if (a.boundaries.length != b.boundaries.length) {
    d.add('boundaries: ${a.boundaries.length} != ${b.boundaries.length}');
  } else {
    for (var i = 0; i < a.boundaries.length; i++) {
      final ba = a.boundaries[i], bb = b.boundaries[i];
      if (ba.topicId != bb.topicId ||
          ba.fillColor != bb.fillColor ||
          ba.lineColor != bb.lineColor ||
          ba.shape != bb.shape ||
          ba.dash != bb.dash ||
          ba.lineWidth != bb.lineWidth) {
        d.add('boundary[$i]: ${ba.topicId} != ${bb.topicId}');
      }
      final sa = ba.summary, sb = bb.summary;
      if ((sa == null) != (sb == null)) {
        d.add('boundary[$i].summary: ${sa?.text} != ${sb?.text}');
      } else if (sa != null) {
        d.addAll(diffTopics(sa, sb!, path: 'boundary[$i].summary'));
      }
    }
  }
  final ma = a.metadata, mb = b.metadata;
  void meta(String f, Object? va, Object? vb) {
    if (va != vb) d.add('metadata.$f: $va != $vb');
  }

  meta('title', ma.title, mb.title);
  meta('author', ma.author, mb.author);
  meta('company', ma.company, mb.company);
  meta('keywords', ma.keywords, mb.keywords);
  meta('description', ma.description, mb.description);
  meta('created', ma.created, mb.created);
  if (a.designId != b.designId) {
    d.add('designId: ${a.designId} != ${b.designId}');
  }
  if ((a.style == null) != (b.style == null) ||
      (a.style != null && !a.style!.sameAs(b.style))) {
    d.add('style: Map-Design unterschiedlich');
  }
  if (a.backgroundColor != b.backgroundColor) {
    d.add('backgroundColor: ${a.backgroundColor} != ${b.backgroundColor}');
  }
  return d;
}

/// Wie [diffMaps], aber über **alle** Felder des Modells – auch die, die
/// .mmap nur liest (vollständige Map-Formate, Fremdschlüssel der Referenz-
/// Darstellung, Markierungsliste, Tag-Farben, Abhängigkeiten, Termin-Hinweise,
/// Änderungsdatum, `textMissing`, Smart Fill, „Filter ignorieren", Kennungen
/// von Links, Umrandungen und Beschriftungen, Ansichten, Kalender,
/// Hintergrundbild, Bilder eigener Symbole). Grundlage der .areole-Rundlauf-
/// Tests; `test/formats/areole/model_fields_test.dart` prüft, dass jedes
/// Modellfeld hier (oder in [diffMaps]) verglichen wird.
List<String> diffMapsDeep(MindMap a, MindMap b) {
  final d = diffMaps(a, b);
  void check(String what, bool equal) {
    if (!equal) d.add(what);
  }

  final ta = a.allTopics.toList(), tb = b.allTopics.toList();
  final calloutsA = [for (final t in ta) ...t.callouts];
  final calloutsB = [for (final t in tb) ...t.callouts];
  for (final (x, y) in _zip([...ta, ...calloutsA], [...tb, ...calloutsB])) {
    check('${x.id}.textMissing', x.textMissing == y.textMissing);
    check('${x.id}.ignoreFilters', x.ignoreFilters == y.ignoreFilters);
    check('${x.id}.smartFill', smartFillEquals(x.smartFill, y.smartFill));
    check('${x.id}.hyperlink.id', x.hyperlink?.id == y.hyperlink?.id);
    check('${x.id}.moreLinks.id', listEquals([for (final l in x.moreLinks) l.id],
        [for (final l in y.moreLinks) l.id]));
  }
  for (final (x, y) in _zip(a.relationships, b.relationships)) {
    check('relationship ${x.id}.dependency', x.dependency == y.dependency);
    check('relationship ${x.id}.autoRoute', x.autoRoute == y.autoRoute);
    check('relationship ${x.id}.labelId', x.labelId == y.labelId);
  }
  for (final (x, y) in _zip(a.boundaries, b.boundaries)) {
    check('boundary ${x.topicId}.id', x.id == y.id);
  }
  final bga = a.backgroundImage, bgb = b.backgroundImage;
  check('backgroundImage',
      bga == null ? bgb == null : bga.sameAs(bgb));
  check('customIcons', a.customIcons.length == b.customIcons.length &&
      a.customIcons.entries.every((e) =>
          b.customIcons[e.key] != null &&
          listEquals<int>(e.value, b.customIcons[e.key]!)));
  check('calendar', a.calendar == b.calendar);
  d.addAll(diffViews(a.views, b.views));
  final ma = a.markerList, mb = b.markerList;
  check('markerList', (ma == null && mb == null) ||
      (ma != null && mb != null && ma.sameAs(mb)));
  check('tagColors', _mapEq(a.tagColors, b.tagColors));
  check('taskHighlights', a.taskHighlights == b.taskHighlights);
  check('taskHighlightColors', a.taskHighlightColors == b.taskHighlightColors);
  check('metadata.modified', a.metadata.modified == b.metadata.modified);
  final sa = a.style, sb = b.style;
  check('style (alle Felder)', (sa == null && sb == null) ||
      (sa != null && sb != null && _styleDeep(sa) == _styleDeep(sb)));
  return d;
}

Iterable<(T, T)> _zip<T>(List<T> a, List<T> b) sync* {
  for (var i = 0; i < a.length && i < b.length; i++) {
    yield (a[i], b[i]);
  }
}

bool _mapEq<K, V>(Map<K, V> a, Map<K, V> b) =>
    a.length == b.length && a.entries.every((e) => b[e.key] == e.value);

String _defaults(TopicStyleDefaults s) => [
      s.fillColor, s.lineColor, s.fontColor, s.fontSize, s.fontFamily, s.bold, //
      s.shape, s.branchLine, s.italic, s.marginLeft, s.marginRight, s.marginTop,
      s.marginBottom, s.padding, s.width, s.siblingDistance, s.centerText,
    ].join(',');

String _styleDeep(MapStyle s) => [
      for (final d in [
        s.central, s.main, s.sub, s.deep, s.callout, s.floating, s.calloutSub, //
        s.floatingSub, s.floatingDeep, ...s.orgChart, '|', ...s.timeline,
      ])
        d is TopicStyleDefaults ? _defaults(d) : '$d',
      s.hideCollapseSign, s.relationshipColor, s.relationshipDash,
      s.relationshipWidth, s.relationshipShape, s.relationshipStart,
      s.relationshipEnd, s.boundaryShape, s.boundaryDash, s.boundaryWidth,
      s.flowchart,
    ].join(';');

/// Unterschiede der Ansichtsdaten (Ein-/Ausblenden, Abfragen, Folien,
/// Analyseansichten).
List<String> diffViews(MapViews a, MapViews b) {
  final d = <String>[];
  if (!a.visibility.sameAs(b.visibility)) {
    d.add('views.visibility: ${a.visibility.hidden} != ${b.visibility.hidden}');
  }
  void list<T>(String what, List<T> x, List<T> y, bool Function(T, T) same) {
    if (x.length != y.length) {
      d.add('views.$what: ${x.length} != ${y.length}');
      return;
    }
    for (var i = 0; i < x.length; i++) {
      if (!same(x[i], y[i])) d.add('views.$what[$i]');
    }
  }

  list<SavedQuery>('queries', a.queries, b.queries, (x, y) => x.sameAs(y));
  list<MapSlide>('slides', a.slides, b.slides, (x, y) => x.sameAs(y));
  list<AnalysisView>('analyses', a.analyses, b.analyses,
      (x, y) => x.sameDefinition(y) && x.samePlacements(y));
  return d;
}
