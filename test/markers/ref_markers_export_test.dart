// Erzeugt Prüfdateien für tool/ref_markers_check.ps1 (nur wenn
// AREOLE_MARKER_CHECK_DIR gesetzt ist): eine abgehakte Packlisten-Kopie und
// eine Kopie mit bearbeiteten Markierungen/Aufgabeninfo, dazu expected.json
// mit dem, was die Referenz nach dem Öffnen sehen muss.

import 'dart:convert';
import 'dart:io';

import 'package:areole/design/icons/stock_icons.dart';
import 'package:areole/document/map_document.dart';
import 'package:areole/features/markers/marker_actions.dart';
import 'package:areole/features/planning/resource_actions.dart';
import 'package:areole/features/packing/packing_mode.dart';
import 'package:areole/features/shell/workspace.dart';
import 'package:areole/features/tasks/task_actions.dart';
import 'package:areole/format/mmap/format_ids.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:areole/format/mmap/mmap_writer.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../format/format_test_utils.dart';

final _dir = Platform.environment['AREOLE_MARKER_CHECK_DIR'];

Topic _find(MapDocument d, String text) =>
    d.map.allTopics.firstWhere((t) => t.text == text);

void main() {
  test('Prüfdateien für die Referenz erzeugen', () async {
    final dir = Directory(_dir!)..createSync(recursive: true);
    final expected = <Map<String, Object?>>[];

    // 1) Packliste abhaken (Abhak-Modus) und speichern.
    final pack = MapDocument(
      map: MmapReader.read(fixtureBytes('2025_Winter_Schweden.mmap')),
      title: 'pack',
    );
    final mode = PackingMode.of(OpenMap(pack));
    mode.toggle(_find(pack, 'Anorak').id);
    mode.toggle(_find(pack, 'oben').id);
    mode.toggle(_find(pack, 'Skier').id);
    await File(p.join(dir.path, 'packen_kopie.mmap'))
        .writeAsBytes(MmapWriter.write(pack.map));
    // Reihenfolge wie Document.Xml der Referenz: Thema, Unterzweige,
    // Anmerkungen; danach freie Themen.
    final sig = <String>[];
    void visit(Topic t) {
      sig.add('${t.text}\t${t.task.percentage ?? -1}');
      t.children.forEach(visit);
      t.callouts.forEach(visit);
    }

    sig.add('${pack.map.root.text}\t${pack.map.root.task.percentage ?? -1}');
    pack.map.root.children.forEach(visit);
    pack.map.floatingTopics.forEach(visit);
    expected.add({
      'file': 'packen_kopie.mmap',
      'sig': sig,
      'checked': sig.where((l) => l.endsWith('\t100')).length,
    });

    // 2) Markierungen, Markierungsliste und Aufgabeninfo bearbeiten.
    final mk = MapDocument(
      map: MmapReader.read(
        fixtureBytes('2026_Winter_Silvester_Tschechien.mmap'),
      ),
      title: 'mk',
    );
    final leaf = mk.map.root.descendants.firstWhere(
      (t) => t.children.isEmpty && t.text.trim().isNotEmpty,
    );
    mk.select(leaf.id);
    toggleIconExclusive(mk, StockIcons.flagGreen);
    toggleIconExclusive(mk, StockIcons.flagRed); // ersetzt Grün
    toggleIconExclusive(mk, StockIcons.thumbsUp);
    toggleIconExclusive(mk, StockIcons.rocket);
    mk.setPriority(2);
    mk.setProgress(75);
    setStartDate(mk, DateTime(2026, 12, 28));
    setDueDate(mk, DateTime(2027, 1, 2));
    setEffort(mk, 90);
    setMilestone(mk, true);
    assignResourceToSelection(mk, 'Göran');
    renameIconMarker(mk, 0, 0, 'Gepackt');
    addGroup(mk, 'Ampel');
    final gi = markerListOf(mk).groups.length - 1;
    addIconToGroup(mk, gi, StockIcons.stop, 'Halt');
    addIconToGroup(mk, gi, StockIcons.check, 'Los');
    addColorMarker(mk, fill: true, color: 0xffffe0b2, name: 'einkaufen');
    toggleFillColor(mk, 0xffffe0b2);
    await File(p.join(dir.path, 'markierungen_kopie.mmap'))
        .writeAsBytes(MmapWriter.write(mk.map));
    final t = leaf.task;
    expected.add({
      'file': 'markierungen_kopie.mmap',
      'topic': leaf.text,
      'icons': [for (final u in leaf.icons) u.replaceFirst(kUrn, '')],
      'priority': '${kUrn}Prio${t.priority}',
      'percent': t.percentage,
      'start': '2026-12-28',
      // Meilenstein = Zeitpunkt: Fällig fällt auf den Start (wie Referenz).
      'due': '2026-12-28',
      'resources': t.resources.join('; '),
      'milestone': t.milestone,
      'fill': 'ffffe0b2',
      'groups': [for (final g in markerListOf(mk).groups) g.name],
      'firstMarker': markerListOf(mk).groups.first.markers.first.name,
      'fillMarker': 'einkaufen',
    });

    await File(p.join(dir.path, 'expected.json'))
        .writeAsString(const JsonEncoder.withIndent('  ').convert(expected));
  }, skip: packlistenSkip ?? (_dir ?? '').isEmpty);
}
