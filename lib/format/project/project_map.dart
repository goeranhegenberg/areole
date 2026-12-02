// Map ↔ Projekt wie die Project-/MPX-Schnittstelle der Referenz:
// Zweige werden Vorgänge (Gliederungsebene = Zweigtiefe), Aufgabeninfo wird
// Termine, Dauer, Fortschritt, Priorität, Ressourcen und Meilensteine,
// Abhängigkeiten (Verbindungen mit Abhängigkeitstyp) werden Vorgänger.
// Beim Import entsteht aus den Vorgängen wieder ein Zweigbaum unter dem
// Hauptthema (= Projekttitel). Reines Dart.

import '../../model/mind_map.dart';
import '../../model/task_schedule.dart';
import '../mmap/mmap_ids.dart';
import '../notes_xhtml.dart';
import 'project_data.dart';

/// Einstellungen wie im Export-Dialog der Referenz.
class ProjectExportOptions {
  const ProjectExportOptions({
    this.onlyTasks = false,
    this.skipDone = false,
    this.includeRoot = false,
    this.floatingTopics = true,
  });

  /// Nur Zweige mit Aufgabeninfo (und ihre übergeordneten Zweige).
  final bool onlyTasks;

  /// Als fertig (100 %) markierte Aufgaben überspringen.
  final bool skipDone;

  /// Hauptthema als oberster Sammelvorgang.
  final bool includeRoot;
  final bool floatingTopics;
}


ProjectData projectFromMap(MindMap map,
    {ProjectExportOptions options = const ProjectExportOptions()}) {
  final o = options;
  final data = ProjectData(
    title: _oneLine(map.root.text),
    author: map.metadata.displayAuthor,
  );
  final uidOf = <String, int>{};
  var next = 1;

  bool hasTask(Topic t) =>
      !t.task.isEmpty && !(o.skipDone && t.task.percentage == 100);
  bool wanted(Topic t) {
    if (t.hidden) return false;
    if (o.skipDone && t.task.percentage == 100 && t.children.every((c) => !wanted(c))) {
      return false;
    }
    if (!o.onlyTasks) return true;
    return hasTask(t) || t.children.any(wanted);
  }

  void add(Topic t, int level) {
    if (!wanted(t)) return;
    final task = t.task;
    final uid = next++;
    uidOf[t.id] = uid;
    var start = task.startDate;
    var finish = task.dueDate;
    if (task.milestone) {
      start ??= finish;
      finish ??= start;
    }
    final kids = t.children.where(wanted).toList();
    final notes = t.notesXhtml == null ? null : notesToPlainText(t.notesXhtml!).trim();
    data.tasks.add(ProjectTask(
      uid: uid,
      name: _oneLine(t.text),
      outlineLevel: level,
      start: start,
      finish: finish,
      durationMinutes: task.milestone ? 0 : consistentDurationMinutes(task),
      percentComplete: task.percentage,
      milestone: task.milestone,
      priority: task.priority == null ? null : projectPriority(task.priority),
      notes: notes == null || notes.isEmpty ? null : notes,
      hyperlink: t.hyperlink?.url,
      summary: kids.isNotEmpty,
      resources: [
        for (final r in task.resources)
          if (r.trim().isNotEmpty) r.trim()
      ],
    ));
    for (final c in kids) {
      add(c, level + 1);
    }
  }

  if (o.includeRoot) {
    add(map.root, 1);
    // Freie Zweige sind keine Kinder des Hauptthemas: eigene Ebene 1.
  } else {
    for (final c in map.root.children) {
      add(c, 1);
    }
  }
  if (o.floatingTopics) {
    for (final f in map.floatingTopics) {
      add(f, 1);
    }
  }
  final byUid = {for (final t in data.tasks) t.uid: t};
  for (final r in map.relationships) {
    final dep = r.dependency;
    if (dep == null) continue;
    final from = uidOf[r.fromId], to = uidOf[r.toId];
    if (from == null || to == null || from == to) continue;
    byUid[to]!.predecessors.add(ProjectLink(from, type: switch (dep) {
      TaskDependency.finishToStart => ProjectLinkType.finishToStart,
      TaskDependency.startToStart => ProjectLinkType.startToStart,
      TaskDependency.finishToFinish => ProjectLinkType.finishToFinish,
      TaskDependency.startToFinish => ProjectLinkType.startToFinish,
    }));
  }
  data.start = data.earliestStart;
  return data;
}

/// Einstellungen des Imports.
class ProjectImportOptions {
  const ProjectImportOptions({this.skipDone = false});

  /// Fertige Vorgänge (100 %) nicht übernehmen.
  final bool skipDone;
}

/// Baut eine Map aus [data]. [title] = Hauptthema, falls das Projekt keinen
/// Titel hat. Neue IDs über [newIds] (Standard: .mmap-OIds).
MindMap mapFromProject(ProjectData data,
    {String? title,
    ProjectImportOptions options = const ProjectImportOptions(),
    String Function()? newIds}) {
  final id = newIds ?? newMmapId;
  final rootText = data.title.trim().isNotEmpty ? data.title.trim() : (title ?? 'Projekt');
  final root = Topic(id: id(), text: rootText);
  final map = MindMap(root: root);
  map.metadata.author = data.author;
  final topicOf = <int, Topic>{};
  // Stapel der zuletzt gesehenen Zweige je Ebene.
  final stack = <Topic>[root];
  var skipBelow = 0; // > 0: Unterbaum eines übersprungenen Vorgangs
  // Ein einziger oberster Sammelvorgang mit dem Projekttitel ist das
  // Hauptthema selbst (Export mit „Hauptthema einbeziehen").
  final top = data.tasks.where((t) => t.outlineLevel <= 1).toList();
  final rootTask = top.length == 1 && top.single.name.trim() == rootText ? top.single : null;
  final shift = rootTask == null ? 0 : 1;
  for (final t in data.tasks) {
    final level = t.outlineLevel - shift < 1 ? 1 : t.outlineLevel - shift;
    if (skipBelow > 0) {
      if (level > skipBelow) continue;
      skipBelow = 0;
    }
    if (options.skipDone && (t.percentComplete ?? 0) >= 100 && !identical(t, rootTask)) {
      skipBelow = level;
      continue;
    }
    final topic = identical(t, rootTask) ? root : Topic(id: id(), text: t.name);
    final task = topic.task;
    task.startDate = t.start;
    task.dueDate = t.finish;
    if (t.milestone) {
      task.milestone = true;
    } else if (t.durationMinutes != null && t.durationMinutes! > 0) {
      task.durationMinutes = t.durationMinutes;
    }
    task.percentage = t.percentComplete?.clamp(0, 100);
    task.priority = areolePriority(t.priority);
    task.resources = List.of(t.resources);
    if (t.notes != null && t.notes!.trim().isNotEmpty) {
      topic.notesXhtml = notesFromPlainText(t.notes!.trim());
    }
    final link = t.hyperlink?.trim();
    if (link != null && link.isNotEmpty) topic.hyperlink = Hyperlink(url: link);
    topicOf[t.uid] = topic;
    if (identical(topic, root)) continue;
    while (stack.length > level) {
      stack.removeLast();
    }
    // Lücken in der Gliederung (Ebene springt um mehr als 1) an den letzten
    // vorhandenen Zweig hängen.
    stack.last.children.add(topic);
    stack.add(topic);
  }
  for (final t in data.tasks) {
    final to = topicOf[t.uid];
    if (to == null) continue;
    for (final l in t.predecessors) {
      final from = topicOf[l.predecessorUid];
      if (from == null || identical(from, to)) continue;
      map.relationships.add(Relationship(
        id: id(),
        fromId: from.id,
        toId: to.id,
        dependency: switch (l.type) {
          ProjectLinkType.finishToStart => TaskDependency.finishToStart,
          ProjectLinkType.startToStart => TaskDependency.startToStart,
          ProjectLinkType.finishToFinish => TaskDependency.finishToFinish,
          ProjectLinkType.startToFinish => TaskDependency.startToFinish,
        },
      ));
    }
  }
  return map;
}

String _oneLine(String s) {
  final t = s.replaceAll(RegExp(r'\s*\r?\n\s*'), ' ').trim();
  return t;
}

