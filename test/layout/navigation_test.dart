import 'package:areole/document/sample_maps.dart';
import 'package:areole/layout/layout_engine.dart';
import 'package:areole/layout/map_layout.dart';
import 'package:areole/layout/navigation.dart';
import 'package:areole/layout/text_measurer.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/test_fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  late MindMap m;
  late MapLayout l;
  String id(String text) => m.allTopics.firstWhere((t) => t.text == text).id;

  setUp(() {
    m = SampleMaps.winterSweden();
    l = LayoutEngine(measurer: PainterTextMeasurer()).layout(m);
  });

  test('Vom Zentralthema nach rechts/links zu einem Hauptthema der Seite', () {
    final r = navigate(l, m.root.id, NavDirection.right)!;
    expect(l[r]!.side, BranchSide.right);
    expect(l[r]!.parentId, m.root.id);
    final left = navigate(l, m.root.id, NavDirection.left)!;
    expect(l[left]!.side, BranchSide.left);
  });

  test('Vom Hauptthema nach außen zum mittleren Kind, zurück zum Eltern', () {
    final kleidung = id('Kleidung'); // rechte Seite
    final child = navigate(l, kleidung, NavDirection.right)!;
    expect(l[child]!.parentId, kleidung);
    expect(navigate(l, child, NavDirection.left), kleidung);
    expect(navigate(l, kleidung, NavDirection.left), m.root.id);
  });

  test('Hoch/Runter zwischen Geschwistern', () {
    final t = id('Ladekabel');
    expect(navigate(l, t, NavDirection.up), id('Smartphone'));
    expect(navigate(l, t, NavDirection.down), id('Stirnlampe'));
  });

  test('Kein Ziel am Rand', () {
    final top = l.paintOrder.reduce((a, b) => a.rect.top < b.rect.top ? a : b);
    expect(navigate(l, top.id, NavDirection.up), isNull);
  });
}
