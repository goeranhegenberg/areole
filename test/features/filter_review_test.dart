// Review Welle 3: Filter-Kriterien „Beschriftungen"/„Erinnerungen", ein
// gemeinsames „überfällig" und vollständiges Zurücksetzen der Kriterien.

import 'package:areole/features/filter/topic_filter.dart';
import 'package:areole/model/task_highlight.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Mittwoch, 4. November 2026, 15 Uhr.
  final now = DateTime(2026, 11, 4, 15);

  group('Weitere Eigenschaften', () {
    final plain = Topic(id: 'p', text: 'ohne');
    final labeled = Topic(id: 'l', text: 'mit Beschriftung')..label = 'Anker';
    final reminded = Topic(id: 'r', text: 'mit Erinnerung')
      ..reminder = TopicReminder(due: DateTime(2026, 11, 5, 9));
    final moreLinks = Topic(id: 'm', text: 'weiterer Link')
      ..moreLinks = [Hyperlink(url: 'https://example.org', id: 'L1')];

    test('Beschriftungen (und Lesezeichen) werten Topic.label aus', () {
      for (final q in [QueryProperty.labels, QueryProperty.bookmarks]) {
        expect(topicHasProperty(labeled, q), isTrue, reason: q.name);
        expect(topicHasProperty(plain, q), isFalse, reason: q.name);
      }
      expect(
        topicHasProperty(Topic(id: 'x', text: 'x')..label = '  ', QueryProperty.labels),
        isFalse,
        reason: 'leere Beschriftung zählt nicht',
      );
      expect(
        TopicFilter(properties: {QueryProperty.labels}).matches(labeled),
        isTrue,
      );
    });

    test('Erinnerungen werten Topic.reminder aus', () {
      expect(topicHasProperty(reminded, QueryProperty.alert), isTrue);
      expect(topicHasProperty(plain, QueryProperty.alert), isFalse);
      final f = TopicFilter(
        properties: {QueryProperty.alert, QueryProperty.labels},
        propertiesMatchAll: true,
      );
      expect(f.matches(reminded), isFalse, reason: 'Alle: Beschriftung fehlt');
      final both = Topic(id: 'b', text: 'beides')
        ..label = 'Anker'
        ..reminder = TopicReminder(due: DateTime(2026, 11, 5));
      expect(f.matches(both), isTrue);
    });

    test('Links zählen auch weitere Links', () {
      expect(topicHasProperty(moreLinks, QueryProperty.hyperlink), isTrue);
    });
  });

  group('Überfällig: eine Regel für Filter, Karte und Hinweis', () {
    test('Fälligkeit vor heute, nicht erledigt', () {
      TaskInfo due(DateTime d, {int? pct}) =>
          TaskInfo(dueDate: d, percentage: pct);
      final cases = <TaskInfo, bool>{
        due(DateTime(2026, 11, 3, 23, 59)): true,
        due(DateTime(2026, 11, 4)): false,
        due(DateTime(2026, 11, 4, 23)): false,
        due(DateTime(2026, 11, 2), pct: 100): false,
        due(DateTime(2026, 11, 2), pct: 50): true,
        TaskInfo(): false,
      };
      for (final e in cases.entries) {
        final t = e.key;
        expect(isTaskOverdue(t, now), e.value, reason: '${t.dueDate}');
        final f = TopicFilter(pastDue: true);
        expect(f.matches(Topic(id: 'x', text: 'x')..task = t, now: now), e.value);
        expect(
          taskHighlightKind(t, now) == TaskHighlightKind.pastDue,
          e.value,
        );
      }
      // Heute fällig ohne Start: weder überfällig noch gefährdet (Referenz).
      expect(taskHighlightKind(due(DateTime(2026, 11, 4, 8)), now), isNull);
    });
  });

  test('clear() setzt alles zurück wie ein neuer Filter', () {
    final f = TopicFilter(
      icons: {'x'},
      tags: {'t'},
      priorities: {1},
      progress: {50},
      due: {DueFilter.today},
      resources: {'Kim'},
      properties: {QueryProperty.notes},
      propertiesMatchAll: true,
      start: QueryDate.custom,
      startFrom: DateTime(2026),
      startTo: DateTime(2027),
      end: QueryDate.today,
      endFrom: DateTime(2026),
      endTo: DateTime(2027),
      durationCompare: QueryCompare.lessThan,
      duration: 5,
      durationUnit: QueryDurationUnit.week,
      effortCompare: QueryCompare.equalTo,
      effort: 7,
      effortUnit: QueryDurationUnit.minute,
      milestone: true,
      pastDue: true,
      expandMatches: false,
      text: 'Zelt',
      matchAll: false,
    )..loadQuery(TopicQuery(atRisk: true, categories: {'K'}, text: 'x'));
    f
      ..propertiesMatchAll = true
      ..duration = 5
      ..durationUnit = QueryDurationUnit.week
      ..effort = 7
      ..effortUnit = QueryDurationUnit.minute
      ..expandMatches = false
      ..matchAll = false;
    f.clear();
    final fresh = TopicFilter();
    expect(f.isEmpty, isTrue);
    expect(f.propertiesMatchAll, fresh.propertiesMatchAll);
    expect(f.duration, fresh.duration);
    expect(f.durationUnit, fresh.durationUnit);
    expect(f.effort, fresh.effort);
    expect(f.effortUnit, fresh.effortUnit);
    expect(f.expandMatches, fresh.expandMatches);
    expect(f.matchAll, fresh.matchAll);
    expect(f.toQuery().sameAs(fresh.toQuery()), isTrue,
        reason: 'auch übernommene Teile der geladenen Abfrage sind weg');
  });
}
