// Map-Berechnungen: Formel-Parser (.mmap-Dateiformat + deutsche
// Eingabe), Auswertung über Bereiche, Packlisten-Fall „Gesamtgewicht je Ast",
// Undo und .mmap-Runde (ap:TopicFormulas, IsFormulaTarget) – auch mit den
// Formeln der installierten Map-Teile der Referenz.

import 'dart:io';

import 'package:areole/document/map_document.dart';
import 'package:areole/features/formulas/formula_actions.dart';
import 'package:areole/features/formulas/formula_engine.dart';
import 'package:areole/format/mmap/mmap_package.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/format/mmap/mmap_xml.dart';
import 'package:areole/layout/property_card.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

import '../format/format_test_utils.dart';

Topic _t(String text, {Map<String, String> props = const {}}) =>
    Topic(id: 'id-$text', text: text)
      ..properties = [
        for (final e in props.entries)
          CustomProperty(name: e.key, value: e.value, type: 'number'),
      ];

void main() {
  group('Parser', () {
    test('.mmap-Dateiformat bleibt Zeichen für Zeichen gleich', () {
      for (final s in [
        '[Gesamtkosten]=SUM(Descendants[Kosten])',
        '[Monatlicher Durchschnitt]=AVERAGE(Descendants[Betrag])',
        '[Zahl der Transaktionen]=COUNT(Descendants[Betrag])',
        '[Gewicht]=SUM(Children[Gewicht])',
        '[Preis]=[Netto]*1.19',
        '[x]=3*(5+2)+10*(2+2)',
        '[y]=2^3^2',
        '[w]=1-(2-3)',
      ]) {
        expect(Formula.parse(s).toText(), s);
      }
    });

    test('deutsche Eingabe wird ins Dateiformat übersetzt', () {
      final f = Formula.parse(
        '= SUMME(Nachfolger[Gewicht]; Untergeordnet[Extra]) * 1,5',
        target: 'Gesamt',
      );
      expect(
        f.toText(),
        '[Gesamt]=SUM(Descendants[Gewicht],Children[Extra])*1.5',
      );
      expect(
        Formula.exprText(f.expression, german: true),
        'SUMME(Nachfolger[Gewicht]; Untergeordnet[Extra])*1,5',
      );
      expect(f.inputs, {'Gewicht', 'Extra'});
    });

    test('verständliche Fehler', () {
      expect(
        () => Formula.parse('[a]=SUMME(Nachfolger[b]'),
        throwsA(isA<FormulaException>().having(
          (e) => e.message,
          'message',
          contains(')'),
        )),
      );
      expect(() => Formula.parse('=1+'), throwsA(isA<FormulaException>()));
      expect(
        () => Formula.parse('[a]=Kaffee[b]'),
        throwsA(isA<FormulaException>().having(
          (e) => e.message,
          'message',
          contains('weder Funktion'),
        )),
      );
      expect(() => Formula.parse('[a]='), throwsA(isA<FormulaException>()));
    });
  });

  group('Auswertung', () {
    late MindMap map;
    late Topic root, a, b, a1, a2, b1;
    setUp(() {
      a1 = _t('a1', props: {'Gewicht': '0.5', 'Menge': '2'});
      a2 = _t('a2', props: {'Gewicht': '1,25'});
      b1 = _t('b1', props: {'Gewicht': '3'});
      a = _t('a')..children = [a1, a2];
      b = _t('b')..children = [b1];
      root = _t('root')..children = [a, b];
      map = MindMap(root: root);
    });

    test('Summe, Mittelwert, Anzahl, Min, Max über Bereiche', () {
      final e = FormulaEngine(map);
      double? eval(Topic t, String s) =>
          e.preview(t, Formula.parse(s, target: '_'));
      expect(eval(root, 'SUM(Descendants[Gewicht])'), 4.75);
      expect(eval(a, 'SUM(Children[Gewicht])'), 1.75);
      expect(eval(root, 'COUNT(Descendants[Gewicht])'), 3);
      expect(eval(root, 'AVERAGE(Descendants[Gewicht])'), closeTo(4.75 / 3, 1e-9));
      expect(eval(root, 'MIN(Descendants[Gewicht])'), 0.5);
      expect(eval(root, 'MAX(Descendants[Gewicht])'), 3);
      expect(eval(a1, '[Gewicht]*[Menge]'), 1);
      expect(eval(a1, 'Parent[Gewicht]+1'), 1); // Elternteil ohne Wert = 0
      expect(eval(a1, 'SUM(Siblings[Gewicht])'), 1.25);
      expect(eval(b1, 'SUM(Ancestors[Gewicht])'), 0);
      expect(eval(a, 'SUM(MapTopics[Menge])'), 2);
    });

    test('Zwischensummen je Ebene (Packliste) und Zirkelbezug', () {
      final doc = MapDocument(map: map);
      final n = FormulaActions.applyBranchRollup(doc, root.id, 'Gewicht');
      expect(n, 3); // root, a, b
      String v(String text) => doc.map.allTopics
          .firstWhere((t) => t.text == text)
          .properties
          .firstWhere((p) => p.name == 'Gewicht')
          .value;
      expect(v('a'), '1.75');
      expect(v('b'), '3');
      expect(v('root'), '4.75');
      // Blatt ändern → Summe wandert mit (Wächter rechnet bei jeder Änderung).
      FormulaActions.setInputValue(doc, ['id-b1'], 'Gewicht', '4');
      expect(v('root'), '5.75');
      // Anzeige am Zweig: berechnet + deutsch formatiert.
      final card = propertyCardLines(doc.map.allTopics.firstWhere((t) => t.text == 'root'));
      expect(card.single.computed, isTrue);
      expect(card.single.value, '5,75');
      // Undo nimmt Wert, dann Formeln zurück.
      doc.undo();
      expect(v('root'), '4.75');
      doc.undo();
      expect(doc.map.root.formulas, isEmpty);

      final c = _t('c', props: {});
      c.formulas = ['[x]=[x]+1'];
      final r = FormulaEngine.recalculate(MindMap(root: c));
      expect(r.errors.values.single, contains('Zirkelbezug'));
    });

    test('ausgeblendete Zweige zählen nicht mit (wie die Referenz)', () {
      a2.hidden = true;
      final e = FormulaEngine(map);
      expect(
        e.preview(root, Formula.parse('SUM(Descendants[Gewicht])', target: '_')),
        3.5,
      );
    });

    test('deutsche Zahlenanzeige', () {
      expect(formatGermanNumber(1234.5), '1.234,5');
      expect(formatGermanNumber(0.25), '0,25');
      expect(formatGermanNumber(-3), '−3');
      expect(formatGermanNumber(1000000), '1.000.000');
      expect(
        formatPropertyValue(
          CustomProperty(name: 'Preis', value: '12.5', type: 'currency'),
        ),
        '12,50 €',
      );
    });
  });

  group('.mmap-Runde', () {
    test('Packliste: Gesamtgewicht je Ast übersteht Speichern und Lesen', () {
      final map = MmapReader.read(fixtureBytes('2020_Island.mmap'));
      final doc = MapDocument(map: map);
      final branch = map.root.children.firstWhere(
        (t) => t.children.isNotEmpty,
      );
      final leaves = <Topic>[];
      void collect(Topic t) {
        if (t.children.isEmpty) {
          leaves.add(t);
        } else {
          t.children.forEach(collect);
        }
      }

      collect(branch);
      FormulaActions.setInputValue(
        doc,
        leaves.map((t) => t.id),
        'Gewicht',
        '0.25',
      );
      FormulaActions.applyBranchRollup(doc, branch.id, 'Gewicht');
      final expected = formatFormulaNumber(leaves.length * 0.25);
      expect(
        doc.map.findById(branch.id)!.properties
            .firstWhere((p) => p.name == 'Gewicht')
            .value,
        expected,
      );

      final bytes = MmapWriter.write(doc.map);
      final back = MmapReader.read(bytes);
      final b = back.findById(branch.id)!;
      expect(b.formulas, ['[Gewicht]=SUM(Children[Gewicht])']);
      expect(b.properties.firstWhere((p) => p.name == 'Gewicht').value, expected);

      // XML wie die Referenz: TopicFormulas + Ziel als IsFormulaTarget/ReadOnly,
      // Eingabe-Eigenschaften nicht.
      final xml = MmapPackage.decode(bytes).document;
      final topicEl = xml.rootElement.descendants.whereType<XmlElement>().firstWhere(
        (e) =>
            e.name.local == 'Topic' &&
            e.name.namespaceUri == apNs &&
            e.getAttribute('OId') == branch.id,
      );
      final formula = apPath(topicEl, ['TopicFormulas', 'Formula'])!;
      expect(formula.getAttribute('FormulaVersion'), '2');
      final prop = apPath(topicEl, [
        'BusinessDataGroup',
        'CustomPropertiesBusinessData',
        'CustomPropertyGroup',
        'CustomProperty',
      ])!;
      expect(prop.getAttribute('IsFormulaTarget'), 'true');
      expect(prop.getAttribute('ReadOnly'), 'true');
      final leafEl = xml.rootElement.descendants.whereType<XmlElement>().firstWhere(
        (e) => e.name.local == 'Topic' && e.getAttribute('OId') == leaves.first.id,
      );
      expect(
        apPath(leafEl, [
          'BusinessDataGroup',
          'CustomPropertiesBusinessData',
          'CustomPropertyGroup',
          'CustomProperty',
        ])!.getAttribute('IsFormulaTarget'),
        'false',
      );

      // Formel entfernen → Element und Kennzeichnung verschwinden.
      final doc2 = MapDocument(map: back);
      FormulaActions.removeFormula(doc2, branch.id, 'Gewicht');
      final again = MmapReader.read(MmapWriter.write(doc2.map));
      expect(again.findById(branch.id)!.formulas, isEmpty);
      expect(
        again.findById(branch.id)!.properties.any((p) => p.name == 'Gewicht'),
        isFalse,
      );
    }, skip: packlistenSkip);

    test('unveränderte Map: Writer lässt Formeln byte-nah stehen', () {
      final map = MmapReader.read(fixtureBytes('2020_Island.mmap'));
      final doc = MapDocument(map: map);
      final branch = map.root.children.first;
      FormulaActions.setFormula(
        doc,
        [branch.id],
        Formula.parse('[Anzahl]=COUNT(Descendants[Gewicht])'),
      );
      final once = MmapWriter.write(doc.map);
      final read = MmapReader.read(once);
      final twice = MmapWriter.write(read);
      expect(
        canonicalLines(
          documentXmlOf(twice),
          ignore: {'DateTimeStamps@LastModified', 'LastModificator@UserName'},
        ),
        canonicalLines(
          documentXmlOf(once),
          ignore: {'DateTimeStamps@LastModified', 'LastModificator@UserName'},
        ),
      );
    }, skip: packlistenSkip);

    final budget = File(p.joinAll([
      Platform.environment['LOCALAPPDATA'] ?? '',
      ...refLibraryPath,
      'GER',
      'Map Parts',
      'Projekte',
      'Budget.mmmp',
    ]));
    test(
      'Map-Teil „Budget" der Referenz: Formeln lesen und rechnen',
      () {
        final map = MmapReader.read(budget.readAsBytesSync());
        expect(map.root.formulas, [
          '[Geplante Kosten]=SUM(Descendants[Geplante Kosten])',
          '[Ist-Kosten]=SUM(Descendants[Ist-Kosten])',
        ]);
        final leaf = map.root.descendants.firstWhere(
          (t) => t.properties.any((p) => p.name == 'Geplante Kosten'),
        );
        leaf.properties = [
          for (final p in leaf.properties)
            p.name == 'Geplante Kosten'
                ? CustomProperty(name: p.name, value: '1500', type: p.type)
                : p,
        ];
        FormulaEngine.recalculate(map);
        final total = map.root.properties.firstWhere(
          (p) => p.name == 'Geplante Kosten',
        );
        expect(total.value, '1500');
        expect(total.type, 'currency');
        // Schreiben behält das Währungsformat der Referenz.
        final xml = MmapWriter.writeDocumentXml(map);
        expect(xml, contains('CurrencySymbol'));
        expect(xml, contains('Number="1500."'));
      },
      skip: budget.existsSync() ? false : 'Referenz 17 nicht installiert',
    );
  });
}
