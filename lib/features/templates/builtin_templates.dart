// Eigene Areole-Vorlagen für „Neue Map aus Vorlage" (Packliste, Projekt,
// Brainstorming, Wochenplan, Entscheidung, Meeting).
//
// Jede Vorlage baut auf `MmapTemplate.newMap` auf (referenzkonforme
// Stile/Marker), Themen bekommen IDs per `newMmapId()` – das Ergebnis lässt
// sich direkt als .mmap speichern und in Referenz 17 öffnen.

import '../../design/icons/stock_icons.dart';
import '../../format/mmap/mmap_ids.dart';
import '../../format/mmap/mmap_template.dart';
import '../../format/notes_xhtml.dart';
import '../../model/mind_map.dart';

/// Eine Vorlage in der Galerie.
class MapTemplateInfo {
  const MapTemplateInfo({
    required this.id,
    required this.title,
    required this.description,
    required this.build,
    this.category = 'Areole',
  });

  final String id;
  final String title;
  final String description;
  final String category;

  /// Baut eine frische Map (jedes Mal neue IDs).
  final MindMap Function() build;
}

Topic _t(
  String text, {
  List<Topic> children = const [],
  int? progress,
  int? priority,
  List<String> icons = const [],
  String? note,
  List<String> resources = const [],
  TopicLayout layout = TopicLayout.inherit,
}) {
  final t = Topic(id: newMmapId(), text: text, children: [...children])
    ..icons = [...icons]
    ..layout = layout;
  if (progress != null || priority != null || resources.isNotEmpty) {
    t.task = TaskInfo(
        percentage: progress, priority: priority, resources: [...resources]);
  }
  if (note != null) t.notesXhtml = notesFromPlainText(note);
  return t;
}

/// Abhak-Punkt (Fortschritt 0 %), wie in den Packlisten.
Topic _check(String text, {List<String> icons = const [], int? priority}) =>
    _t(text, progress: 0, icons: icons, priority: priority);

MindMap _map(String rootText, List<Topic> mains,
    {TopicLayout? layout, String? note, List<Topic> floating = const []}) {
  final m = MmapTemplate.newMap(rootText: rootText);
  m.root.children.addAll(mains);
  if (layout != null) m.root.layout = layout;
  if (note != null) m.root.notesXhtml = notesFromPlainText(note);
  m.floatingTopics.addAll(floating);
  return m;
}

abstract final class BuiltinTemplates {
  static final all = <MapTemplateInfo>[
    MapTemplateInfo(
      id: 'packliste',
      title: 'Packliste',
      description: 'Zum Abhaken beim Packen: Kleidung, Hygiene, Technik, '
          'Dokumente, Proviant. Jeder Punkt hat einen Fortschritts-Haken.',
      build: packliste,
    ),
    MapTemplateInfo(
      id: 'projekt',
      title: 'Projekt',
      description: 'Ziel, Aufgaben mit Priorität und Fortschritt, '
          'Meilensteine, Team, Risiken und nächste Schritte.',
      build: projekt,
    ),
    MapTemplateInfo(
      id: 'brainstorming',
      title: 'Brainstorming',
      description: 'Ideen sammeln, Fragen festhalten, Pro und Contra '
          'abwägen – mit Parkplatz für alles, was später kommt.',
      build: brainstorming,
    ),
    MapTemplateInfo(
      id: 'wochenplan',
      title: 'Wochenplan',
      description: 'Sieben Tage als Zeitleiste, je Tag Termine und Aufgaben '
          'zum Abhaken.',
      build: wochenplan,
    ),
    MapTemplateInfo(
      id: 'entscheidung',
      title: 'Entscheidung',
      description: 'Frage, Kriterien und Optionen mit Pro/Contra – am Ende '
          'steht die Entscheidung mit Begründung.',
      build: entscheidung,
    ),
    MapTemplateInfo(
      id: 'flussdiagramm',
      title: 'Flussdiagramm',
      description: 'Freies Layout wie in der Referenz: Start, Schritte, '
          'Entscheidung (Raute), Daten und Ende, verbunden mit Pfeilen.',
      build: flussdiagramm,
    ),
    MapTemplateInfo(
      id: 'konzeptmap',
      title: 'Konzept-Map',
      description: 'Begriffe frei auf der Fläche, beschriftete Verbindungen '
          'zeigen, wie sie zusammenhängen.',
      build: konzeptMap,
    ),
    MapTemplateInfo(
      id: 'meeting',
      title: 'Meeting',
      description: 'Agenda, Teilnehmende, Beschlüsse, Aufgaben mit '
          'Verantwortlichen und offene Punkte.',
      build: meeting,
    ),
  ];

  static MindMap packliste() => _map('Packliste', [
        _t('Kleidung', children: [
          _t('oben', children: [
            _check('T-Shirts'),
            _check('Pullover'),
            _check('Jacke'),
          ]),
          _t('unten', children: [
            _check('Unterhosen'),
            _check('Hose'),
          ]),
          _t('Füße', children: [
            _check('Socken'),
            _check('Schuhe'),
          ]),
        ]),
        _t('Hygiene', children: [
          _check('Zahnbürste + Zahnpasta'),
          _check('Duschgel'),
          _check('Handtuch'),
          _check('Medikamente', icons: [StockIcons.emergency]),
        ]),
        _t('Technik', children: [
          _check('Smartphone + Ladekabel', icons: [StockIcons.cellphone]),
          _check('Powerbank'),
          _check('Stirnlampe'),
        ]),
        _t('Dokumente', children: [
          _check('Ausweis', icons: [StockIcons.flagRed], priority: 1),
          _check('Tickets', icons: [StockIcons.calendar]),
          _check('Geld / Karte', icons: [StockIcons.dollar]),
        ]),
        _t('Proviant', children: [
          _check('Trinkflasche'),
          _check('Snacks'),
        ]),
        _t('Sonstiges', children: [
          _check('Taschenmesser'),
          _check('Müllbeutel'),
        ]),
      ], note: 'Tipp: Mit „Neue Reise aus alter Reise" wird aus dieser Liste '
          'nächstes Jahr eine frische Kopie mit allen Haken auf 0.');

  static MindMap projekt() => _map('Projekt', [
        _t('Ziel', children: [
          _t('Ergebnis in einem Satz'),
          _t('Woran messen wir den Erfolg?', icons: [StockIcons.questionMark]),
        ]),
        _t('Aufgaben', children: [
          _t('Anforderungen klären', progress: 0, priority: 1),
          _t('Konzept schreiben', progress: 0, priority: 2),
          _t('Umsetzen', progress: 0, priority: 3),
          _t('Testen und abnehmen', progress: 0, priority: 3),
        ]),
        _t('Meilensteine', children: [
          _t('Start', icons: [StockIcons.calendar]),
          _t('Zwischenstand', icons: [StockIcons.calendar]),
          _t('Abschluss', icons: [StockIcons.flagGreen]),
        ]),
        _t('Team', children: [
          _t('Projektleitung'),
          _t('Mitwirkende'),
        ]),
        _t('Risiken', children: [
          _t('Risiko', icons: [StockIcons.exclamationMark], children: [
            _t('Gegenmaßnahme'),
          ]),
        ]),
        _t('Budget', icons: [StockIcons.dollar]),
        _t('Nächste Schritte', icons: [StockIcons.arrowRight], children: [
          _t('Erster Schritt', progress: 0),
        ]),
      ]);

  static MindMap brainstorming() => _map('Thema', [
        _t('Ideen', icons: [StockIcons.smileyHappy], children: [
          _t('Idee 1'),
          _t('Idee 2'),
          _t('Idee 3'),
        ]),
        _t('Fragen', icons: [StockIcons.questionMark], children: [
          _t('Was wissen wir schon?'),
          _t('Was fehlt noch?'),
        ]),
        _t('Pro', icons: [StockIcons.thumbsUp]),
        _t('Contra', icons: [StockIcons.thumbsDown]),
        _t('Nächste Schritte', icons: [StockIcons.arrowRight]),
      ], floating: [
        _t('Parkplatz', note: 'Gedanken, die gerade nicht passen – '
            'nicht verlieren, später einsortieren.'),
      ]);

  static MindMap wochenplan() {
    const days = [
      'Montag',
      'Dienstag',
      'Mittwoch',
      'Donnerstag',
      'Freitag',
      'Samstag',
      'Sonntag',
    ];
    return _map(
      'Wochenplan',
      [
        for (final d in days)
          _t(d, children: [
            _check('Termin'),
            _check('Aufgabe'),
          ]),
      ],
      layout: TopicLayout.timeline,
    );
  }

  static MindMap entscheidung() => _map('Entscheidung: …?', [
        _t('Kriterien', children: [
          _t('Kosten', icons: [StockIcons.dollar]),
          _t('Aufwand'),
          _t('Nutzen'),
        ]),
        for (final o in ['Option A', 'Option B', 'Option C'])
          _t(o, children: [
            _t('Pro', icons: [StockIcons.thumbsUp]),
            _t('Contra', icons: [StockIcons.thumbsDown]),
          ]),
        _t('Entscheidung', icons: [StockIcons.judgeHammer], children: [
          _t('Begründung'),
        ]),
      ]);

  static MindMap meeting() => _map('Meeting', [
        _t('Agenda', children: [
          _t('Begrüßung'),
          _t('Thema 1'),
          _t('Thema 2'),
          _t('Verschiedenes'),
        ]),
        _t('Teilnehmende', children: [
          _t('Moderation'),
          _t('Protokoll', icons: [StockIcons.note]),
        ]),
        _t('Beschlüsse', icons: [StockIcons.judgeHammer]),
        _t('Aufgaben', children: [
          _t('Aufgabe', progress: 0, priority: 2, resources: ['Name']),
        ]),
        _t('Offene Punkte', icons: [StockIcons.questionMark]),
        _t('Nächster Termin', icons: [StockIcons.calendar]),
      ]);

  /// Leere Map im freien Layout (Flussdiagramm/Konzept-Map der Referenz):
  /// unsichtbares Hauptthema, Formen als freie Anmerkungen mit Offset (mm),
  /// Verbindungen mit Pfeil.
  static MindMap _free(List<(String, TopicShape, double, double)> nodes,
      List<(int, int, String)> links) {
    final m = MmapTemplate.newMap(rootText: '');
    m.root.text = '';
    final style = (m.style ?? MapStyle())
      ..flowchart = true
      ..central.shape = TopicShape.none
      ..central.fillColor = 0x00000000
      ..central.lineColor = 0x00000000;
    m.style = style;
    final topics = [
      for (final (text, shape, x, y) in nodes)
        Topic(id: newMmapId(), text: text)
          ..shape = shape
          ..offsetX = x
          ..offsetY = y,
    ];
    m.floatingTopics.addAll(topics);
    for (final (a, b, label) in links) {
      m.relationships.add(Relationship(
        id: newMmapId(),
        fromId: topics[a].id,
        toId: topics[b].id,
        label: label,
        lineShape: RelationshipLineShape.straight,
        dash: LineDash.solid,
        color: 0xff6b7378,
        endArrow: ArrowHead.arrow,
      ));
    }
    return m;
  }

  static MindMap flussdiagramm() => _free([
        ('Start', TopicShape.capsule, -20, -60),
        ('Bestellung prüfen', TopicShape.rectangle, -30, -25),
        ('Ware da?', TopicShape.diamond, -22, 15),
        ('Versenden', TopicShape.rectangle, -25, 60),
        ('Nachbestellen', TopicShape.predefinedProcess, 50, 15),
        ('Lagerbestand', TopicShape.database, 55, -25),
        ('Ende', TopicShape.capsule, -16, 95),
      ], [
        (0, 1, ''),
        (1, 2, ''),
        (2, 3, 'ja'),
        (2, 4, 'nein'),
        (4, 5, ''),
        (3, 6, ''),
      ]);

  static MindMap konzeptMap() => _free([
        ('Pflanze', TopicShape.circle, -15, 0),
        ('Blatt', TopicShape.roundedRectangle, -80, -45),
        ('Wurzel', TopicShape.roundedRectangle, -80, 50),
        ('Licht', TopicShape.roundedRectangle, 60, -45),
        ('Wasser', TopicShape.roundedRectangle, 60, 50),
      ], [
        (0, 1, 'hat'),
        (0, 2, 'hat'),
        (3, 1, 'trifft auf'),
        (2, 4, 'nimmt auf'),
      ]);
}
