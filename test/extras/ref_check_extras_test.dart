// Erzeugt die Prüfdateien für `tool/ref_check_extras.ps1`
// (nur mit AREOLE_REF_CHECK_DIR, sonst übersprungen):
//  - extras_check.mmap: Packliste mit Gewichten und Summen je Ebene
//    (eine Summe absichtlich veraltet → rechnet die Referenz nach?),
//    Formel `[Gesamtpreis]=[Preis]*[Menge]`, Brainstorm-Ideen (freie
//    Anmerkungen mit Glühbirne) und ein eingefügter Map-Teil;
//  - extras_part.mmmp: eigener Map-Teil (Wurzel ap:MapPart);
//  - extras_expected.txt: erwartete Werte (Name=Wert je Zeile).

import 'dart:io';

import 'package:areole/document/map_document.dart';
import 'package:areole/features/brainstorm/brainstorm_mode.dart';
import 'package:areole/features/formulas/formula_actions.dart';
import 'package:areole/features/formulas/formula_engine.dart';
import 'package:areole/features/library/map_parts.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../format/format_test_utils.dart';

void main() {
  final dir = Platform.environment['AREOLE_REF_CHECK_DIR'];
  test('Prüfdateien für die Referenz (Extras)', () async {
    final out = Directory(dir!)..createSync(recursive: true);
    final map = MmapReader.read(fixtureBytes('2020_Island.mmap'));
    final doc = MapDocument(map: map);
    final branch = map.root.children.firstWhere(
      (t) => t.children.any((c) => c.children.isNotEmpty) ||
          t.children.length > 3,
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
    for (var i = 0; i < leaves.length; i++) {
      FormulaActions.setInputValue(
        doc,
        [leaves[i].id],
        'Gewicht',
        formatFormulaNumber(0.1 * (i + 1)),
      );
    }
    FormulaActions.applyBranchRollup(doc, branch.id, 'Gewicht');
    final total = doc.map.findById(branch.id)!.properties
        .firstWhere((x) => x.name == 'Gewicht')
        .value;

    // Preis × Menge an einem anderen Hauptzweig.
    final other = doc.map.root.children.firstWhere((t) => t.id != branch.id);
    FormulaActions.setInputValue(doc, [other.id], 'Preis', '12.5');
    FormulaActions.setInputValue(doc, [other.id], 'Menge', '4');
    FormulaActions.setFormula(
      doc,
      [other.id],
      Formula.parse('[Gesamtpreis]=[Preis]*[Menge]'),
    );

    // Ideen wie im Brainstorming-Modus: freie Anmerkungen mit Glühbirne.
    doc.mutate('Ideen', () {
      for (final (i, s) in ['Thermoskanne', 'Spikes'].indexed) {
        doc.map.floatingTopics.add(
          Topic(id: newIdea(i), text: s)
            ..icons = [ideaIcon]
            ..offsetX = -30.0 + 60 * i
            ..offsetY = 120,
        );
      }
    });

    // Eigener Map-Teil aus einem Zweig, wieder eingefügt.
    final partFile = await MapPartLibrary.save(
      doc.map,
      other,
      dir: out,
      name: 'extras_part',
      category: '.',
    );
    final part = MapPartLibrary.read(partFile.path);
    final inserted = MapPartLibrary.insertUnder(doc, part, doc.map.root.id);

    // Eine Zwischensumme absichtlich veraltet speichern.
    final stale = doc.map.findById(branch.id)!;
    stale.properties = [
      for (final x in stale.properties)
        x.name == 'Gewicht'
            ? CustomProperty(name: x.name, value: '999', type: x.type)
            : x,
    ];
    File(p.join(out.path, 'extras_check.mmap'))
        .writeAsBytesSync(MmapWriter.write(doc.map));
    File(p.join(out.path, 'extras_part.mmmp'))
        .writeAsBytesSync(partFile.readAsBytesSync());
    File(p.join(out.path, 'extras_expected.txt')).writeAsStringSync([
      'branch=${branch.id}',
      'total=$total',
      'other=${other.id}',
      'price=50',
      'inserted=${inserted.id}',
      'ideas=2',
    ].join('\n'));
  }, skip: packlistenSkip ??
      (dir == null ? 'nur mit AREOLE_REF_CHECK_DIR' : false));
}

String newIdea(int i) =>
    ['Rk3rB8T0Q0mT2nV7cHkPZw==', 'Ux9fA1b2Qe2Wq8Lk5mN3cA=='][i];
