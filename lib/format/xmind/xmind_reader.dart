// .xmind lesen: ZIP auspacken, `content.json` (XMind ab 2020) bzw.
// `content.xml` (XMind 8, über `xmind_legacy.dart`) in das Areole-Modell.
// Blatt 1 wird zur Map, die übrigen Blätter bleiben roh im Paket. Reines Dart.

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../../model/mind_map.dart';
import '../codec/map_format.dart';
import '../codec/sniff.dart';
import 'xmind_extras.dart';
import 'xmind_json.dart';
import 'xmind_legacy.dart';
import 'xmind_native.dart';
import 'xmind_package.dart';

/// Meldung für passwortgeschützte Dateien.
const xmindEncryptedMessage =
    'Diese XMind-Datei ist mit einem Passwort geschützt. Areole kann '
    'verschlüsselte Maps nicht öffnen. In XMind das Passwort entfernen '
    '(Datei → Passwort festlegen → Passwort löschen), speichern und die '
    'Datei erneut öffnen.';

class XmindReader {
  XmindReader(this.bytes, {this.title});

  final Uint8List bytes;
  final String? title;
  final media = XmindMedia();
  final _boundaries = <Boundary>[];

  MindMap read() {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } on Object catch (e) {
      throw FormatException(
          'Die Datei ist kein gültiges XMind-Archiv (ZIP) – vielleicht ist sie '
          'beschädigt oder unvollständig übertragen ($e).');
    }
    final entries = <String, Uint8List>{
      for (final f in archive.files)
        if (f.isFile) f.name: f.readBytes() ?? Uint8List(0),
    };
    _checkEncryption(entries);

    final XmindPackage pkg;
    if (entries.containsKey('content.json')) {
      pkg = _modernPackage(entries);
    } else if (entries.containsKey('content.xml')) {
      pkg = legacyPackage(entries);
    } else {
      throw const FormatException(
          'In der Datei fehlt content.json – ist das wirklich eine XMind-Map?');
    }
    for (final e in pkg.resourcePaths.entries) {
      media.register(e.key, e.value);
    }
    if (pkg.sheets.isEmpty || jObj(pkg.sheets.first) == null) {
      throw const FormatException('Die XMind-Datei enthält kein Blatt.');
    }
    final sheet = jObj(pkg.sheets.first)!;
    final map = _sheet(sheet)
      ..package = pkg
      ..source = ForeignSource(xmindFormatId, sheet);
    if (pkg.legacy) {
      map.metadata
        ..author ??= pkg.legacyMeta['author']
        ..created ??= DateTime.tryParse(pkg.legacyMeta['created'] ?? '');
    }
    pkg.openNotes.addAll(openNotesOf(pkg, sheet));
    return map;
  }

  static void _checkEncryption(Map<String, Uint8List> entries) {
    final manifest = entries['manifest.json'];
    if (manifest != null) {
      final text = decodeText(manifest);
      if (text.contains('encryption-data') || text.contains('password-hint')) {
        throw UnsupportedFormatException(xmindEncryptedMessage);
      }
    }
    final xml = entries['META-INF/manifest.xml'];
    if (xml != null && decodeText(xml).contains('encryption-data')) {
      throw UnsupportedFormatException(xmindEncryptedMessage);
    }
  }

  XmindPackage _modernPackage(Map<String, Uint8List> entries) {
    Object? content;
    try {
      content = jsonDecode(decodeText(entries['content.json']!));
    } on FormatException {
      throw UnsupportedFormatException(
          'content.json der XMind-Datei ist kein gültiges JSON. Ist die Datei '
          'mit einem Passwort geschützt oder beschädigt? In XMind öffnen, ohne '
          'Passwort speichern und erneut versuchen.');
    }
    final sheets = content is List
        ? content
        : content is Map
            ? [content]
            : const [];
    Map<String, Object?>? json(String name) {
      final b = entries[name];
      if (b == null) return null;
      try {
        return jObj(jsonDecode(decodeText(b)));
      } on FormatException {
        return null;
      }
    }

    final pkg = XmindPackage(
      entries: entries,
      metadata: json('metadata.json'),
      manifest: json('manifest.json'),
      sheets: List.of(sheets),
    );
    registerResources(pkg, entries);
    return pkg;
  }

  // ------------------------------------------------------------ Blatt

  MindMap _sheet(Map<String, Object?> sheet) {
    final rootJson = jObj(sheet['rootTopic']) ?? {'id': newXmindId(), 'title': title ?? ''};
    final root = _topic(rootJson);
    final map = MindMap(root: root);
    final children = jObj(rootJson['children']);
    map.floatingTopics = [
      for (final d in jObjs(children?['detached'])) _topic(d, floating: true),
    ];
    map.relationships = [
      for (final r in jObjs(sheet['relationships'])) readNativeRelationship(r),
    ];
    map.boundaries = _boundaries;

    // Map-weite Werte: Titel des Blatts, Theme, dann Zusatzdaten.
    final theme = readNativeTheme(jObj(sheet['theme']));
    map
      ..backgroundColor = theme.background
      ..style = theme.style
      ..metadata.title = jStr(sheet['title']);
    final ext = areoleExtensionOf(sheet);
    if (ext != null) {
      final native = mapFields(map);
      applyMapFields(map, applyDelta(native, jObj(ext['map'])));
      final rels = jObj(ext['relationships']) ?? const {};
      map.relationships = [
        for (final r in map.relationships)
          if (jObj(rels[r.id]) case final d?)
            (relationshipFromFields(
                r.id, applyDelta(relationshipFields(r), d))
              ..source = r.source)
          else
            r,
      ];
    }
    return map;
  }

  /// [inherited] = Umrandungen `(i,i)`, die das Elternthema für diesen Zweig
  /// trägt.
  Topic _topic(Map<String, Object?> j,
      {bool floating = false,
      bool callout = false,
      List<Map<String, Object?>> inherited = const []}) {
    var t = readNativeTopic(j, media, floating: floating);
    final entries = boundaryEntries(j);
    var bounds = [
      for (final (i, b) in entries)
        if (i == null) boundaryOfJson(b, t.id),
      for (final b in inherited) boundaryOfJson(b, t.id),
    ];
    final ext = areoleExtensionOf(j);
    if (ext != null) {
      final native = topicFields(t, withChildren: callout, boundaries: bounds);
      final merged = applyDelta(native, ext);
      if (!identical(merged, native)) {
        final old = bounds;
        bounds = [];
        t = topicFromFields(t.id, merged, bounds);
        for (var i = 0; i < bounds.length && i < old.length; i++) {
          bounds[i].source = old[i].source;
        }
      }
    }
    t.source = ForeignSource(xmindFormatId, j);
    final children = jObj(j['children']);
    if (!callout) {
      final attached = jObjs(children?['attached']);
      t.children = [
        for (var i = 0; i < attached.length; i++)
          _topic(attached[i], inherited: [
            for (final (k, b) in entries)
              if (k == i) b,
          ]),
      ];
    }
    t.callouts = [
      for (final c in jObjs(children?['callout'])) _topic(c, callout: true),
    ];
    _boundaries.addAll(bounds);
    return t;
  }
}

/// Was beim Öffnen als Hinweis erscheinen soll: Teile von Blatt 1, die
/// Areole nicht darstellt (sie bleiben beim Speichern erhalten), und weitere
/// Blätter.
List<String> openNotesOf(XmindPackage pkg, Map<String, Object?> sheet) {
  var summaries = 0, partial = 0, latex = 0, audio = 0, structures = 0;
  void walk(Map<String, Object?> t) {
    summaries += jObjs(t['summaries']).length;
    partial += jObjs(t['boundaries']).where((b) => isPartialRange(b['range'])).length;
    for (final e in jObjs(t['extensions'])) {
      if (e['provider'] == 'org.xmind.ui.mathJax') latex++;
      if (e['provider'] == 'org.xmind.ui.audionotes') audio++;
    }
    final sc = jStr(t['structureClass']);
    if (sc != null && layoutOfStructure(sc) == TopicLayout.inherit) structures++;
    final c = jObj(t['children']);
    for (final k in ['attached', 'detached', 'callout']) {
      jObjs(c?[k]).forEach(walk);
    }
  }

  final root = jObj(sheet['rootTopic']);
  if (root != null) walk(root);
  String n(int count, String one, String many) => '$count ${count == 1 ? one : many}';
  // „… bleibt/bleiben erhalten, wird/werden aber nicht <shown>".
  String kept(int count, String one, String many, [String shown = 'angezeigt']) =>
      '${n(count, one, many)} ${count == 1 ? 'bleibt' : 'bleiben'} erhalten, '
      '${count == 1 ? 'wird' : 'werden'} aber nicht $shown';
  return [
    if (pkg.hiddenSheets > 0)
      '${n(pkg.hiddenSheets, 'weiteres Blatt', 'weitere Blätter')} (Areole zeigt Blatt 1)',
    if (summaries > 0) kept(summaries, 'Zusammenfassung', 'Zusammenfassungen'),
    if (partial > 0)
      kept(partial, 'Umrandung über mehrere Zweige', 'Umrandungen über mehrere Zweige'),
    if (structures > 0)
      '${n(structures, 'Struktur ohne Areole-Gegenstück (z. B. Fischgräte)', 'Strukturen ohne Areole-Gegenstück (z. B. Fischgräte)')} '
          '${structures == 1 ? 'bleibt' : 'bleiben'} erhalten, Areole zeigt sie als Map',
    if (latex > 0) kept(latex, 'LaTeX-Formel', 'LaTeX-Formeln'),
    if (audio > 0) kept(audio, 'Audio-Notiz', 'Audio-Notizen', 'abgespielt'),
    if (pkg.legacy) 'Altes XMind-8-Format – gespeichert wird im aktuellen Format',
  ];
}
