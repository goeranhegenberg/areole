// Beispielprojekt für die Planungs-Tests und -Screenshots: ein kleines
// Website-Projekt rund um den festen „heute"-Tag 2026-11-02 (Montag) mit
// Phasen, Meilensteinen, Ressourcen, Prioritäten, Fortschritt, Tags und
// Abhängigkeiten. Gebaut auf `MmapTemplate.newMap`, damit es die .mmap-Runde
// wie eine echte Datei durchläuft.

import 'package:areole/features/planning/plan_dates.dart';
import 'package:areole/format/mmap/mmap_ids.dart';
import 'package:areole/format/mmap/mmap_template.dart';
import 'package:areole/model/mind_map.dart';

/// Fester Tag der Tests.
final planningToday = DateTime(2026, 11, 2);

void usePlanningClock() => PlanningClock.now = () => planningToday;

Topic _t(
  String text, {
  DateTime? start,
  DateTime? due,
  int? progress,
  int? priority,
  List<String> resources = const [],
  List<String> tags = const [],
  bool milestone = false,
  int? durationDays,
  List<Topic> children = const [],
}) {
  final t = Topic(id: newMmapId(), text: text, children: [...children]);
  t.task
    ..startDate = start
    ..dueDate = due
    ..percentage = progress
    ..priority = priority
    ..resources = [...resources]
    ..milestone = milestone
    ..durationMinutes = durationDays == null ? null : durationDays * 480;
  t.tags = [...tags];
  return t;
}

DateTime _d(int month, int day) => DateTime(2026, month, day);

/// „Website-Relaunch" mit drei Phasen und vier Abhängigkeiten.
MindMap planningSampleMap() {
  final map = MmapTemplate.newMap(rootText: 'Website-Relaunch');
  final kickoff = _t(
    'Kickoff',
    start: _d(10, 26),
    due: _d(10, 26),
    milestone: true,
    progress: 100,
    resources: ['Anna'],
  );
  final req = _t(
    'Anforderungen',
    start: _d(10, 26),
    due: _d(10, 30),
    progress: 100,
    priority: 1,
    resources: ['Anna', 'Nik'],
    tags: ['Done'],
  );
  final concept = _t(
    'Konzept',
    start: _d(10, 29),
    due: _d(11, 4),
    progress: 75,
    priority: 2,
    resources: ['Tanya'],
    tags: ['Doing'],
  );
  final design = _t(
    'Design',
    start: _d(11, 5),
    due: _d(11, 11),
    progress: 25,
    priority: 2,
    resources: ['Tanya', 'Christophe'],
    tags: ['Doing'],
  );
  final content = _t(
    'Inhalte schreiben',
    start: _d(11, 9),
    due: _d(11, 13),
    progress: 0,
    priority: 3,
    resources: ['Nik'],
    tags: ['To Do'],
  );
  final dev = _t(
    'Entwicklung',
    start: _d(11, 12),
    due: _d(11, 20),
    progress: 0,
    priority: 1,
    resources: ['Christophe'],
    tags: ['To Do'],
  );
  final migration = _t(
    'Altdaten übernehmen',
    due: _d(10, 30),
    progress: 50,
    priority: 4,
    resources: ['Nik'],
    durationDays: 2,
    tags: ['Doing'],
  );
  final test = _t(
    'Test & Abnahme',
    start: _d(11, 23),
    due: _d(11, 25),
    progress: 0,
    resources: ['Anna', 'Göran'],
    tags: ['To Do'],
  );
  final golive = _t('Go-live', start: _d(11, 26), due: _d(11, 26), milestone: true);
  final ideas = _t('Ideen für später', progress: 0, tags: ['To Do']);
  map.root.children.addAll([
    _t('Planung', children: [kickoff, req, concept]),
    _t('Umsetzung', children: [design, content, dev, migration]),
    _t('Abnahme', children: [test, golive]),
    ideas,
  ]);
  Relationship dep(Topic a, Topic b, TaskDependency type) => Relationship(
    id: newMmapId(),
    fromId: a.id,
    toId: b.id,
    dependency: type,
  );
  map.relationships.addAll([
    dep(req, concept, TaskDependency.startToStart),
    dep(concept, design, TaskDependency.finishToStart),
    dep(design, dev, TaskDependency.finishToStart),
    dep(dev, test, TaskDependency.finishToStart),
  ]);
  return map;
}

Topic byText(MindMap map, String text) =>
    map.allTopics.firstWhere((t) => t.text == text);
