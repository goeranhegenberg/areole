// Zusammenfassungen, Kommentare und eigene Symbole in der .mmap.
//
// `struktur_ref17.mmap` hat Referenz 17.1.178 selbst per COM erzeugt
// (Zusammenfassung rechts mit zwei Unterzweigen, links ohne, Kommentare,
// eigene Symbole am Zweig und in der Markierungsliste, Verbindungen zur
// Zusammenfassung und zur Umrandung).

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart' show getCrc32;
import 'package:areole/format/mmap/mmap_annotations.dart';
import 'package:areole/format/mmap/mmap_ids.dart';
import 'package:areole/format/mmap/mmap_package.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/format/model_compare.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';

import 'format_test_utils.dart';

final _fixture = File('test/fixtures/struktur2/struktur_ref17.mmap');

Topic _byText(MindMap m, String text) =>
    m.allTopics.firstWhere((t) => t.text == text);

/// 16×16-PNG (blau) für neue eigene Symbole.
Uint8List _png() => base64.decode(
  'iVBORw0KGgoAAAANSUhEUgAAABAAAAAQCAYAAAAf8/9hAAAAGUlEQVR4nGNQKLjwnxLMMGrAqAGjBgwXAwDFsV8fzFMzQwAAAABJRU5ErkJggg==',
);

void main() {
  late final Uint8List original = _fixture.readAsBytesSync();

  test('liest Zusammenfassungen samt Unterzweigen', () {
    final m = MmapReader.read(original);
    final right = m.boundaries.firstWhere((b) => b.summary?.text == 'Fazit A');
    expect(right.shape, BoundaryShape.summaryArc);
    expect(right.id, isNotNull);
    expect(right.summary!.children.map((c) => c.text), [
      'Fazit Detail 1',
      'Fazit Detail 2',
    ]);
    final left = m.boundaries.firstWhere((b) => b.summary?.text == 'Fazit L');
    expect(left.shape, BoundaryShape.summaryElbow);
    // Zusammenfassungen gehören zu allen Zweigen der Map.
    expect(m.findById(right.summary!.id), same(right.summary));
    expect(m.summaryOwner(right.summary!), same(right));
    // Verbindungen von/zu der Zusammenfassung und zur Umrandung.
    final grouped = m.boundaries.firstWhere((b) => b.summary == null);
    expect(
      m.relationships.where((r) => r.toId == right.summary!.id),
      hasLength(1),
    );
    expect(
      m.relationships.where((r) => r.fromId == right.summary!.id),
      hasLength(1),
    );
    expect(m.relationships.where((r) => r.toId == grouped.id), hasLength(1));
  });

  test('liest Kommentare und eigene Symbole', () {
    final m = MmapReader.read(original);
    final k = _byText(m, 'Kommentiert');
    expect(k.comments.map((c) => '${c.author}: ${c.text}'), [
      'Anna Prüfer: Stimmt das so?',
      'Bernd: Ja, geprüft.',
    ]);
    expect(k.comments.first.dateTime, DateTime(2026, 11, 2, 9, 30));
    final s = _byText(m, 'Eigene Symbole');
    expect(s.icons, hasLength(2));
    expect(isCustomIcon(s.icons[1]), isTrue);
    final sig = customIconSignature(s.icons[1]);
    final png = m.customIcons[sig]!;
    expect(png.sublist(1, 4), utf8.encode('PNG'));
    // Signatur = CRC-32 der Bilddaten (wie die Referenz).
    expect(customIconSignatureFor(png), sig);
    expect(
      customIconEntryName(sig),
      'ico/${getCrc32(png).toRadixString(16).toUpperCase().padLeft(8, '0')}'
      '-0000-0000-0000-000000000000.ico',
    );
    // Markierungsliste mit eigenem Symbol.
    final group = m.markerList!.groups.firstWhere((g) => g.name == 'Eigene');
    expect(group.markers.first.urn, customIconKey(sig));
    expect(group.markers.first.name, 'Grüner Punkt');
  });

  test('unverändert gespeichert: XML und ZIP gleich', () {
    final m = MmapReader.read(original);
    final written = MmapWriter.write(m);
    expect(diffMaps(m, MmapReader.read(written)), isEmpty);
    final diff = canonicalDiff(
      documentXmlOf(original),
      documentXmlOf(written),
      ignore: {'DateTimeStamps@LastModified'},
    );
    expect(diff, isEmpty, reason: diff.join('\n'));
    final a = MmapPackage.decode(original), b = MmapPackage.decode(written);
    expect(b.entries.map((e) => e.name), a.entries.map((e) => e.name));
  });

  test('bearbeiten → schreiben → lesen', () {
    final m = MmapReader.read(original);
    final right = m.boundaries.firstWhere((b) => b.summary?.text == 'Fazit A');
    right.summary!
      ..text = 'Fazit A neu'
      ..children.add(Topic(id: newMmapId(), text: 'Fazit Detail 3'));
    final k = _byText(m, 'Kommentiert');
    k.comments.add(
      TopicComment(
        text: 'Antwort mit <&>',
        author: 'Göran',
        dateTime: DateTime(2026, 11, 19, 8),
      ),
    );
    // Neue Zusammenfassung an der gruppierenden Umrandung (wird zur Klammer).
    final grouped = m.boundaries.firstWhere((b) => b.summary == null);
    grouped
      ..shape = BoundaryShape.summaryCurve
      ..summary = Topic(id: newMmapId(), text: 'Neu zusammengefasst');
    // Neues eigenes Symbol am Zweig.
    final png = _png();
    final sig = customIconSignatureFor(png);
    m.customIcons[sig] = png;
    _byText(m, 'Rahmen-Zweig').icons.add(customIconKey(sig));

    final bytes = MmapWriter.write(m);
    final m2 = MmapReader.read(bytes);
    expect(diffMaps(m, m2), isEmpty);
    final r2 = m2.boundaries.firstWhere(
      (b) => b.summary?.text == 'Fazit A neu',
    );
    expect(r2.summary!.children.last.text, 'Fazit Detail 3');
    expect(_byText(m2, 'Kommentiert').comments.last.text, 'Antwort mit <&>');
    expect(
      m2.boundaries.where((b) => b.summary?.text == 'Neu zusammengefasst'),
      hasLength(1),
    );
    expect(_byText(m2, 'Rahmen-Zweig').icons, [customIconKey(sig)]);
    expect(m2.customIcons[sig], png);
    final pkg = MmapPackage.decode(bytes);
    final entry = pkg.entry(customIconEntryName(sig))!;
    expect(entry.bytes, png);
    expect(entry.comment, 'mmarch://${customIconEntryName(sig)}');
    final xml = documentXmlOf(bytes);
    expect(
      xml,
      contains(
        '<ap:Comment Text="Antwort mit &lt;&amp;>" '
        'DateTime="2026-11-19T08:00:00" AuthorName="Göran" AuthorEmail=""/>',
      ),
    );
    expect(xml, contains('xsi:type="ap:CustomIcon" IconSignature="$sig"'));
  });

  test('eigenes Symbol in der Markierungsliste anlegen', () {
    final m = MmapReader.read(original);
    final png = _png();
    final sig = customIconSignatureFor(png);
    m.customIcons[sig] = png;
    m.markerList!.groups.first.markers.add(
      IconMarkerDef(urn: customIconKey(sig), name: 'Blau', id: newMmapId()),
    );
    final bytes = MmapWriter.write(m);
    final m2 = MmapReader.read(bytes);
    expect(m2.markerList!.groups.first.markers.last.urn, customIconKey(sig));
    expect(m2.customIcons[sig], png);
    expect(documentXmlOf(bytes), contains('xsi:type="ap:CustomIconMarker"'));
  });
}
