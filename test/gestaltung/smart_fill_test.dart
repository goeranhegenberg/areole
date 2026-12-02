// Smart Fill wie die Referenz 17: Regeln lesen/schreiben (ap:ConditionalRules),
// auswerten (letzte erfüllte gewinnt, nur Zahlen) und zeichnen.

import 'dart:io';

import 'package:areole/format/mmap/mmap_ids.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_template.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/model/mind_map.dart';
import 'package:areole/render/map_image.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/test_fonts.dart';

const _shots = bool.fromEnvironment('SHOTS');

Topic _item(String text, String gewicht) => Topic(id: newMmapId(), text: text)
  ..properties.add(CustomProperty(name: 'Gewicht', value: gewicht, type: 'number'));

List<SmartFillRule> _ampel() => [
      SmartFillRule(
          property: 'Gewicht', op: SmartFillOp.less, value: 1, color: 0xffabe595),
      SmartFillRule(
          property: 'Gewicht',
          op: SmartFillOp.greaterOrEqual,
          value: 1,
          color: 0xfffff8db),
      SmartFillRule(
          property: 'Gewicht', op: SmartFillOp.greater, value: 2.5, color: 0xffffcccc),
    ];

MindMap _map() {
  final m = MmapTemplate.newMap(rootText: 'Rucksack');
  for (final (n, g) in [('Zelt', '3.2'), ('Kocher', '1.25'), ('Socken', '0.2')]) {
    m.root.children.add(_item(n, g)..smartFill = _ampel());
  }
  return m;
}

void main() {
  setUpAll(loadAppFonts);

  test('Formeltext wie die Referenz und Auswertung', () {
    final m = _map();
    final zelt = m.root.children[0], kocher = m.root.children[1];
    final socken = m.root.children[2];
    expect(_ampel()[2].formulaText, '[Gewicht]>2.5');
    expect(_ampel()[1].formulaText, '[Gewicht]>=1');
    // Zelt erfüllt 2 und 3 → die letzte gewinnt.
    expect(smartFillColor(zelt), 0xffffcccc);
    expect(smartFillColor(kocher), 0xfffff8db);
    expect(effectiveFill(socken), 0xffabe595);
    // Ohne Wert keine Farbe, manuelle Farbe bleibt.
    socken
      ..properties.clear()
      ..fillColor = 0xff123456;
    expect(effectiveFill(socken), 0xff123456);
  });

  test('Zahlen mit Tausenderpunkt und Währung zählen, Ja/Nein und Text nicht',
      () {
    final rule = SmartFillRule(
        property: 'Preis', op: SmartFillOp.greater, value: 1000, color: 1);
    Topic with_(String value, String type) => Topic(id: newMmapId())
      ..properties.add(CustomProperty(name: 'Preis', value: value, type: type));
    expect(rule.valueOf(with_('1.234,50 €', 'currency')), 1234.5);
    expect(rule.valueOf(with_('2.000', 'number')), 2);
    expect(rule.valueOf(with_('true', 'boolean')), isNull);
    expect(rule.valueOf(with_('Raum 1200', 'text')), isNull);
    expect(rule.valueOf(with_('1200', 'text')), 1200);
  });

  test('Regeln überstehen die .mmap-Runde, Fremdtext bleibt erhalten', () {
    final m = _map();
    m.root.children[1].smartFill.add(SmartFillRule.raw('[Laden]=="x"', 0xff00ff00));
    final xml = MmapWriter.writeDocumentXml(m);
    expect(xml, contains('<ap:ConditionalRule FormulaText="[Gewicht]&lt;1" '
        'FormulaVersion="2" TargetTopicFillColor="ffabe595"/>'));
    final back = MmapReader.read(MmapWriter.write(m));
    final k = back.root.children[1];
    expect(k.smartFill.length, 4);
    expect(k.smartFill[2].op, SmartFillOp.greater);
    expect(k.smartFill[2].value, 2.5);
    expect(k.smartFill[3].understood, isFalse);
    expect(k.smartFill[3].formulaText, '[Laden]=="x"');
    // Unverändert = gleiches XML.
    expect(MmapWriter.writeDocumentXml(back),
        MmapWriter.writeDocumentXml(MmapReader.read(MmapWriter.write(back))));
    // Entfernen löscht das Element.
    k.smartFill.clear();
    expect(MmapWriter.writeDocumentXml(back).split('ConditionalRules').length,
        1 + 2 * 2);
  });

  testWidgets('Bild: Smart Fill als Ampel', (tester) async {
    if (!_shots) return;
    await tester.runAsync(() async {
      final png = await renderMapPng(_map(),
          maxSize: const Size(1200, 600), pixelRatio: 2);
      final f = File('build/shots/gestaltung_smartfill.png');
      await f.parent.create(recursive: true);
      await f.writeAsBytes(png);
    });
  });
}
