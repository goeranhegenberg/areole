// Geometrie der Gantt-Zeitachse: Tag ↔ x (über eine feste Tageszählung, damit
// das Verschieben von Aufgaben den sichtbaren Ausschnitt nicht verrückt),
// Balken-Rechtecke je Zeile, Trefferzonen und die Wege der Abhängigkeitspfeile
// (rechtwinklig wie in der Referenz und MS Project).

import 'dart:math' as math;
import 'dart:ui';

import '../../../model/mind_map.dart';
import '../plan_dates.dart';
import '../plan_model.dart';

final _epoch = DateTime(2000);

/// Tagesnummer seit 1.1.2000 (für die Zeitachse).
int dayNumber(DateTime d) => daysBetween(_epoch, d);

/// Tag zu einer Tagesnummer.
DateTime dayFromNumber(int n) => shiftDays(_epoch, n);

/// Was unter dem Zeiger liegt.
enum GanttZone { none, row, move, resizeStart, resizeEnd, link, dependency }

class GanttHit {
  const GanttHit(this.zone, {this.row = -1, this.dependencyId});
  final GanttZone zone;
  final int row;
  final String? dependencyId;

  static const none = GanttHit(GanttZone.none);
}

class GanttGeometry {
  GanttGeometry({
    required this.rows,
    required this.dayWidth,
    required this.scrollDay,
    required this.width,
    this.rowHeight = 32,
  }) : _index = {for (var i = 0; i < rows.length; i++) rows[i].id: i};

  final List<GanttRow> rows;
  final double dayWidth;

  /// Tagesnummer (mit Bruchteil) am linken Rand.
  final double scrollDay;

  /// Sichtbare Breite der Zeitachse.
  final double width;
  final double rowHeight;
  final Map<String, int> _index;

  static const barHeight = 14.0;
  static const summaryHeight = 6.0;
  static const milestoneHalf = 7.5;
  static const handleRadius = 5.0;

  double get height => rows.length * rowHeight;

  /// Sichtbare Tage.
  double get visibleDays => width / dayWidth;

  int? indexOf(String id) => _index[id];

  double xOfNumber(num n) => (n - scrollDay) * dayWidth;
  double xOf(DateTime d) => xOfNumber(dayNumber(d));

  /// Tag unter [x] (ganzer Tag).
  DateTime dayAt(double x) =>
      dayFromNumber((scrollDay + x / dayWidth).floor());

  double rowTop(int i) => i * rowHeight;
  double rowCenter(int i) => i * rowHeight + rowHeight / 2;
  int rowAt(double y) => y < 0 ? -1 : (y / rowHeight).floor();

  /// Balken von [span] in Zeile [i] (Meilenstein: Raute um die Tagesmitte).
  Rect barRect(int i, PlanSpan span, {bool summary = false, bool milestone = false}) {
    final cy = rowCenter(i);
    if (milestone) {
      final cx = xOf(span.start) + dayWidth / 2;
      return Rect.fromCenter(
        center: Offset(cx, cy),
        width: milestoneHalf * 2,
        height: milestoneHalf * 2,
      );
    }
    final pad = math.min(1.5, dayWidth * 0.12);
    var l = xOf(span.start) + pad;
    var r = xOf(shiftDays(span.end, 1)) - pad;
    if (r - l < 4) {
      final c = (l + r) / 2;
      l = c - 2;
      r = c + 2;
    }
    final h = summary ? summaryHeight : barHeight;
    return Rect.fromLTRB(l, cy - h / 2, r, cy + h / 2);
  }

  Rect? rowBar(int i) {
    final r = rows[i];
    final b = r.bar;
    if (b == null) return null;
    return barRect(i, b, summary: r.isSummary, milestone: r.isMilestone);
  }

  /// Anfasser zum Verknüpfen (rechts neben dem Balken).
  Offset handleCenter(int i) {
    final b = rowBar(i)!;
    return Offset(b.right + 9, rowCenter(i));
  }

  // ------------------------------------------------------------ Pfeile

  /// Weg eines Abhängigkeitspfeils vom Vorgänger [from] zum Nachfolger [to]
  /// (Zeilenindizes), letzter Punkt = Pfeilspitze. null, wenn eine Seite
  /// keinen Balken hat.
  List<Offset>? dependencyPath(int from, int to, TaskDependency type) {
    final a = rowBar(from), b = rowBar(to);
    if (a == null || b == null) return null;
    final fromEnd =
        type == TaskDependency.finishToStart ||
        type == TaskDependency.finishToFinish;
    final toStart =
        type == TaskDependency.finishToStart ||
        type == TaskDependency.startToStart;
    final s = Offset(fromEnd ? a.right : a.left, rowCenter(from));
    final t = Offset(toStart ? b.left : b.right, rowCenter(to));
    final sDir = fromEnd ? 1.0 : -1.0;
    // Richtung, in der der Pfeil ankommt.
    final tDir = toStart ? 1.0 : -1.0;
    const stub = 9.0;
    final p1 = Offset(s.dx + sDir * stub, s.dy);
    final p4 = Offset(t.dx - tDir * stub, t.dy);
    if (sDir != tDir) {
      final x = sDir < 0 ? math.min(p1.dx, p4.dx) : math.max(p1.dx, p4.dx);
      return [s, Offset(x, s.dy), Offset(x, t.dy), t];
    }
    final room = tDir > 0 ? p4.dx >= p1.dx : p4.dx <= p1.dx;
    if (room) {
      return [s, p1, Offset(p1.dx, t.dy), t];
    }
    final down = to > from;
    final midY = down ? rowTop(from) + rowHeight : rowTop(from);
    return [s, p1, Offset(p1.dx, midY), Offset(p4.dx, midY), p4, t];
  }

  /// Abstand von [p] zum Weg [path].
  static double distanceToPath(Offset p, List<Offset> path) {
    var best = double.infinity;
    for (var i = 0; i < path.length - 1; i++) {
      best = math.min(best, _segDist(p, path[i], path[i + 1]));
    }
    return best;
  }

  static double _segDist(Offset p, Offset a, Offset b) {
    final ab = b - a;
    final len2 = ab.dx * ab.dx + ab.dy * ab.dy;
    if (len2 == 0) return (p - a).distance;
    final t = (((p - a).dx * ab.dx + (p - a).dy * ab.dy) / len2).clamp(0.0, 1.0);
    return (p - (a + ab * t)).distance;
  }

  // ------------------------------------------------------------ Treffer

  /// Was liegt an [p]? [handles]: Zeilen, deren Verknüpfungs-Anfasser
  /// sichtbar ist. [deps] = (ID, Weg) der gezeichneten Pfeile.
  GanttHit hit(
    Offset p, {
    Set<int> handles = const {},
    List<(String, List<Offset>)> deps = const [],
    bool touch = false,
  }) {
    final slop = touch ? 10.0 : 5.0;
    for (final i in handles) {
      if (i < 0 || i >= rows.length || rowBar(i) == null) continue;
      if ((p - handleCenter(i)).distance <= handleRadius + slop) {
        return GanttHit(GanttZone.link, row: i);
      }
    }
    final i = rowAt(p.dy);
    if (i >= 0 && i < rows.length) {
      final r = rowBar(i);
      if (r != null && r.inflate(slop).contains(p)) {
        final row = rows[i];
        if (!row.isSummary && !row.isMilestone && r.width > 3 * slop) {
          final edge = math.min(7.0, r.width / 4) + (touch ? 4 : 0);
          if (p.dx <= r.left + edge) return GanttHit(GanttZone.resizeStart, row: i);
          if (p.dx >= r.right - edge) return GanttHit(GanttZone.resizeEnd, row: i);
        }
        return GanttHit(GanttZone.move, row: i);
      }
    }
    for (final (id, path) in deps) {
      if (distanceToPath(p, path) <= slop) {
        return GanttHit(GanttZone.dependency, dependencyId: id);
      }
    }
    if (i >= 0 && i < rows.length) return GanttHit(GanttZone.row, row: i);
    return GanttHit.none;
  }
}
