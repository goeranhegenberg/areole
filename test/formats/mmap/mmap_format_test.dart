// .mmap über die Format-Schnittstelle: Bausatz-Prüfungen. Die
// format-eigenen Tests (Byte-Gleichheit, Felder, Referenz-Abnahme) liegen
// weiter unter test/format/.

import 'package:areole/format/mmap/mmap_format.dart';
import 'package:flutter_test/flutter_test.dart';

import '../_shared/format_test_kit.dart';

void main() {
  final kit = FormatTestKit(const MmapFormat(),
      fixtureDir: 'test/fixtures/beispiele');
  kit.fixtureTests({
    'feldtest.mmap': (map) => expect(map.root.text, 'Areole Feldtest'),
  });
  kit.standardTests();

  test('Vorlagen (.mmat) sind nur lesbar', () {
    const t = MmapTemplateFormat();
    expect(t.canRead, isTrue);
    expect(t.canWrite, isFalse);
    expect(t.saveHint, contains('.areole'));
  });
}
