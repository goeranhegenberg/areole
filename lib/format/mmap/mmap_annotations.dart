// Kommentare, eigene Symbole und Zusammenfassungen in der .mmap.
//
// Aufbau wie Referenz 17 (per COM erzeugte Vergleichsdatei):
// - Kommentare: `ap:Comments/ap:Comment Text DateTime AuthorName AuthorEmail`
//   am Zweig (XSD-Platz nach `ap:Bookmark`).
// - Eigene Symbole: `ap:IconsGroup/ap:Icons/ap:Icon xsi:type="ap:CustomIcon"
//   IconSignature=…` neben den Stock-Icons, dazu je Symbol ein
//   `ap:CustomIconImageData IconSignature ImageType=<urn>IconImage Index=n`
//   mit `cor:Uri mmarch://ico/<CRC32>-0000-0000-0000-000000000000.ico`. Die
//   Signatur ist die CRC-32 der Bilddaten (little endian) mit 12 Nullbytes.
//   In der Markierungsliste: `ap:IconMarker xsi:type="ap:CustomIconMarker"`
//   mit `ap:OneCustomIcon` und `ap:CustomIconImageData` (ohne Index).
// - Zusammenfassung: `ap:Boundary/ap:OneSummaryTopic/ap:Topic` (ein Zweig mit
//   eigenem Unterbaum) hinter `ap:BoundaryShape`.

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart' show getCrc32;
import 'package:xml/xml.dart';

import '../../model/mind_map.dart';
import 'mmap_package.dart';
import 'mmap_xml.dart';

// ---------------------------------------------------------------- Kommentare

/// Liest `ap:Comments` eines Zweigs.
List<TopicComment> readComments(XmlElement topic) => [
  for (final c in apChildren(apChild(topic, 'Comments'), 'Comment'))
    TopicComment(
      text: c.getAttribute('Text') ?? '',
      author: c.getAttribute('AuthorName') ?? '',
      email: c.getAttribute('AuthorEmail') ?? '',
      dateTime: parseMmDate(c.getAttribute('DateTime')) ?? DateTime(2000),
    ),
];

bool commentsEqual(List<TopicComment> a, List<TopicComment> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (!a[i].sameAs(b[i])) return false;
  }
  return true;
}

/// Schreibt die Kommentare neu (nur aufrufen, wenn sie sich geändert haben).
void patchComments(XmlElement topic, List<TopicComment> comments) {
  if (comments.isEmpty) {
    removeApChildren(topic, 'Comments');
    return;
  }
  final el = ensureApChild(
    topic,
    'Comments',
    topicChildOrder,
    create: () => newAp('Comments', {'Dirty': dirtyTrue}),
  );
  removeApChildren(el, 'Comment');
  for (final c in comments) {
    el.children.add(
      newAp('Comment', {
        'Text': c.text,
        'DateTime': formatMmDate(c.dateTime),
        'AuthorName': c.author,
        'AuthorEmail': c.email,
      }),
    );
  }
}

// ---------------------------------------------------------- Eigene Symbole

/// Signatur der Referenz für Bilddaten: CRC-32 (little endian) + 12 Nullbytes.
String customIconSignatureFor(List<int> bytes) {
  final crc = getCrc32(bytes);
  final b = Uint8List(16)..buffer.asByteData().setUint32(0, crc, Endian.little);
  return base64.encode(b);
}

/// ZIP-Eintrag eines eigenen Symbols (`ico/<CRC32>-0000-…​.ico`).
String customIconEntryName(String signature) {
  var crc = 0;
  try {
    final b = base64.decode(signature);
    if (b.length >= 4) {
      crc = ByteData.sublistView(Uint8List.fromList(b))
          .getUint32(0, Endian.little);
    }
  } on FormatException {
    crc = getCrc32(utf8.encode(signature));
  }
  final hex = crc.toRadixString(16).toUpperCase().padLeft(8, '0');
  return 'ico/$hex-0000-0000-0000-000000000000.ico';
}

bool _isType(XmlElement e, String suffix) {
  final type =
      e.getAttribute('xsi:type') ?? e.getAttribute('type', namespaceUri: xsiNs);
  return type != null && type.endsWith(suffix);
}

/// Symbole eines Zweigs in Dateireihenfolge: Stock-Icons als URN, eigene als
/// [customIconKey].
List<String> readTopicIcons(XmlElement topic) => [
  for (final i in apChildren(apPath(topic, ['IconsGroup', 'Icons']), 'Icon'))
    if (_isType(i, 'CustomIcon') && i.getAttribute('IconSignature') != null)
      customIconKey(i.getAttribute('IconSignature')!)
    else if (_isType(i, 'StockIcon') && i.getAttribute('IconType') != null)
      i.getAttribute('IconType')!,
];

/// Sammelt die Bilddaten aller eigenen Symbole im Dokument (am Zweig und in
/// der Markierungsliste): Base64 direkt oder `mmarch://ico/…` aus dem Paket.
Map<String, List<int>> readCustomIconImages(MmapPackage package) {
  final out = <String, List<int>>{};
  for (final e in package.document.descendantElements) {
    if (e.name.local != 'CustomIconImageData' || e.name.namespaceUri != apNs) {
      continue;
    }
    final sig = e.getAttribute('IconSignature');
    if (sig == null || out.containsKey(sig)) continue;
    final bytes = _imageBytes(e, package);
    if (bytes != null) out[sig] = bytes;
  }
  return out;
}

List<int>? _imageBytes(XmlElement data, MmapPackage package) {
  for (final c in data.childElements) {
    if (c.name.namespaceUri != corNs) continue;
    if (c.name.local == 'Base64') {
      try {
        return base64.decode(c.innerText.trim());
      } on FormatException {
        return null;
      }
    }
    if (c.name.local == 'Uri') {
      final uri = c.innerText.trim();
      if (!uri.startsWith(mmarchPrefix)) return null;
      return package.entry(uri.substring(mmarchPrefix.length))?.bytes;
    }
  }
  return null;
}

/// `ap:CustomIconImageData` für [signature] (mit [index] am Zweig, ohne in
/// der Markierungsliste).
XmlElement newCustomIconImageData(String signature, {int? index}) => newAp(
  'CustomIconImageData',
  {
    'IconSignature': signature,
    'ImageType': '${kUrn}IconImage',
    if (index != null) 'Index': '$index',
    'Dirty': dirtyTrue,
    'CustomImageType': '',
  },
)..children.add(newCorUri('$mmarchPrefix${customIconEntryName(signature)}'));

XmlElement _iconElement(String icon) {
  final custom = isCustomIcon(icon);
  return XmlElement(XmlName.parts('Icon', prefix: 'ap', namespaceUri: apNs), [
    XmlAttribute(
      XmlName.qualified('xsi:type', namespaceUri: xsiNs),
      custom ? 'ap:CustomIcon' : 'ap:StockIcon',
    ),
    if (custom)
      XmlAttribute(
        XmlName.qualified('IconSignature'),
        customIconSignature(icon),
      )
    else
      XmlAttribute(XmlName.qualified('IconType'), icon),
  ]);
}

/// Schreibt die Symbole eines Zweigs (Stock + eigene) in Modellreihenfolge.
/// [isWritable] filtert Stock-URNs (nur XSD-erlaubte). Bilddaten vorhandener
/// eigener Symbole bleiben, neue bekommen ein `CustomIconImageData`.
void patchTopicIcons(
  XmlElement topic,
  List<String> icons,
  bool Function(String urn) isWritable,
) {
  final valid = [
    for (final i in icons)
      if (isCustomIcon(i) || isWritable(i)) i,
  ];
  var group = apChild(topic, 'IconsGroup');
  if (valid.isEmpty && group == null) return;
  group ??= ensureApChild(
    topic,
    'IconsGroup',
    topicChildOrder,
    create: () => newAp('IconsGroup'),
  );
  final list = ensureApChild(group, 'Icons', const [
    'Icons',
    'CustomIconImageData',
  ], create: () => newAp('Icons', {'Dirty': dirtyTrue}));
  list.children.removeWhere(
    (c) =>
        c is XmlElement &&
        isAp(c, 'Icon') &&
        (_isType(c, 'StockIcon') || _isType(c, 'CustomIcon')),
  );
  for (var i = 0; i < valid.length; i++) {
    list.children.insert(i, _iconElement(valid[i]));
  }
  final signatures = [
    for (final i in valid)
      if (isCustomIcon(i)) customIconSignature(i),
  ];
  final keep = <String, XmlElement>{
    for (final d in apChildren(group, 'CustomIconImageData'))
      if (d.getAttribute('IconSignature') != null)
        d.getAttribute('IconSignature')!: d,
  };
  removeApChildren(group, 'CustomIconImageData');
  for (var i = 0; i < signatures.length; i++) {
    final old = keep[signatures[i]];
    group.children.add(
      old != null
          ? (old.copy()..setAttribute('Index', '$i'))
          : newCustomIconImageData(signatures[i], index: i),
    );
  }
  if (!hasChildElements(list)) removeApChildren(group, 'Icons');
  if (!hasChildElements(group)) removeApChildren(topic, 'IconsGroup');
}

/// Signaturen, auf die [doc] per `mmarch://ico/…` verweist.
Set<String> referencedIconEntries(String xml) => {
  for (final m in RegExp(r'mmarch://(ico/[^<"\s]+)').allMatches(xml))
    m.group(1)!,
};

/// Legt fehlende `ico/`-Einträge für die eigenen Symbole der Map im Paket an
/// (wie die Referenz: Verzeichnis `ico/`, Kommentar `mmarch://ico/…`).
void ensureCustomIconEntries(
  MmapPackage package,
  Map<String, List<int>> images,
  String xml,
) {
  final wanted = referencedIconEntries(xml);
  if (wanted.isEmpty) return;
  final bySignatureFile = {
    for (final e in images.entries) customIconEntryName(e.key): e.value,
  };
  var added = false;
  for (final name in wanted) {
    if (package.entry(name) != null) continue;
    final bytes = bySignatureFile[name];
    if (bytes == null) continue;
    package.entries.add(
      MmapZipEntry(
        name: name,
        bytes: Uint8List.fromList(bytes),
        comment: '$mmarchPrefix$name',
        lastModTime: MmapPackage.zipNow(),
      ),
    );
    added = true;
  }
  if (added && package.entry('ico/') == null) {
    package.entries.add(
      MmapZipEntry(
        name: 'ico/',
        isDirectory: true,
        lastModTime: MmapPackage.zipNow(),
      ),
    );
  }
}

// ---------------------------------------------------------- Zusammenfassung

/// Zweig-Element der Zusammenfassung einer Umrandung (null = keine).
XmlElement? summaryTopicElement(XmlElement boundary) =>
    apPath(boundary, ['OneSummaryTopic', 'Topic']);

/// Ersetzt `ap:OneSummaryTopic` durch [topic] (null = entfernen).
void setSummaryTopicElement(XmlElement boundary, XmlElement? topic) {
  final one = apChild(boundary, 'OneSummaryTopic');
  if (topic == null) {
    if (one != null) boundary.children.remove(one);
    return;
  }
  final container = one != null
      ? XmlElement(
          one.name,
          one.attributes.map((a) => a.copy()),
          const [],
          false,
        )
      : newAp('OneSummaryTopic');
  container.children.add(topic);
  if (one != null) {
    boundary.children[boundary.children.indexOf(one)] = container;
  } else {
    insertOrdered(boundary, container, boundaryChildOrder);
  }
}
