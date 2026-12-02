// Gemeinsames Zwischenmodell für Projektdateien (Project-XML/MSPDI und MPX):
// Vorgänge mit Gliederungsebene, Terminen, Dauer, Fortschritt, Priorität,
// Ressourcen und Vorgängern. Die Formate lesen und schreiben nur dieses
// Modell; `project_map.dart` setzt es in eine Map um. Reines Dart.

/// Verknüpfungsart wie in Project (Werte = MSPDI-Code).
enum ProjectLinkType {
  finishToFinish(0, 'FF'),
  finishToStart(1, 'FS'),
  startToFinish(2, 'SF'),
  startToStart(3, 'SS');

  const ProjectLinkType(this.code, this.mpx);

  /// Zahl in MSPDI (`PredecessorLink/Type`).
  final int code;

  /// Kürzel in MPX (`3FS`, `5SS+2d`).
  final String mpx;

  static ProjectLinkType fromCode(int? c) =>
      values.firstWhere((t) => t.code == c, orElse: () => finishToStart);

  static ProjectLinkType fromMpx(String s) =>
      values.firstWhere((t) => t.mpx == s.toUpperCase(), orElse: () => finishToStart);
}

class ProjectLink {
  ProjectLink(this.predecessorUid, {this.type = ProjectLinkType.finishToStart, this.lagMinutes = 0});
  final int predecessorUid;
  final ProjectLinkType type;

  /// Zeitabstand in Arbeitsminuten (Areole übernimmt ihn nicht in die Map).
  final int lagMinutes;
}

class ProjectTask {
  ProjectTask({
    required this.uid,
    required this.name,
    required this.outlineLevel,
    this.start,
    this.finish,
    this.durationMinutes,
    this.percentComplete,
    this.milestone = false,
    this.priority,
    this.notes,
    this.hyperlink,
    this.summary = false,
    List<String>? resources,
    List<ProjectLink>? predecessors,
  })  : resources = resources ?? [],
        predecessors = predecessors ?? [];

  final int uid;
  String name;

  /// 1 = oberste Ebene (0 = Projekt-Sammelvorgang).
  int outlineLevel;
  DateTime? start;
  DateTime? finish;

  /// Dauer in Arbeitsminuten (1 Tag = 8 h).
  int? durationMinutes;
  int? percentComplete;
  bool milestone;

  /// 0–1000 wie in Project (500 = Mittel), null = Standard.
  int? priority;
  String? notes;
  String? hyperlink;
  bool summary;
  final List<String> resources;
  final List<ProjectLink> predecessors;
}

class ProjectData {
  ProjectData({
    required this.title,
    this.start,
    this.author,
    List<ProjectTask>? tasks,
  }) : tasks = tasks ?? [];

  String title;
  DateTime? start;
  String? author;

  /// Vorgänge in Gliederungsreihenfolge (ohne Projekt-Sammelvorgang).
  final List<ProjectTask> tasks;

  /// Alle Ressourcennamen in Reihenfolge des ersten Auftretens.
  List<String> get resourceNames {
    final seen = <String>{};
    return [
      for (final t in tasks)
        for (final r in t.resources)
          if (seen.add(r)) r,
    ];
  }

  /// Frühester Start bzw. Ende (für Projektkopf).
  DateTime? get earliestStart {
    DateTime? m = start;
    for (final t in tasks) {
      final s = t.start;
      if (s != null && (m == null || s.isBefore(m))) m = s;
    }
    return m;
  }

  DateTime? get latestFinish {
    DateTime? m;
    for (final t in tasks) {
      final f = t.finish ?? t.start;
      if (f != null && (m == null || f.isAfter(m))) m = f;
    }
    return m;
  }
}

/// Areole-Priorität 1 (höchste) … 9 ↔ Project 900 … 100 (500 = Mittel).
int projectPriority(int? areole) => areole == null ? 500 : 1000 - 100 * areole.clamp(1, 9);

/// Project-Priorität → Areole (500 = Standard → keine Priorität).
int? areolePriority(int? project) {
  if (project == null || project == 500) return null;
  return ((1000 - project) / 100).round().clamp(1, 9);
}
