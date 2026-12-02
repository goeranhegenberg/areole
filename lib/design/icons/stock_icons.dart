// Stock-Icons des .mmap-Formats als eigene Vektorgrafiken.
//
// Keine Kopie der Bitmaps der Referenz: jedes Icon ist im Areole-Stil neu
// gezeichnet (16er-Raster, weiche Rundungen, zweifarbig). Gemalt wird direkt
// auf einen [Canvas], damit die Map-Fläche sie ohne Widgets zeichnen kann.
// Die Zuordnung erfolgt über die URN (`${kUrn}FlagRed`).
// Abgedeckt sind alle 71 Werte von `pri:IconType` (Primitive-XSD).

import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import '../../format/mmap/format_ids.dart';
import '../../model/mind_map.dart' show isCustomIcon;
import '../../render/vector/recording_canvas.dart' show paintText;
import 'custom_icons.dart';

part 'stock_icon_shapes.dart';
part 'stock_icon_shapes_more.dart';
part 'stock_icon_mono.dart';

/// Eintrag im Icon-Katalog (für Auswahl-Paletten der Seitenleiste).
class StockIconInfo {
  const StockIconInfo(this.urn, this.label, this.group);
  final String urn;

  /// Deutscher Anzeigename.
  final String label;

  /// Gruppe in der Symbol-Bibliothek.
  final String group;
}

typedef _IconPainter = void Function(Canvas c);

abstract final class StockIcons {
  static const _p = kUrn;
  static const unknown = '${_p}Unknown';
  static const smileyHappy = '${_p}SmileyHappy';
  static const smileyNeutral = '${_p}SmileyNeutral';
  static const smileySad = '${_p}SmileySad';
  static const smileyAngry = '${_p}SmileyAngry';
  static const smileyScreaming = '${_p}SmileyScreaming';
  static const clock = '${_p}Clock';
  static const calendar = '${_p}Calendar';
  static const letter = '${_p}Letter';
  static const email = '${_p}Email';
  static const mailbox = '${_p}Mailbox';
  static const megaphone = '${_p}Megaphone';
  static const house = '${_p}House';
  static const rolodex = '${_p}Rolodex';
  static const dollar = '${_p}Dollar';
  static const euro = '${_p}Euro';
  static const flagRed = '${_p}FlagRed';
  static const flagBlue = '${_p}FlagBlue';
  static const flagGreen = '${_p}FlagGreen';
  static const flagBlack = '${_p}FlagBlack';
  static const flagOrange = '${_p}FlagOrange';
  static const flagYellow = '${_p}FlagYellow';
  static const flagPurple = '${_p}FlagPurple';
  static const trafficLightsRed = '${_p}TrafficLightsRed';
  static const marker1 = '${_p}Marker1';
  static const marker2 = '${_p}Marker2';
  static const marker3 = '${_p}Marker3';
  static const marker4 = '${_p}Marker4';
  static const marker5 = '${_p}Marker5';
  static const marker6 = '${_p}Marker6';
  static const marker7 = '${_p}Marker7';
  static const resource1 = '${_p}Resource1';
  static const resource2 = '${_p}Resource2';
  static const padlockLocked = '${_p}PadlockLocked';
  static const padlockUnlocked = '${_p}PadlockUnlocked';
  static const arrowUp = '${_p}ArrowUp';
  static const arrowRight = '${_p}ArrowRight';
  static const arrowLeft = '${_p}ArrowLeft';
  static const arrowDown = '${_p}ArrowDown';
  static const twoEndArrow = '${_p}TwoEndArrow';
  static const phone = '${_p}Phone';
  static const cellphone = '${_p}Cellphone';
  static const camera = '${_p}Camera';
  static const fax = '${_p}Fax';
  static const stop = '${_p}Stop';
  static const exclamationMark = '${_p}ExclamationMark';
  static const questionMark = '${_p}QuestionMark';
  static const thumbsUp = '${_p}ThumbsUp';
  static const thumbsDown = '${_p}ThumbsDown';
  static const onHold = '${_p}OnHold';
  static const hourglass = '${_p}Hourglass';
  static const emergency = '${_p}Emergency';
  static const noEntry = '${_p}NoEntry';
  static const bomb = '${_p}Bomb';
  static const key = '${_p}Key';
  static const glasses = '${_p}Glasses';
  static const judgeHammer = '${_p}JudgeHammer';
  static const rocket = '${_p}Rocket';
  static const scales = '${_p}Scales';
  static const redo = '${_p}Redo';
  static const lightbulb = '${_p}Lightbulb';
  static const coffeeCup = '${_p}CoffeeCup';
  static const twoFeet = '${_p}TwoFeet';
  static const meeting = '${_p}Meeting';
  static const check = '${_p}Check';
  static const note = '${_p}Note';
  static const book = '${_p}Book';
  static const magnifyingGlass = '${_p}MagnifyingGlass';
  static const brokenConnection = '${_p}BrokenConnection';
  static const information = '${_p}Information';
  static const folder = '${_p}Folder';

  /// Alle 71 Icons in Anzeige-Reihenfolge der Symbol-Bibliothek
  /// (deutsche Namen nach der Referenz-17-Bibliothek bzw. Markierungsliste).
  static const catalog = <StockIconInfo>[
    StockIconInfo(flagGreen, 'Flagge grün', 'Flaggen'),
    StockIconInfo(flagYellow, 'Flagge gelb', 'Flaggen'),
    StockIconInfo(flagOrange, 'Flagge orange', 'Flaggen'),
    StockIconInfo(flagRed, 'Flagge rot', 'Flaggen'),
    StockIconInfo(flagPurple, 'Flagge lila', 'Flaggen'),
    StockIconInfo(flagBlue, 'Flagge blau', 'Flaggen'),
    StockIconInfo(flagBlack, 'Flagge schwarz', 'Flaggen'),
    StockIconInfo(smileyHappy, 'Glücklich', 'Smileys'),
    StockIconInfo(smileyNeutral, 'Neutral', 'Smileys'),
    StockIconInfo(smileySad, 'Traurig', 'Smileys'),
    StockIconInfo(smileyAngry, 'Verärgert', 'Smileys'),
    StockIconInfo(smileyScreaming, 'Entsetzt', 'Smileys'),
    StockIconInfo(arrowUp, 'Pfeil auf', 'Pfeile'),
    StockIconInfo(arrowDown, 'Pfeil nach unten', 'Pfeile'),
    StockIconInfo(arrowLeft, 'Pfeil links', 'Pfeile'),
    StockIconInfo(arrowRight, 'Pfeil rechts', 'Pfeile'),
    StockIconInfo(twoEndArrow, 'Doppelpfeil', 'Pfeile'),
    StockIconInfo(check, 'Erledigt', 'Zeichen'),
    StockIconInfo(questionMark, 'Frage', 'Zeichen'),
    StockIconInfo(exclamationMark, 'Achtung', 'Zeichen'),
    StockIconInfo(information, 'Information', 'Zeichen'),
    StockIconInfo(stop, 'Stopp', 'Zeichen'),
    StockIconInfo(noEntry, 'Kein Zutritt', 'Zeichen'),
    StockIconInfo(trafficLightsRed, 'Ampel rot', 'Zeichen'),
    StockIconInfo(onHold, 'Angehalten', 'Zeichen'),
    StockIconInfo(hourglass, 'Sanduhr', 'Zeichen'),
    StockIconInfo(clock, 'Uhr', 'Zeichen'),
    StockIconInfo(emergency, 'Alarm', 'Zeichen'),
    StockIconInfo(bomb, 'Bombe', 'Zeichen'),
    StockIconInfo(brokenConnection, 'Unterbrochen', 'Zeichen'),
    StockIconInfo(thumbsUp, 'Pro', 'Bewertung'),
    StockIconInfo(thumbsDown, 'Contra', 'Bewertung'),
    StockIconInfo(judgeHammer, 'Entscheidung', 'Bewertung'),
    StockIconInfo(scales, 'Abwägen', 'Bewertung'),
    StockIconInfo(lightbulb, 'Idee', 'Bewertung'),
    StockIconInfo(rocket, 'Start', 'Bewertung'),
    StockIconInfo(redo, 'Wiederholen', 'Bewertung'),
    StockIconInfo(marker1, 'Markierer blau', 'Markierer'),
    StockIconInfo(marker2, 'Markierer rot', 'Markierer'),
    StockIconInfo(marker3, 'Markierer gelb', 'Markierer'),
    StockIconInfo(marker4, 'Markierer grün', 'Markierer'),
    StockIconInfo(marker5, 'Markierer orange', 'Markierer'),
    StockIconInfo(marker6, 'Markierer lila', 'Markierer'),
    StockIconInfo(marker7, 'Markierer schwarz', 'Markierer'),
    StockIconInfo(phone, 'Telefon', 'Kommunikation'),
    StockIconInfo(cellphone, 'Handy', 'Kommunikation'),
    StockIconInfo(fax, 'Fax', 'Kommunikation'),
    StockIconInfo(letter, 'Brief', 'Kommunikation'),
    StockIconInfo(email, 'E-Mail', 'Kommunikation'),
    StockIconInfo(mailbox, 'Briefkasten', 'Kommunikation'),
    StockIconInfo(megaphone, 'Ankündigung', 'Kommunikation'),
    StockIconInfo(meeting, 'Besprechung', 'Kommunikation'),
    StockIconInfo(rolodex, 'Kontakt', 'Kommunikation'),
    StockIconInfo(resource1, 'Person', 'Personen'),
    StockIconInfo(resource2, 'Person 2', 'Personen'),
    StockIconInfo(calendar, 'Datum', 'Dinge'),
    StockIconInfo(note, 'Notiz', 'Dinge'),
    StockIconInfo(book, 'Buch', 'Dinge'),
    StockIconInfo(folder, 'Ordner', 'Dinge'),
    StockIconInfo(magnifyingGlass, 'Lupe', 'Dinge'),
    StockIconInfo(glasses, 'Brille', 'Dinge'),
    StockIconInfo(key, 'Schlüssel', 'Dinge'),
    StockIconInfo(padlockLocked, 'Gesperrt', 'Dinge'),
    StockIconInfo(padlockUnlocked, 'Entsperrt', 'Dinge'),
    StockIconInfo(camera, 'Kamera', 'Dinge'),
    StockIconInfo(coffeeCup, 'Kaffee', 'Dinge'),
    StockIconInfo(house, 'Haus', 'Dinge'),
    StockIconInfo(twoFeet, 'Fußweg', 'Dinge'),
    StockIconInfo(dollar, 'Kosten', 'Geld'),
    StockIconInfo(euro, 'Euro', 'Geld'),
    StockIconInfo(unknown, 'Unbekannt', 'Sonstige'),
  ];

  /// Gruppen der Bibliothek in Anzeige-Reihenfolge.
  static List<String> get libraryGroups {
    final out = <String>[];
    for (final i in catalog) {
      if (!out.contains(i.group)) out.add(i.group);
    }
    return out;
  }

  /// Schnellwahl für Strg+1 … Strg+9 (Referenz: in der Bibliothek frei
  /// belegbar; Standard hier: die häufigsten Packlisten-Symbole).
  static const quickKeys = <String>[
    flagRed,
    flagOrange,
    flagYellow,
    flagGreen,
    flagBlue,
    questionMark,
    exclamationMark,
    thumbsUp,
    thumbsDown,
  ];

  /// Gruppen, in denen ein Klick aufs Symbol zum nächsten weiterschaltet,
  /// wenn die Map keine eigene Markierungsliste hat (Referenz-Standard:
  /// Flaggen, Pfeile, Smileys).
  static const cycleGroups = <List<String>>[
    [
      flagGreen,
      flagYellow,
      flagOrange,
      flagRed,
      flagPurple,
      flagBlue,
      flagBlack,
    ],
    [arrowUp, arrowDown, arrowLeft, arrowRight],
    [smileyHappy, smileyNeutral, smileySad],
  ];

  /// Nächstes Symbol der Gruppe von [urn], null = Einzelsymbol.
  static String? nextInGroup(String urn) {
    for (final g in cycleGroups) {
      final i = g.indexOf(urn);
      if (i >= 0) return g[(i + 1) % g.length];
    }
    return null;
  }

  static StockIconInfo? info(String urn) {
    for (final i in catalog) {
      if (i.urn == urn) return i;
    }
    return null;
  }

  static bool isKnown(String urn) => _painters.containsKey(urn);

  /// Zeichnet das Icon [urn] in [rect] (quadratisch empfohlen). Unbekannte
  /// URNs bekommen ein neutrales Platzhalter-Polster mit Initialen.
  /// Schwarzweiß-Druck: Symbole, die sich nur durch die Farbe unterscheiden
  /// (Flaggen, Markierer), mit Mustern zeichnen (stock_icon_mono.dart). Nur
  /// während eines Szenen-Aufbaus gesetzt (SceneBuilder, synchron).
  static bool monochrome = false;

  /// Farbcode eines Symbols, das sich nur durch die Farbe unterscheidet,
  /// sonst null.
  static ColorCode? colorCodeOf(String urn) => _colorCodes[urn]?.$2;

  static void paint(Canvas canvas, Rect rect, String urn) {
    // Eigene Symbole der Datei (Bilddaten statt Vektor).
    if (isCustomIcon(urn)) {
      final side = math.min(rect.width, rect.height);
      CustomIcons.paint(
          canvas, Rect.fromCenter(center: rect.center, width: side, height: side), urn);
      return;
    }
    final s = math.min(rect.width, rect.height) / 16;
    canvas.save();
    canvas.translate(rect.center.dx - 8 * s, rect.center.dy - 8 * s);
    canvas.scale(s);
    final mono = monochrome ? _colorCodes[urn] : null;
    final p = mono != null ? (Canvas c) => _monoIcon(c, mono) : _painters[urn];
    if (p != null) {
      p(canvas);
    } else {
      _unknown(canvas, urn);
    }
    canvas.restore();
  }

  static final Map<String, _IconPainter> _painters = {
    flagRed: (c) => _flag(c, const Color(0xFFE5484D)),
    flagOrange: (c) => _flag(c, const Color(0xFFFF8A1F)),
    flagYellow: (c) => _flag(c, const Color(0xFFF2C230)),
    flagGreen: (c) => _flag(c, const Color(0xFF2E9E6A)),
    flagBlue: (c) => _flag(c, const Color(0xFF009FE3)),
    flagPurple: (c) => _flag(c, const Color(0xFF8E5BD8)),
    flagBlack: (c) => _flag(c, const Color(0xFF2E3338)),
    questionMark: (c) => _badgeGlyph(c, const Color(0xFF8E5BD8), _question),
    exclamationMark: _warnTriangle,
    information: (c) => _badgeGlyph(c, const Color(0xFF009FE3), _infoGlyph),
    thumbsUp: (c) => _thumb(c, up: true),
    thumbsDown: (c) => _thumb(c, up: false),
    smileyHappy: (c) => _smiley(c, 1),
    smileyNeutral: (c) => _smiley(c, 0),
    smileySad: (c) => _smiley(c, -1),
    smileyAngry: _smileyAngry,
    smileyScreaming: _smileyScreaming,
    judgeHammer: _hammer,
    emergency: _emergency,
    dollar: (c) => _badgeGlyph(c, const Color(0xFF2E9E6A), _dollarGlyph),
    euro: (c) => _badgeGlyph(c, const Color(0xFF0B6E99), _euroGlyph),
    calendar: _calendar,
    arrowUp: (c) => _arrow(c, -math.pi / 2),
    arrowDown: (c) => _arrow(c, math.pi / 2),
    arrowLeft: (c) => _arrow(c, math.pi),
    arrowRight: (c) => _arrow(c, 0),
    twoEndArrow: _twoEndArrow,
    note: _note,
    cellphone: _phone,
    clock: _clock,
    letter: _letter,
    email: _email,
    mailbox: _mailbox,
    megaphone: _megaphone,
    house: _house,
    rolodex: _rolodex,
    trafficLightsRed: _trafficLight,
    marker1: (c) => _tag(c, const Color(0xFF009FE3)),
    marker2: (c) => _tag(c, const Color(0xFFE5484D)),
    marker3: (c) => _tag(c, const Color(0xFFF2C230)),
    marker4: (c) => _tag(c, const Color(0xFF2E9E6A)),
    marker5: (c) => _tag(c, const Color(0xFFFF8A1F)),
    marker6: (c) => _tag(c, const Color(0xFF8E5BD8)),
    marker7: (c) => _tag(c, const Color(0xFF2E3338)),
    resource1: (c) => _person(c, const Color(0xFF0B6E99)),
    resource2: (c) => _person(c, const Color(0xFFD9573B)),
    padlockLocked: (c) => _padlock(c, locked: true),
    padlockUnlocked: (c) => _padlock(c, locked: false),
    phone: _handset,
    camera: _camera,
    fax: _fax,
    stop: _stop,
    onHold: _onHold,
    hourglass: _hourglass,
    noEntry: _noEntry,
    bomb: _bomb,
    key: _key,
    glasses: _glasses,
    rocket: _rocket,
    scales: _scales,
    redo: _redo,
    lightbulb: _lightbulb,
    coffeeCup: _coffee,
    twoFeet: _feet,
    meeting: _meeting,
    check: _check,
    book: _book,
    magnifyingGlass: _magnifier,
    brokenConnection: _broken,
    folder: _folder,
    unknown: (c) => _tag(c, const Color(0xFFFFFFFF), outline: true),
  };
}

/// Widget-Variante für Paletten, Menüs und die Seitenleiste.
class StockIconView extends StatelessWidget {
  const StockIconView(this.urn, {super.key, this.size = 16});
  final String urn;
  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _StockIconPainter(urn));
}

class _StockIconPainter extends CustomPainter {
  _StockIconPainter(this.urn) : super(repaint: CustomIcons.revision);
  final String urn;

  @override
  void paint(Canvas canvas, Size size) =>
      StockIcons.paint(canvas, Offset.zero & size, urn);

  @override
  bool shouldRepaint(_StockIconPainter old) => old.urn != urn;
}
