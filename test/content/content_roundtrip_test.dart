// Jede Inhalts-Funktion übersteht eine .mmap-Runde: im Dokument bearbeiten
// (wie die App: MapDocument + ContentActions) → MmapWriter → MmapReader.

import 'dart:ui' as ui;

import 'package:areole/canvas/inline_rich_editor.dart';
import 'package:areole/document/map_document.dart';
import 'package:areole/document/styled_text.dart';
import 'package:areole/features/content/content_actions.dart';
import 'package:areole/features/content/content_store.dart';
import 'package:areole/features/content/link_target.dart';
import 'package:areole/features/content/notes/note_codec.dart';
import 'package:areole/format/mmap/format_ids.dart';
import 'package:areole/format/mmap/mmap_package.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/format/model_compare.dart';
import 'package:areole/layout/text_measurer.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../format/format_test_utils.dart';

const fixture = '2016_Bildungscamp_Zella-Mehlis_zwei Wochen.mmap';

Topic firstLeaf(Topic t) =>
    t.children.isEmpty ? t : firstLeaf(t.children.first);

/// Schreibt und liest die Map neu (wie Speichern + Öffnen).
(MindMap, Uint8List) roundTrip(MindMap m) {
  final bytes = MmapWriter.write(m);
  return (MmapReader.read(bytes), bytes);
}

MapDocument openFixture() {
  final doc = MapDocument(map: MmapReader.read(fixtureBytes(fixture)));
  return doc;
}

Future<Uint8List> pngBytes(int w, int h) async {
  final rec = ui.PictureRecorder();
  final canvas = ui.Canvas(rec);
  canvas.drawRect(
    ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
    ui.Paint()..color = const ui.Color(0xFF009FE3),
  );
  final img = await rec.endRecording().toImage(w, h);
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Notiz mit Formaten, Liste und unbekannter Tabelle', () {
    final doc = openFixture();
    final t = firstLeaf(doc.map.root);
    const table = '<table><tr><td>Zelt</td><td>2,1 kg</td></tr></table>';
    final c = parseNote('<html xmlns="$kXhtmlNs"><p>Vorher</p>$table</html>');
    c
      ..text = 'Bitte einpacken\n• Zelt\n• Plane\n${c.text.split('\n')[1]}'
      ..lines = [NoteLine(), NoteLine(), NoteLine(), c.lines[1]]
      ..spans = const [
        AttrSpan(0, 5, TextAttrs(bold: true)),
        AttrSpan(18, 22, TextAttrs(color: 0xffd93025, sizePt: 12)),
      ];
    final xhtml = encodeNote(c)!;
    ContentActions.setNote(doc, t.id, xhtml);
    expect(doc.dirty, isTrue);
    expect(doc.canUndo, isTrue);

    final (back, _) = roundTrip(doc.map);
    final note = back.findById(t.id)!.notesXhtml!;
    expect(note, contains(table));
    final parsed = parseNote(note);
    expect(parsed.text, c.text);
    expect(parsed.spans, c.spans);
    expect(diffMaps(doc.map, back), isEmpty);

    // Entfernen schreibt keine NotesGroup mehr.
    ContentActions.setNote(doc, t.id, null);
    final (gone, _) = roundTrip(doc.map);
    expect(gone.findById(t.id)!.notesXhtml, isNull);
  }, skip: packlistenSkip);

  test('Link: Webadresse, Datei relativ, Zweig in dieser Map, E-Mail', () {
    final doc = openFixture();
    final a = doc.map.root.children[0];
    final b = doc.map.root.children[1];
    doc.select(a.id);

    ContentActions.setLink(
      doc,
      Hyperlink(url: LinkTarget.normalizeWeb('intsode.com'), absolute: true),
    );
    var (back, _) = roundTrip(doc.map);
    expect(back.findById(a.id)!.hyperlink!.url, 'https://intsode.com');
    expect(back.findById(a.id)!.hyperlink!.absolute, isTrue);

    // Pfade im Stil des Systems (Windows: D:\..., Linux: /...).
    final root = p.join(p.rootPrefix(p.current), 'Allgemein', 'Packlisten');
    final (rel, abs) = LinkTarget.storePath(
      p.join(root, 'Listen', 'Zelt.pdf'),
      mapPath: p.join(root, '2016.mmap'),
      relative: true,
    );
    expect((rel, abs), (p.join('Listen', 'Zelt.pdf'), false));
    ContentActions.setLink(doc, Hyperlink(url: rel, absolute: abs));
    (back, _) = roundTrip(doc.map);
    expect(back.findById(a.id)!.hyperlink!.url, p.join('Listen', 'Zelt.pdf'));
    expect(back.findById(a.id)!.hyperlink!.absolute, isFalse);

    ContentActions.setLink(
      doc,
      Hyperlink(url: LinkTarget.topicUrl(b.id), absolute: false),
    );
    final Uint8List bytes;
    (back, bytes) = roundTrip(doc.map);
    final url = back.findById(a.id)!.hyperlink!.url;
    // Format wie in Referenz 17 (per COM erzeugt).
    expect(
      documentXmlOf(bytes),
      contains(
        "Url=\"#xpointer(/descendant-or-self::ap:Topic[@OId='${b.id}'])\"",
      ),
    );
    expect(LinkTarget.topicIdOf(url), b.id);
    expect(
      LinkTarget.describe(back.findById(a.id)!.hyperlink!, back),
      '„${b.text}"',
    );

    ContentActions.setLink(
      doc,
      Hyperlink(
        url: LinkTarget.mailto('info@intsode.com', subject: 'Packliste 2026'),
      ),
    );
    (back, _) = roundTrip(doc.map);
    final (addr, subj) = LinkTarget.parseMailto(
      back.findById(a.id)!.hyperlink!.url,
    );
    expect((addr, subj), ('info@intsode.com', 'Packliste 2026'));

    ContentActions.setLink(doc, null);
    (back, _) = roundTrip(doc.map);
    expect(back.findById(a.id)!.hyperlink, isNull);
  }, skip: packlistenSkip);

  test('Relativer Link aus einer Windows-Datei gilt auch unter Linux', () {
    final mapPath = p.join(p.rootPrefix(p.current), 'Ablage', '2016.mmap');
    final resolved = LinkTarget.resolvePath(
      ['Listen', 'Zelt.pdf'].join(r'\'),
      mapPath: mapPath,
    );
    expect(resolved, p.join(p.dirname(mapPath), 'Listen', 'Zelt.pdf'));
  });

  test('Anhänge: eingebettet als bin/, Bytes gleich, Entfernen räumt auf', () {
    final doc = openFixture();
    final t = firstLeaf(doc.map.root);
    final pdf = Uint8List.fromList(List.generate(3000, (i) => i % 251));
    final txt = Uint8List.fromList('Zelt, Plane, Heringe'.codeUnits);
    ContentActions.addAttachments(doc, t.id, [
      ('liste.pdf', pdf),
      ('notiz.txt', txt),
    ]);

    var (back, bytes) = roundTrip(doc.map);
    final atts = back.findById(t.id)!.attachments;
    expect(atts.map((a) => a.name), ['liste.pdf', 'notiz.txt']);
    expect(ContentStore.binBytes(back, atts[0].binId), pdf);
    expect(ContentStore.binBytes(back, atts[1].binId), txt);
    final pkg = MmapPackage.decode(bytes);
    expect(pkg.binIds, containsAll([atts[0].binId, atts[1].binId]));

    ContentActions.renameAttachment(doc, t.id, 1, 'packliste.txt');
    ContentActions.removeAttachment(doc, t.id, 0);
    (back, bytes) = roundTrip(doc.map);
    expect(back.findById(t.id)!.attachments.single.name, 'packliste.txt');
    expect(MmapPackage.decode(bytes).binIds, isNot(contains(atts[0].binId)));
  }, skip: packlistenSkip);

  test('Neue Map ohne Datei: Anhang bekommt ein Paket und bleibt erhalten', () {
    final doc = MapDocument.blank();
    final root = doc.map.root;
    expect(doc.map.package, isNull);
    ContentActions.addAttachments(doc, root.id, [
      ('a.bin', Uint8List.fromList([1, 2, 3])),
    ]);
    expect(doc.map.package, isA<MmapPackage>());
    final (back, _) = roundTrip(doc.map);
    final a = back.root.attachments.single;
    expect(ContentStore.binBytes(back, a.binId), [1, 2, 3]);
    expect(back.root.text, 'Hauptthema');
  });

  testWidgets('Bild am Zweig: bin, Größe in mm, Lage zum Text', (tester) async {
    final doc = openFixture();
    final t = firstLeaf(doc.map.root);
    final png = (await tester.runAsync(() => pngBytes(96, 48)))!;
    final ok = (await tester.runAsync(
      () => ContentActions.setImage(doc, t.id, png),
    ))!;
    expect(ok, isTrue);
    // 96 px bei 96 dpi = 25,4 mm.
    expect(t.image!.width, closeTo(25.4, 0.01));
    expect(t.image!.height, closeTo(12.7, 0.01));
    doc.select(t.id);
    ContentActions.setImagePosition(doc, ImagePosition.above);
    ContentActions.setImageWidth(doc, t.id, 40);

    var (back, bytes) = roundTrip(doc.map);
    final img = back.findById(t.id)!.image!;
    expect(ContentStore.binBytes(back, img.binId), png);
    expect(img.width, 40);
    expect(img.height, 20);
    expect(back.findById(t.id)!.imagePosition, ImagePosition.above);
    expect(
      documentXmlOf(bytes),
      contains('TopicTextAndImagePosition="${kUrn}TextBottomImageTop"'),
    );

    ContentActions.setImagePosition(doc, null);
    ContentActions.removeImage(doc);
    (back, bytes) = roundTrip(doc.map);
    expect(back.findById(t.id)!.image, isNull);
    expect(back.findById(t.id)!.imagePosition, isNull);
    expect(MmapPackage.decode(bytes).binIds, isNot(contains(img.binId)));
  }, skip: packlistenSkip != null);

  test('Tags und Eigenschaften aller Typen', () {
    final doc = openFixture();
    final a = doc.map.root.children[0], b = doc.map.root.children[1];
    doc.setSelection([a.id, b.id]);
    ContentActions.addTag(doc, '#Göran');
    ContentActions.addTag(doc, 'Packen');
    doc.select(a.id);
    ContentActions.removeTag(doc, 'Packen');
    ContentActions.setProperty(doc, 'Gewicht', '1.25', type: 'number');
    ContentActions.setProperty(doc, 'Preis', '19.9', type: 'currency');
    ContentActions.setProperty(
      doc,
      'Kaufdatum',
      '2026-11-02T00:00:00',
      type: 'date',
    );
    ContentActions.setProperty(doc, 'Gepackt', 'true', type: 'boolean');
    ContentActions.setProperty(doc, 'Laden', 'Globetrotter');
    ContentActions.renameProperty(doc, a.id, 'Laden', 'Geschäft');

    final (back, _) = roundTrip(doc.map);
    expect(back.findById(a.id)!.tags, ['Göran']);
    expect(back.findById(b.id)!.tags, ['Göran', 'Packen']);
    final props = {
      for (final p in back.findById(a.id)!.properties)
        p.name: (p.type, p.value),
    };
    expect(props['Gewicht'], ('number', '1.25'));
    expect(props['Preis'], ('currency', '19.9'));
    expect(props['Kaufdatum']!.$1, 'date');
    expect(DateTime.parse(props['Kaufdatum']!.$2), DateTime(2026, 11, 2));
    expect(props['Gepackt'], ('boolean', 'true'));
    expect(props['Geschäft'], ('text', 'Globetrotter'));
    expect(ContentActions.allTags(back), ['Göran', 'Packen']);
  }, skip: packlistenSkip);

  test('Zeichenformat pro Wort (FontRange, To inklusiv)', () {
    final doc = openFixture();
    final t = firstLeaf(doc.map.root);
    doc.setText(t.id, 'Zelt und Plane');
    final c = TopicTextController(
      text: t.text,
      ranges: t.fontRanges,
      spec: const TopicTextStyle(fontSize: 14),
    )..selection = const TextSelection(baseOffset: 0, extentOffset: 4);
    c.toggle(TextToggle.bold);
    c.selection = const TextSelection.collapsed(offset: 11);
    c
      ..toggle(TextToggle.italic)
      ..setColor(0xffd93025)
      ..setSize(14);
    expect(c.isActive(TextToggle.italic), isTrue);
    doc.mutate('Zeichenformat', () => t.fontRanges = c.fontRanges);

    final (back, bytes) = roundTrip(doc.map);
    final r = back.findById(t.id)!.fontRanges;
    expect(r.map((x) => '${x.from}-${x.to}'), ['0-3', '9-13']);
    expect(r[0].font.bold, isTrue);
    expect(
      (r[1].font.italic, r[1].font.color, r[1].font.size),
      (true, 0xffd93025, 14),
    );
    expect(documentXmlOf(bytes), contains('From="9" To="13"'));

    // Tippen verschiebt die Formate mit; am Textanfang gilt das Format des
    // folgenden Zeichens (wie in Textverarbeitungen).
    c.value = const TextEditingValue(
      text: 'Großes Zelt und Plane',
      selection: TextSelection.collapsed(offset: 7),
    );
    expect(c.fontRanges.map((x) => '${x.from}-${x.to}'), ['0-10', '16-20']);
  }, skip: packlistenSkip);

  test(
    'Fixture mit FontRanges der Referenz bleibt beim Lesen/Schreiben gleich',
    () {
      final m = MmapReader.read(fixtureBytes(fixture));
      final withRanges = m.allTopics.where((t) => t.fontRanges.isNotEmpty);
      for (final t in withRanges) {
        final spans = spansFromFontRanges(t.fontRanges, t.text.length);
        expect(
          fontRangesEqual(fontRangesFromSpans(spans), t.fontRanges),
          isTrue,
        );
      }
    },
    skip: packlistenSkip,
  );
}
