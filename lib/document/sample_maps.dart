// Beispiel-Maps im Code (bis die Format-Schicht echte .mmap-Dateien liefert)
// und Generatoren für Performance-Tests.
//
// „Winter Schweden" ist der echten Packliste 2025_Winter_Schweden.mmap
// nachempfunden und zeigt alle Elemente, die Canvas und Layout können müssen:
// Icons, Fortschritt, Prioritäten, Dateifarben, eingeklappter Ast,
// Floating Topic, Callout, Relationship, Boundary, Notiz, Link.

import '../design/icons/stock_icons.dart';
import '../model/mind_map.dart';
import 'topic_ids.dart';

abstract final class SampleMaps {
  /// Pastellgrün aus der Original-Packliste (`ffedf6f0`).
  static const packedFill = 0xffedf6f0;

  static Topic _t(
    String text, {
    List<Topic> children = const [],
    List<String> icons = const [],
    int? progress,
    int? priority,
    int? fill,
    bool collapsed = false,
    String? note,
    String? link,
  }) {
    final t = Topic(id: newTopicId(), text: text, children: List.of(children))
      ..icons = List.of(icons)
      ..fillColor = fill
      ..collapsed = collapsed
      ..notesXhtml = note;
    t.task
      ..percentage = progress
      ..priority = priority;
    if (link != null) t.hyperlink = Hyperlink(url: link);
    return t;
  }

  static Topic _item(
    String text,
    int progress, {
    List<String> icons = const [],
    int? priority,
    int? fill,
  }) => _t(
    text,
    progress: progress,
    icons: icons,
    priority: priority,
    fill: fill,
  );

  /// Packliste „Winter Schweden" (7 Hauptäste, 3–12 Unterthemen).
  static MindMap winterSweden() {
    final reisepass = _item(
      'Reisepass',
      100,
      icons: [StockIcons.flagRed],
      priority: 1,
    );
    final faehre = _t(
      'Fährticket Rostock–Trelleborg',
      progress: 100,
      icons: [StockIcons.calendar],
      link: 'https://www.ttline.com',
    );
    final smartphone = _item('Smartphone', 100, icons: [StockIcons.cellphone]);
    final skihose = _item('Skihose', 0, fill: packedFill);
    skihose.callouts.add(Topic(id: newTopicId(), text: 'Vorher waschen!'));
    final laptop = _item('Laptop', 0, icons: [StockIcons.questionMark]);
    final stirnlampe = _item('Stirnlampe', 0, priority: 2);

    final kleidung = _t(
      'Kleidung',
      children: [
        _t(
          'oben',
          children: [
            _item('2 Unterhemden', 100, fill: packedFill),
            _item('2 T-Shirts', 100),
            _item('Pullover', 50),
            _item('Fleecejacke', 100, fill: packedFill),
            _item('Anorak', 0),
          ],
        ),
        _t(
          'unten',
          children: [
            _item('3 Unterhosen', 100, fill: packedFill),
            skihose,
            _item('Jogginghose', 0),
            _item('Regenhose', 0),
          ],
        ),
        _t(
          'Füße',
          children: [
            _item('2 dicke Socken', 100, fill: packedFill),
            _item('extra dicke Socken', 0, fill: packedFill),
            _item('Hausschuhe', 0),
          ],
        ),
        _t(
          'weiteres',
          children: [
            _item('dicke Mütze', 100),
            _item('Tuch (dick + dünn)', 50),
            _item('dicke Handschuhe', 0, icons: [StockIcons.exclamationMark]),
            _item('dünne Handschuhe', 0),
          ],
        ),
      ],
    );

    final hygiene = _t(
      'Hygiene',
      children: [
        _item('Zahnbürste + Zahnpasta', 0),
        _item('Duschgel', 0),
        _item('Lippenpomade', 100, fill: packedFill),
        _item('Sonnencreme', 0, icons: [StockIcons.questionMark]),
        _t(
          'Medikamente',
          progress: 50,
          priority: 1,
          icons: [StockIcons.emergency],
          note: '<p>Ibuprofen, Pflaster, Blasenpflaster</p>',
        ),
        _item('Taschentücher', 100, fill: packedFill),
      ],
    );

    final ladekabel = _item('Ladekabel', 50, priority: 3);
    final technik = _t(
      'Technik',
      children: [
        smartphone,
        ladekabel,
        stirnlampe,
        _item('Ersatzbatterien', 0),
        _item('Powerbank', 0),
        _item('Kopfhörer', 100),
        laptop,
      ],
    );

    final dokumente = _t(
      'Dokumente',
      children: [
        reisepass,
        faehre,
        _item('Krankenversicherungskarte', 100),
        _item('Bargeld (SEK)', 0, icons: [StockIcons.dollar]),
        _item('Führerschein', 100),
      ],
    );

    final essen = _t(
      'Essen',
      children: [
        _item('Gefüllte Thermoskanne', 0, fill: packedFill),
        _item('Löffel', 100),
        _item('Klapptasse', 0),
        _item('Wasserflasche', 0),
        _item('Knäckebrot', 0, icons: [StockIcons.thumbsUp]),
        _item('Proteinpulver', 0),
      ],
    );

    final ski = _t(
      'Ski',
      collapsed: true,
      children: [
        _item('Skier', 0),
        _item('Stöcke', 0),
        _item('Skischuhe', 0),
        _item('Skiwachszeug', 0),
        _item('Bauchtasche', 0),
      ],
    );

    final sonstiges = _t(
      'Sonstiges',
      children: [
        _item('Feuerzeug', 100, fill: packedFill),
        _item('Panzertape', 0),
        _item('Stoffbeutel', 0),
        _item('Buch', 0, icons: [StockIcons.smileyHappy]),
      ],
    );

    final root = _t(
      'Winter Schweden 2025',
      children: [kleidung, hygiene, technik, dokumente, essen, ski, sonstiges],
    );

    final floating = _t('= nur für die Autofahrt', icons: [StockIcons.flagRed])
      ..offsetX = -14
      ..offsetY = -96;

    final map = MindMap(root: root)
      ..floatingTopics.add(floating)
      ..relationships.add(
        Relationship(
          id: newTopicId(),
          fromId: laptop.id,
          toId: ladekabel.id,
          label: 'Netzteil',
        ),
      )
      ..boundaries.add(Boundary(topicId: dokumente.id));
    map.metadata.title = 'Winter Schweden 2025';
    map.metadata.author = 'Göran Hegenberg';
    return map;
  }

  /// Erzeugt eine Map mit genau [count] Themen (inkl. Zentralthema),
  /// ausgewogen verzweigt – für Performance-Tests.
  static MindMap generated(int count, {int fanOut = 8}) {
    var made = 1;
    final root = Topic(id: newTopicId(), text: 'Performance $count');
    final queue = <Topic>[root];
    var qi = 0;
    while (made < count) {
      final parent = queue[qi++];
      for (var i = 0; i < fanOut && made < count; i++) {
        final t = Topic(
          id: newTopicId(),
          text: 'Thema $made ${'x' * (made % 7)}',
        );
        if (made % 5 == 0) t.task.percentage = (made % 3) * 50;
        if (made % 11 == 0) t.icons.add(StockIcons.flagGreen);
        parent.children.add(t);
        queue.add(t);
        made++;
      }
    }
    return MindMap(root: root);
  }
}
