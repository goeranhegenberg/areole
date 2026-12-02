# Das Areole-Dateiformat (.areole), Version 1.1

Stand: 19.11.2026 · Lizenz: [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/deed.de)
(INTSODE, Göran Hegenberg) – die Spezifikation darf mit Namensnennung frei genutzt,
geändert und weitergegeben werden. JSON-Schema: [`areole.schema.json`](areole.schema.json).
Referenz-Umsetzung: `lib/format/areole/` (reines Dart).

`.areole` ist das eigene, offene Dateiformat von Areole. Es speichert **alles**, was
Areole kann, verlustfrei: Zweige, Texte mit Zeichenformaten, Notizen, Links, Anhänge,
Bilder, Symbole, Tags, Aufgaben, Eigenschaften und Formeln, Verbindungen, Abhängigkeiten,
Umrandungen mit Zusammenfassungen, Anmerkungen, freie Zweige, Positionen, Map-Design
und Stile, Hintergrundbild, Markierungsliste mit eigenen Symbolen, Filterzustand,
Nummerierung, Beschriftungen, Erinnerungen, weitere Links, Kommentare, Smart Fill,
Aufrollen und Ressourcenbelastung, Map-Kalender sowie die Ansichten (Ein-/Ausblenden,
gespeicherte Abfragen, Folien, Analyseansichten). Es ist so gebaut, dass andere Programme
es lesen und schreiben können, dass Git-Diffs lesbar bleiben und dass ältere und neuere
Areole-Versionen einander nichts kaputt machen.

Schlüsselwörter: **MUSS**, **SOLL**, **DARF** wie RFC 2119.

## 1. Datei

| | |
|---|---|
| Endung | `.areole` |
| MIME-Typ | `application/vnd.intsode.areole+zip` |
| Container | ZIP (Deflate oder unkomprimiert), Dateinamen UTF-8 |
| Erkennung | 1. Eintrag `mimetype`, unkomprimiert, Inhalt = MIME-Typ (ab Byte 38 lesbar, wie ODF/EPUB) – oder ein Eintrag `areole.json` |

### 1.1 Einträge im ZIP

| Eintrag | Pflicht | Inhalt |
|---|---|---|
| `mimetype` | SOLL (als erster Eintrag, unkomprimiert, ohne Zeilenumbruch) | `application/vnd.intsode.areole+zip` |
| `areole.json` | **MUSS** | Format-Version und das vollständige Map-Modell (Abschnitt 2) |
| `meta.json` | DARF | Abgeleitete Kurzinfo für Dateimanager und Indizes (Abschnitt 4); Leser DÜRFEN sie ignorieren |
| `preview.png` | DARF | Vorschaubild (PNG, Areole: höchstens 320 × 220 px) |
| `media/<id>.<endung>` | bei Bildern/Anhängen | Inhalt der Medien; Verzeichnis in `areole.json` → `media` |
| `icons/<n>.<endung>` | bei eigenen Symbolen | Bilder eigener Symbole (PNG/ICO); Verzeichnis in `map.customIcons` |
| alles andere | – | Erweiterungen. Schreiber **MÜSSEN** unbekannte Einträge unverändert übernehmen |

Areole schreibt die Einträge in der Reihenfolge `mimetype`, `areole.json`, `meta.json`,
`preview.png`, `media/…` (nach ID sortiert), `icons/…` (nach Signatur nummeriert), unbekannte
Einträge (sortiert); bereits
komprimierte Medien (PNG, JPEG, GIF, WebP) werden gespeichert statt komprimiert. Ohne
Änderung entstehen dieselben Bytes.

## 2. `areole.json`

UTF-8, ein JSON-Objekt. Areole schreibt **alle Schlüssel alphabetisch sortiert** (auf
jeder Ebene), 2 Leerzeichen Einrückung, `\n`, mit abschließendem Zeilenumbruch – die
Datei ist dann mit `jq -S` identisch und Git zeigt nur echte Änderungen. Leser DÜRFEN
sich auf keine Reihenfolge verlassen.

```json
{
  "format": "areole",
  "generator": "Areole",
  "map": { "root": { "id": "T000", "text": "Sommerfest" }, "…": "…" },
  "media": {
    "CBC93AB3-2E9C-4C75-8FAF-80EEBC614AFD": {
      "path": "media/CBC93AB3-2E9C-4C75-8FAF-80EEBC614AFD.png",
      "type": "image/png"
    }
  },
  "version": "1.1"
}
```

| Schlüssel | Typ | Bedeutung |
|---|---|---|
| `format` | `"areole"` | Kennung (**MUSS**) |
| `version` | `"<Haupt>.<Unter>"` | Format-Version (**MUSS**), siehe Abschnitt 3 |
| `generator` | Text | Erzeuger, nur Info |
| `map` | Objekt | Die Map (Abschnitt 2.2, **MUSS**) |
| `media` | Objekt | Medien-ID → `{path, type, name?}` |

### 2.1 Werte

- **Farben:** CSS-Hex `#rrggbb` (deckend) oder `#rrggbbaa` (`aa` = Deckkraft, `00` =
  durchsichtig); Leser SOLLEN auch `#rgb` verstehen.
- **Datum/Zeit:** ISO 8601 `2026-11-02T08:00:00` **ohne Zone = Ortszeit** (wie Termine im
  Kalender); mit `Z` = UTC. Millisekunden nur, wenn vorhanden.
- **Längen:** Millimeter (Zahl). Ganze Zahlen ohne `.0`.
- **Symbole** (`icons`, `markers…icon`): Namen aus dem Areole-Katalog (2.6). Andere Werte
  (mit `:`) sind fremde Kennungen und bleiben unverändert erhalten.
- **IDs:** beliebiger, in der Map eindeutiger Text. Areole übernimmt IDs aus anderen
  Formaten (z. B. Base64-GUIDs) unverändert. Fehlt eine ID oder ist sie doppelt, vergibt
  der Leser eine neue.
- **Medien-IDs:** `[A-Za-z0-9._-]+`, Areole erzeugt GUIDs in Großbuchstaben.
- **Standardwerte werden weggelassen:** `false`, leere Listen/Objekte, `inherit`, fehlende
  Werte. Leere Texte (`""`) werden geschrieben – „leer" und „fehlt" sind verschieden.

### 2.2 `map`

| Schlüssel | Typ | Bedeutung |
|---|---|---|
| `root` | Zweig | Hauptthema mit dem ganzen Baum (**MUSS**) |
| `floating` | Liste von Zweigen | freie Zweige (Lage relativ zur Mitte des Hauptthemas) |
| `relationships` | Liste | Verbindungen und Aufgaben-Abhängigkeiten (2.4) |
| `boundaries` | Liste | Umrandungen (2.4) |
| `metadata` | Objekt | `title`, `author`, `company`, `keywords`, `description`, `created`, `modified` |
| `background` | Farbe | Hintergrund der Map |
| `backgroundImage` | Objekt | Hintergrundbild: `media` (Medien-ID), `tile` (`center`·`stretchFit`·`noFlip`·`flipX`·`flipY`·`flipXY`·`watermark`), `transparency` 0…100 |
| `design` | Text | Areole-Map-Design (`classic`, `intsode`, `tinte`, `kaktus` …) |
| `style` | Objekt | Stile je Ebene (2.5) |
| `markers` | Objekt | Markierungsliste/Legende (2.5) |
| `tagColors` | Objekt | Tag → Farbe |
| `taskHighlights` | Wahrheitswert | Aufgaben-Hervorhebung in allen Zweigen (fehlt: nur aufgerollte Zweige) |
| `taskHighlightColors` | Objekt | Farben der Aufgaben-Hervorhebung, fehlt = Standard: `pastDue`, `atRisk`, `completed` je Farbe oder `false` (nicht hervorheben) |
| `calendar` | Objekt | Map-Kalender: `days` (7 Ziffern Sonntag … Samstag, 1 = Werktag, dann je Feiertag `;` + OLE-Datum – wie im .mmap-Format), `workHours` (1…24) |
| `customIcons` | Objekt | Bilder eigener Symbole: Signatur (wie in `icons` nach `custom:`) → `{path, type}` (ZIP-Eintrag `icons/<n>.<endung>`, MIME-Typ) |
| `views` | Objekt | Ansichtsdaten (2.7): Ein-/Ausblenden, gespeicherte Abfragen, Folien, Analyseansichten |

### 2.3 Zweig

```json
{
  "id": "T003",
  "text": "Mit allem",
  "icons": ["FlagRed", "Check"],
  "image": { "media": "CBC9…6AFD", "width": 20, "height": 20, "position": "above" },
  "link": { "url": "Unterlagen/plan.pdf", "absolute": false },
  "notes": {
    "html": "<html xmlns=\"http://www.w3.org/1999/xhtml\"><p><b>Fett</b> &amp; mehr</p></html>",
    "text": "Fett & mehr"
  },
  "properties": [{ "name": "Gewicht", "type": "number", "value": "1.25" }],
  "formulas": ["[Gewicht]=SUM(Children[Gewicht])"],
  "task": { "progress": 50, "priority": 2, "start": "2026-11-02T08:00:00",
            "due": "2026-11-20T17:30:00", "durationMinutes": 480, "resources": ["Kim"] },
  "callouts": [{ "id": "T004", "text": "Hinweis" }],
  "children": []
}
```

| Schlüssel | Typ | Bedeutung |
|---|---|---|
| `id`, `text` | Text | **MUSS** |
| `textMissing` | `true` | Zweig hat gar keinen Text (Hauptthema grau als Platzhalter) |
| `font` | Zeichenformat | `family`, `size` (pt), `bold`, `italic`, `underline`, `strikethrough`, `color` |
| `textRanges` | Liste | Zeichenformat pro Wort: `{from, to, font}`; Zeichen `from…to` **einschließlich**, UTF-16-Index |
| `notes` | Objekt | `html` = XHTML-Fragment (**maßgeblich**), `text` = Klartext (abgeleitet, für Diffs und einfache Werkzeuge; gilt nur ohne `html`) |
| `link` | Objekt | `url` (Web, `mailto:`, Datei relativ zum Map-Ordner, Zweig `#xpointer(…)`), `absolute` (Standard `true`) |
| `moreLinks` | Liste | weitere Links `{url, absolute?, id?}` (der erste steht in `link`) |
| `label` | Text | Beschriftung (Anker, z. B. für den Web-Export) |
| `comments` | Liste | Kommentare `{text, date, author?, email?}`, älteste zuerst |
| `reminder` | Objekt | Erinnerung: `due`, `subject`, `leadMinutes` (Vorlauf, 0 = zum Termin), `recurrence` (`daily`·`weekly`·`monthly`·`yearly`), `snoozeUntil`, `dismissed` |
| `attachments` | Liste | `{name, media}` |
| `image` | Objekt | `media`, `width`/`height` (mm), `position` = `left`·`right`·`above`·`below` |
| `icons`, `tags` | Listen | Symbole (Namen), Tags |
| `task` | Objekt | `progress` 0…100 (Haken = 100), `priority` 1…9, `start`, `due`, `durationMinutes`, `effortMinutes`, `resources`, `resourceLoads` (Belastung in % je Ressource, nur ≠ 100), `milestone`, `rollup` (Aufrollen-Zweig: Werte aus den Unterzweigen), `computed` (Werte berechnet, schreibgeschützt) |
| `properties` | Liste | `{name, value, type}`; `type` = `text`·`number`·`date`·`currency`·`boolean`; Zahlen mit Punkt, Datum ISO 8601 |
| `formulas` | Liste | Formeln `[Ziel]=SUM(Children[Wert])` (SUM, AVERAGE, COUNT, MIN, MAX; Self, Parent, Children, Descendants …); das Ziel ist eine Eigenschaft mit dem zuletzt berechneten Wert |
| `fill`, `line` | Farbe | Füll- und Linienfarbe |
| `smartFill` | Liste | Bedingte Füllfarbe `{formula, color}` (höchstens 3, die letzte erfüllte gewinnt; `formula` wie `[Gewicht]>2`) |
| `shape` | Text | `rectangle`·`roundedRectangle`·`line`·`ellipse`·`capsule`·`hexagon`·`none`·`octagon`·`circle`·`diamond`·`data`·`database`·`predefinedProcess`·`document` |
| `layout` | Text | Anordnung der Unterzweige: `map`·`right`·`left`·`treeRight`·`treeLeft`·`orgChartDown`·`orgChartUp`·`timeline` |
| `collapsed` | `true` | eingeklappt |
| `hidden`, `faded` | `true` | Filterzustand: ausgeblendet (samt Unterzweigen) bzw. abgeblendet |
| `ignoreFilters` | `true` | „Filter ignorieren": Filter blenden den Zweig nie aus oder ab |
| `offset` | Objekt | `x`, `y` in mm relativ zur Mitte des Elternzweigs, `pinned` = Hauptzweig frei positioniert |
| `numbering` | Objekt | `depth`, `styles` (je Ebene `1`·`A`·`a`·`I`·`i`·leer), `separators`, `levelTexts`, `repeat` (3 = 1.2.3, 0 = nur eigene Ebene) |
| `branchLine` | Text | Linie zu den Unterzweigen: `none`·`straight`·`arc`·`curve`·`elbow`·`roundedElbow`·`shearedElbow`·`angle` |
| `width`, `childSpacing`, `siblingSpacing` | mm | Breite, Abstand zu/zwischen Unterzweigen |
| `callouts` | Liste von Zweigen | Anmerkungen am Zweig |
| `children` | Liste von Zweigen | Unterzweige |

**Notiz-HTML:** XHTML-Fragment mit Wurzel `<html xmlns="http://www.w3.org/1999/xhtml">`.
Üblich: `p`, `br`, `span style`, `b`/`strong`, `i`/`em`, `u`, `s`, `ul`/`ol`/`li`, `a`,
`table`, `img`. Areole schreibt Notizen anderer Programme unverändert zurück.

### 2.4 Verbindungen und Umrandungen

Verbindung: `id`, `from`, `to` (**MUSS**), `label`, `color`, `lineShape`
(`bezier`·`straight`·`angled`·`curved`·`rightAngle`), `startArrow`/`endArrow`
(`none`·`arrow`·`openArrow`·`stealth`·`diamond`·`oval`), `dash`
(`solid`·`roundDot`·`squareDot`·`dash`·`dashDot`·`longDash`·`longDashDot`·`longDashDotDot`),
`lineWidth` (pt), `control1`/`control2` (`{x, y}` mm, gelten ab dem jeweiligen Endpunkt),
`autoRoute` (`false` = von Hand geformt), `dependency`
(`finishToStart`·`startToStart`·`finishToFinish`·`startToFinish`; dann ist `from` der
Vorgänger und die Verbindung eine Aufgaben-Abhängigkeit), `labelId` (ID des
Beschriftungs-Ankers: weitere Verbindungen können an der Beschriftung beginnen oder enden).

Umrandung: `topic` (ID, **MUSS**), `fill`, `line`, `shape` (`lines`·`zigzag`·`scallops`·
`waves`·`curvedLine`·`rectangle`·`curvedRectangle`·`summaryShearedElbow`·`summaryElbow`·
`summaryArc`·`summaryCurve`), `dash`, `lineWidth`, `id` (Ziel von Verbindungen) und
`summary` (Zusammenfassung: ein Zweig wie in 2.3 samt Unterzweigen, an der Klammer; nur bei den
Klammer-Formen `summary…` sichtbar).

### 2.5 Stile und Markierungsliste

`style`: Standardformate je Ebene – `central` (Hauptthema), `main` (Hauptzweige), `sub`,
`deep` (ab Ebene 3), `callout`, `floating`, `calloutSub`, `floatingSub`, `floatingDeep`,
`orgChart`/`timeline` (Listen je Ebene). Jedes mit `fill`, `line`, `fontColor`,
`fontSize`, `fontFamily`, `bold`, `italic`, `shape` (auch `inherit`), `branchLine`,
`marginLeft/Right/Top/Bottom`, `padding`, `width`, `siblingDistance`, `centerText`. Dazu
`hideCollapseSign`, `flowchart` (Flussdiagramm/Konzept-Map), `relationship` (`color`, `dash`, `width`, `shape`, `start`, `end`) und
`boundary` (`shape`, `dash`, `width`).

`markers`: `groups` (`{name, exclusive, id?, items:[{icon, name, id?}]}`; `exclusive` =
höchstens ein Symbol der Gruppe je Zweig), `singleIcons`, `fillColors`/`textColors`
(`items:[{color, name}]`), `progress`/`priorities` (`items:[{value, name}]`),
`resources` (`items:[{name, availability?}]`, Verfügbarkeit in Stunden je Woche) – jeweils
mit optionaler Überschrift `name`.

### 2.6 Symbol-Katalog

`Unknown SmileyHappy SmileyNeutral SmileySad SmileyAngry SmileyScreaming Clock Calendar
Letter Email Mailbox Megaphone House Rolodex Dollar Euro FlagRed FlagBlue FlagGreen
FlagBlack FlagOrange FlagYellow FlagPurple TrafficLightsRed Marker1 … Marker7 Resource1
Resource2 PadlockLocked PadlockUnlocked ArrowUp ArrowRight ArrowLeft ArrowDown TwoEndArrow
Phone Cellphone Camera Fax Stop ExclamationMark QuestionMark ThumbsUp ThumbsDown OnHold
Hourglass Emergency NoEntry Bomb Key Glasses JudgeHammer Rocket Scales Redo Lightbulb
CoffeeCup TwoFeet Meeting Check Note Book MagnifyingGlass BrokenConnection Information
Folder` (Quelle: `lib/format/stock_icons.dart`, Liste `areoleIconNames`).

### 2.7 Ansichten (`views`)

| Schlüssel | Typ | Bedeutung |
|---|---|---|
| `hiddenElements` | Liste | Ein-/Ausblenden: ausgeblendete Elementklassen (`icons`, `tags`, `images`, `taskInfo`, `notesIcons`, `linkIcons`, `slideIcons`, `formulaIcons`, `reminders`, `attachments`, `labels`, `comments`, `tagGroupNames`, `revision`, `topicPins`, `callouts`, `relationships`, `floatingTopics`). Fehlt der Schlüssel, gilt die Vorgabe (nur `revision` aus); sonst ist die Liste vollständig (leer = alles sichtbar) |
| `queries` | Liste | Gespeicherte Abfragen `{id, name, query}`; `query` = Kriterien des Power-Filters: `icons`, `tags`, `priorities`, `percentages`, `resources`, `categories` (sortierte Listen), `markersMatchAll`, `start`/`end` (`today`·`thisWeek`·`custom` …) mit `startFrom`/`startTo` bzw. `endFrom`/`endTo`, `duration`/`effort` mit `durationUnit`/`effortUnit` (`minute`·`hour`·`day`·`week`·`month`, Standard `hour`) und `durationCompare`/`effortCompare` (`greaterThan`·`lessThan`·`equalTo`), `milestone`, `pastDue`, `atRisk`, `critical`, `properties` (`hyperlink`·`notes`·`attachments`·`bookmarks`·`labels`·`alert`), `propertiesMatchAll`, `expandMatches` (Standard `true`), `text` |
| `slides` | Liste | Folien `{id, name, topic?, viewIndex?, offsetX?, offsetY?, scale?}`; `topic` = gezeigter Zweig (fehlt = Hauptthema) |
| `analyses` | Liste | Analyseansichten `{name, type (twoAxis·segmented·quadrant), settings, x, y, areas, icons, level, extra?, placements?}`; `x`/`y` = Achsen `{name, high, low, highIsGood}`, `areas` = Beschriftungen oben links … unten rechts, `placements` = Zweig-ID → `{x, y, status}` (0…100, `inuse`·`used`·`notused`) |

## 3. Versionen und Kompatibilität

`version` = `<Haupt>.<Unter>`, aktuell **1.1**.

- **Unterversion** (1.1, 1.2 …): nur **neue, optionale** Schlüssel, ZIP-Einträge oder
  Medien. Bestehende Felder ändern ihre Bedeutung nicht, Aufzählungen bekommen **keine**
  neuen Werte (neue Werte kommen in ein neues Feld, das alte Feld behält einen
  verständlichen Ersatzwert).
- **Hauptversion** (2.0 …): alles, was ältere Leser falsch verstehen würden.

Regeln für **Leser**:

1. Andere `format`-Kennung oder unlesbare Version → Datei ablehnen.
2. Höhere **Haupt**version → ablehnen mit Hinweis „neuere Areole-Version".
3. Höhere **Unter**version → normal lesen; unbekannte Schlüssel (auf jeder Ebene, auch in
   bekannten Unterobjekten wie `task` oder Listeneinträgen wie `properties`) und
   unbekannte ZIP-Einträge **MÜSSEN** erhalten bleiben.

Regeln für **Schreiber**:

1. Bekannte Felder werden aus dem Modell geschrieben (gelöschte Werte verschwinden).
2. Unbekannte Schlüssel der gelesenen Datei werden **unverändert zurückgeschrieben** –
   auch wenn das umgebende bekannte Objekt sonst leer ist. In Listeneinträgen ohne eigene
   ID (z. B. `properties`) nur, solange die Liste gleich lang bleibt.
3. Medien, auf die beim Lesen kein bekanntes Feld zeigte (gehören zu Erweiterungen),
   bleiben erhalten; Medien, deren Verweis der Nutzer gelöscht hat, entfallen.
4. Die Versionsangabe bleibt mindestens die der gelesenen Datei (gleiche Hauptversion):
   Wer eine 1.3-Datei mit einem 1.0-Programm speichert, schreibt `"1.3"`.

## 4. `meta.json`

Abgeleitet beim Speichern, für Vorschauen und Suche ohne das ganze Modell:
`{"format": "areole", "version": "1.0", "title": "…", "topics": 42, "modified": "…"}`.
Leser DÜRFEN sie ignorieren; Schreiber erzeugen sie neu.

## 5. Erkennung am Inhalt

1. ZIP (`PK\x03\x04`) mit Eintrag `mimetype` = MIME-Typ **oder** mit Eintrag
   `areole.json` → `.areole`.
2. Die Endung ist nur ein Hinweis (Messenger und Android liefern oft keine oder falsche).

## 6. Änderungen

| Version | Datum | |
|---|---|---|
| 1.0 | 04.11.2026 | Erste Fassung |
| 1.1 | 19.11.2026 | Neue optionale Schlüssel: `moreLinks`, `label`, `comments`, `reminder`, `smartFill`, `ignoreFilters`, `task.rollup`/`computed`/`resourceLoads`, Umrandung `id`/`summary`, Verbindung `labelId`, Map `calendar`, `backgroundImage`, `customIcons` (+ ZIP-Einträge `icons/`), `views`, Markierungsliste `availability` |
