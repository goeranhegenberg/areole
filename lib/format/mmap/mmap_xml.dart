// XML-Hilfen für das .mmap-Format.
//
// Die Referenz validiert `Document.xml` gegen ihre XSDs (`xsd/*.xsd` in jeder
// Datei). Die Kindelemente stehen dort in `xsd:sequence` - neue Elemente
// müssen also an der richtigen Stelle eingefügt werden. Die Reihenfolgen
// unten sind 1:1 aus der Application-XSD (Version 17.0.0.4) übernommen.

import 'dart:convert';

import 'package:xml/xml.dart';

import 'format_ids.dart';

export 'format_ids.dart';

/// Namespace `xsi:` (für `xsi:type` und `xsi:nil`).
const xsiNs = 'http://www.w3.org/2001/XMLSchema-instance';

/// Namespace der Notizen (`<html xmlns="…">`).
const xhtmlNs = 'http://www.w3.org/1999/xhtml';

/// `Dirty`-Bitset, wie die Referenz es für geänderte Objekte schreibt.
const dirtyTrue = '0000000000000001';

/// `Dirty`/`Gen`-Bitset ohne gesetzte Bits.
const bitsetZero = '0000000000000000';

/// Präfix für Einträge im ZIP (`mmarch://bin/<GUID>.bin`).
const mmarchPrefix = 'mmarch://';

/// Reihenfolge der Kinder von `ap:Topic` (XSD-Sequenz; `cor:Custom` kommt
/// aus dem Basistyp `cor:Object` und steht immer zuerst).
const topicChildOrder = [
  'Custom',
  'SubTopics',
  'FloatingTopics',
  'OneBoundary',
  'OneImage',
  'TopicViewGroup',
  'Text',
  'Color',
  'NotesGroup',
  'Offset',
  'IconsGroup',
  'SubTopicShape',
  'LabelFloatingTopicShape',
  'CalloutFloatingTopicShape',
  'TopicLayout',
  'SubTopicsShape',
  'SubTopicsVisibility',
  'Hyperlink',
  'Task',
  'Bookmark',
  'Comments',
  'SpellingOptions',
  'InkGroup',
  'OneInkSketch',
  'AttachmentGroup',
  'TextLabels',
  'BusinessDataGroup',
  'CustomControlStripData',
  'TopicReview',
  'TopicBookmark',
  'ModificationStamp',
  'CreationInfo',
  'LoadingState',
  'NamedDefaultsId',
  'HyperlinkGroup',
  'Formulas',
  'TopicFormulas',
  'ConditionalRules',
  'FilterSettings',
];

/// Reihenfolge der Kinder von `ap:Map`.
const mapChildOrder = [
  'Custom',
  'OneTopic',
  'Relationships',
  'StyleGroup',
  'MapViewGroup',
  'DocumentGroup',
  'MarkersSetGroup',
  'Baselines',
  'ReviewGroup',
  'Locked',
  'NotesWindow',
  'GanttView',
  'Name',
  'Owner',
  'LinkType',
  'Archived',
  'Deleted',
  'Important',
  'ModificationStamp',
  'PresenceGroup',
  'LocalPresenceGroup',
  'InheritAccessGroup',
  'FiltersGroup',
  'CreationInfo',
  'NamedViewGroup',
  'Transition',
  'SnapshotVersionsGroup',
  'DocumentTag',
  'ExternalRoot',
  'ExternalRootStamp',
  'ExternalRootCommand',
];

/// Reihenfolge der Kinder von `ap:DocumentGroup`.
const documentGroupChildOrder = [
  'Language',
  'Creator',
  'LastModificator',
  'Author',
  'Manager',
  'Version',
  'Statistics',
  'DateTimeStamps',
  'Description',
  'Keywords',
  'CreatorCompany',
  'Category',
  'ModifiedProtected',
  'PreviewImageData',
  'HyperlinkOptions',
  'PreviewOptions',
  'CommentsOptions',
  'PrintingOptions',
  'PdfExportOptions',
  'DocumentPath',
  'DocumentSpellingOptions',
  'VisibilityStyle',
  'CrossPlatformOptions',
  'HintsOptions',
  'TemporaryStyle',
  'SheetsPrintingOptions',
  'GanttPrintingOptions',
  'MarkersIndexOptions',
  'ElementsIndexOptions',
  'LayoutOptions',
];

/// Reihenfolge der Kinder von `ap:StyleGroup`.
const styleGroupChildOrder = [
  'RootTopicDefaultsGroup',
  'RootSubTopicDefaultsGroup',
  'CalloutTopicDefaultsGroup',
  'CalloutSubTopicDefaultsGroup',
  'LabelTopicDefaultsGroup',
  'LabelSubTopicDefaultsGroup',
  'OrgChartTopicDefaultsGroup',
  'OrgChartSubTopicDefaultsGroup',
  'RelationshipDefaultsGroup',
  'BoundaryDefaultsGroup',
  'ImageDefaultsGroup',
  'Structure',
  'BackgroundFill',
  'BackgroundImageData',
  'ThreeDLook',
  'VisibilityStyle',
  'SpacingStretchFactors',
  'NotesDefaultFont',
  'NotesInkBackgroundImageData',
  'TopicNamedDefaultsGroup',
  'RelationshipNamedDefaultsGroup',
  'BoundaryNamedDefaultsGroup',
  'MetadataDefaults',
  'TimelineSubTopicDefaultsGroup',
];

/// Reihenfolge der Kinder von `ap:Relationship`.
const relationshipChildOrder = [
  'Custom',
  'ConnectionGroup',
  'FloatingTopics',
  'RelationshipViewGroup',
  'Color',
  'LineStyle',
  'AutoRoute',
  'RelationshipLineShape',
  'LoadingState',
  'NamedDefaultsId',
];

/// Reihenfolge der Kinder von `ap:Boundary`.
const boundaryChildOrder = [
  'Custom',
  'BoundaryViewGroup',
  'Color',
  'LineStyle',
  'BoundaryShape',
  'OneSummaryTopic',
  'LoadingState',
  'NamedDefaultsId',
];

/// Reihenfolge der Kinder von `ap:Text`.
const textChildOrder = ['Font', 'FontRange', 'IgnoreSpellingRange'];

/// Reihenfolge der Kinder von `ap:TopicViewGroup`.
const topicViewGroupChildOrder = [
  'Collapsed',
  'Visibility',
  'DataContainerVisibility',
];

/// Reihenfolge der Kinder von `ap:NotesGroup`.
const notesGroupChildOrder = [
  'NotesXhtmlData',
  'NotesData',
  'NotesInkData',
  'NotesPermissions',
];

/// Reihenfolge der Kinder von `ap:BusinessDataGroup`.
const businessDataGroupChildOrder = [
  'BusinessData',
  'TableBusinessDataGroup',
  'CustomPropertiesBusinessData',
  'CustomBusinessDataGroup',
];

/// Ist [node] ein Element `ap:<local>`?
bool isAp(XmlNode node, String local) =>
    node is XmlElement &&
    node.name.local == local &&
    node.name.namespaceUri == apNs;

/// Erstes Kind `ap:<local>` von [parent] oder null.
XmlElement? apChild(XmlElement? parent, String local) {
  if (parent == null) return null;
  for (final c in parent.children) {
    if (c is XmlElement && isAp(c, local)) return c;
  }
  return null;
}

/// Alle Kinder `ap:<local>` von [parent].
Iterable<XmlElement> apChildren(XmlElement? parent, String local) {
  if (parent == null) return const [];
  return parent.children.whereType<XmlElement>().where((c) => isAp(c, local));
}

/// Folgt einem Pfad aus `ap:`-Elementnamen.
XmlElement? apPath(XmlElement? start, List<String> path) {
  var e = start;
  for (final p in path) {
    e = apChild(e, p);
    if (e == null) return null;
  }
  return e;
}

/// Neues Element `ap:<local>` mit Attributen in der angegebenen Reihenfolge.
XmlElement newAp(String local, [Map<String, String> attributes = const {}]) =>
    XmlElement(
      XmlName.parts(local, prefix: 'ap', namespaceUri: apNs),
      [
        for (final a in attributes.entries)
          XmlAttribute(XmlName.qualified(a.key), a.value),
      ],
    );

/// `<cor:Uri xsi:nil="false">uri</cor:Uri>` wie in .mmap-Dateien.
XmlElement newCorUri(String uri) => XmlElement(
      XmlName.parts('Uri', prefix: 'cor', namespaceUri: corNs),
      [XmlAttribute(XmlName.qualified('xsi:nil', namespaceUri: xsiNs), 'false')],
      [XmlText(uri)],
      false,
    );

/// Text eines `cor:Uri`-Kindes von [parent] oder null.
String? corUriText(XmlElement? parent) {
  if (parent == null) return null;
  for (final c in parent.childElements) {
    if (c.name.local == 'Uri' && c.name.namespaceUri == corNs) {
      return c.innerText;
    }
  }
  return null;
}

/// Fügt [child] unter Beachtung der XSD-Reihenfolge [order] in [parent] ein.
///
/// Unbekannte Geschwister (nicht in [order]) beeinflussen die Position nicht.
void insertOrdered(XmlElement parent, XmlElement child, List<String> order) {
  // Vor das erste bekannte Element mit höherem Rang, sonst ans Ende.
  final rank = order.indexOf(child.name.local);
  if (rank >= 0) {
    for (var i = 0; i < parent.children.length; i++) {
      final c = parent.children[i];
      if (c is! XmlElement) continue;
      final r = order.indexOf(c.name.local);
      if (r > rank) {
        parent.children.insert(i, child);
        return;
      }
    }
  }
  parent.children.add(child);
}

/// Liefert `ap:<local>` unter [parent]; legt es bei Bedarf an der richtigen
/// Stelle an ([create] liefert das neue Element).
XmlElement ensureApChild(
  XmlElement parent,
  String local,
  List<String> order, {
  XmlElement Function()? create,
}) {
  final existing = apChild(parent, local);
  if (existing != null) return existing;
  final created = create?.call() ?? newAp(local, {'Dirty': dirtyTrue});
  insertOrdered(parent, created, order);
  return created;
}

/// Entfernt alle Kinder `ap:<local>` von [parent].
void removeApChildren(XmlElement parent, String local) {
  parent.children.removeWhere((c) => isAp(c, local));
}

/// Setzt oder entfernt (bei null) ein unpräfixiertes Attribut.
void setAttr(XmlElement e, String name, String? value) =>
    e.setAttribute(name, value);

/// Hat [e] außer den genannten Attributen noch weitere Attribute?
bool hasOtherAttributes(XmlElement e, Set<String> ignore) =>
    e.attributes.any((a) => !ignore.contains(a.name.qualified));

/// Hat [e] Kindelemente?
bool hasChildElements(XmlElement e) => e.children.any((c) => c is XmlElement);

// ---------------------------------------------------------------------------
// cor:Custom (Zusatzdaten mit eigenem Namensraum, z. B. `cst0:…`)
// ---------------------------------------------------------------------------

/// Ist [n] ein `cor:Custom` (bei [uri] != null: mit genau dieser `Uri`)?
bool isCorCustom(XmlNode n, [String? uri]) =>
    n is XmlElement &&
    n.name.local == 'Custom' &&
    n.name.namespaceUri == corNs &&
    (uri == null || n.getAttribute('Uri') == uri);

/// Erstes `cor:Custom` mit [uri] unter [parent] oder null.
XmlElement? corCustom(XmlElement? parent, String uri) {
  if (parent == null) return null;
  for (final c in parent.children) {
    if (isCorCustom(c, uri)) return c as XmlElement;
  }
  return null;
}

/// Attributwert nach lokalem Namen (Präfix egal, z. B. `cst0:Depth`).
String? customAttr(XmlElement e, String local) {
  for (final a in e.attributes) {
    if (a.name.local == local && a.name.prefix != 'xmlns') return a.value;
  }
  return null;
}

/// Präfix, unter dem [uri] an [e] deklariert ist (`cst0` …).
String customPrefix(XmlElement e, String uri) {
  for (final a in e.attributes) {
    if (a.name.prefix == 'xmlns' && a.value == uri) return a.name.local;
  }
  return 'cst0';
}

/// Setzt bzw. entfernt ein Attribut im Namensraum des `cor:Custom`; neue
/// Attribute kommen vor die `xmlns`-Deklaration (wie die Referenz).
void setCustomAttr(XmlElement c, String uri, String local, String? value) {
  final existing = c.attributes
      .where((a) => a.name.local == local && a.name.prefix != 'xmlns')
      .firstOrNull;
  if (value == null) {
    if (existing != null) c.attributes.remove(existing);
    return;
  }
  if (existing != null) {
    existing.value = value;
    return;
  }
  final attr = XmlAttribute(
    XmlName.qualified('${customPrefix(c, uri)}:$local'),
    value,
  );
  final ns = c.attributes.indexWhere((a) => a.name.prefix == 'xmlns');
  if (ns < 0) {
    c.attributes.add(attr);
  } else {
    c.attributes.insert(ns, attr);
  }
}

/// Nächster freier `Index` der `cor:Custom`-Kinder von [parent]
/// (`Index` ist je Element eindeutig, cor:Multiple).
int nextCustomIndex(XmlElement parent) {
  var max = -1;
  for (final c in parent.children) {
    if (!isCorCustom(c)) continue;
    final i = parseMmInt((c as XmlElement).getAttribute('Index')) ?? 0;
    if (i > max) max = i;
  }
  return max + 1;
}

/// Neues `cor:Custom` mit Attributen im Namensraum [uri] (Präfix `cst0` wie
/// die Referenz).
XmlElement newCorCustom(
  String uri,
  Map<String, String> attributes, {
  int index = 0,
}) =>
    XmlElement(
      XmlName.parts('Custom', prefix: 'cor', namespaceUri: corNs),
      [
        XmlAttribute(XmlName.qualified('Index'), '$index'),
        XmlAttribute(XmlName.qualified('Uri'), uri),
        XmlAttribute(XmlName.qualified('Dirty'), dirtyTrue),
        for (final a in attributes.entries)
          XmlAttribute(XmlName.qualified('cst0:${a.key}'), a.value),
        XmlAttribute(XmlName.qualified('xmlns:cst0'), uri),
      ],
    );

// ---------------------------------------------------------------------------
// Werte-Formate
// ---------------------------------------------------------------------------

/// Zahl wie die Referenz: ganze Zahlen mit Punkt (`30.`), sonst kürzeste
/// exakte Darstellung (`12.395572662353516`).
String formatMmFloat(double v) {
  final s = v.toString();
  if (s.endsWith('.0')) return s.substring(0, s.length - 1);
  return s;
}

double? parseMmFloat(String? s) =>
    s == null || s.isEmpty ? null : double.tryParse(s);

int? parseMmInt(String? s) => s == null || s.isEmpty ? null : int.tryParse(s);

bool? parseMmBool(String? s) {
  if (s == null) return null;
  if (s == 'true' || s == '1') return true;
  if (s == 'false' || s == '0') return false;
  return null;
}

String formatMmBool(bool v) => v ? 'true' : 'false';

/// ARGB-Hex wie `ffedf6f0`.
int? parseMmColor(String? s) =>
    s == null || s.isEmpty ? null : int.tryParse(s, radix: 16);

String formatMmColor(int argb) =>
    (argb & 0xffffffff).toRadixString(16).padLeft(8, '0');

/// `xsd:dateTime` ohne Zeitzone (die Referenz schreibt Ortszeit).
DateTime? parseMmDate(String? s) =>
    s == null || s.isEmpty ? null : DateTime.tryParse(s);

String formatMmDate(DateTime d) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${d.year.toString().padLeft(4, '0')}-${two(d.month)}-${two(d.day)}'
      'T${two(d.hour)}:${two(d.minute)}:${two(d.second)}';
}

/// Bin-ID aus `mmarch://bin/<id>.bin`; andere URIs bleiben unverändert.
String binIdFromUri(String uri) {
  const p = '${mmarchPrefix}bin/';
  if (uri.startsWith(p)) {
    final rest = uri.substring(p.length);
    return rest.endsWith('.bin') ? rest.substring(0, rest.length - 4) : rest;
  }
  return uri;
}

/// URI zu einer Bin-ID (Gegenstück zu [binIdFromUri]).
String uriForBinId(String binId) =>
    binId.contains('://') ? binId : '${mmarchPrefix}bin/$binId.bin';

/// Ist [id] eine gültige `OId` (Base64 von 16 Byte)?
bool isValidOId(String id) {
  if (id.length != 24 || !id.endsWith('==')) return false;
  try {
    return base64.decode(id).length == 16;
  } on FormatException {
    return false;
  }
}
