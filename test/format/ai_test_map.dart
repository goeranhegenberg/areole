// Feldtest-Map für „Markdown für KI" und die MCP-Tests.

import 'package:areole/format/mmap/mmap_ids.dart';
import 'package:areole/format/notes_xhtml.dart';
import 'package:areole/model/mind_map.dart';

import 'full_map_builder.dart';

/// Feldtest-Map plus Formel, Abhängigkeit, Unterzweig-Tiefe und feste Daten.
MindMap aiTestMap() {
  final map = buildFullMap();
  final rich = map.root.children.firstWhere((t) => t.text == 'Mit allem');
  rich.formulas = ['[Gewicht]=SUM(Children[Gewicht])'];
  rich.children = [
    Topic(id: newMmapId(), text: 'Socken')
      ..task.percentage = 100
      ..children = [
        Topic(id: newMmapId(), text: 'Wolle')..task.percentage = 0,
      ],
  ];
  final task = map.root.children.first;
  map.relationships.add(Relationship(
    id: newMmapId(),
    fromId: task.id,
    toId: map.root.children[1].id,
    dependency: TaskDependency.startToStart,
  ));
  map.root.notesXhtml = notesFromPlainText('Notiz am Hauptthema');
  map.metadata
    ..created = DateTime(2026, 11, 2, 9)
    ..modified = DateTime(2026, 11, 4, 18, 5);
  return map;
}

