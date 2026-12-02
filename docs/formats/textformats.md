# Text-Formate: Mermaid, PlantUML, Markdown-Varianten, OPML

Paket `textformats` (Branch `feat/fmt-textformats`). Code in `lib/format/textformats/`,
kleine Ergänzungen in `lib/format/opml/` und `lib/format/markdown/markdown_import.dart`,
Tests in `test/formats/textformats/`, Fixtures in `test/fixtures/textformats/`.

## Überblick

| Format | ID | Endungen | Lesen | Schreiben |
|---|---|---|---|---|
| Mermaid-Mindmap | `mermaid` | `.mmd`, `.mermaid` | ja | ja |
| PlantUML-Mindmap | `plantuml` | `.puml`, `.plantuml` | ja | ja |
| Markdown-Varianten (Markmap, Obsidian, Logseq) | `markdown` | `.md` | ja (über den Markdown-Import) | wie Markdown |
| OPML (Workflowy, Dynalist, OmniOutliner …) | `opml` | `.opml` | ja | ja |

## Areole-Kommentare (Zusatzdaten)

Mermaid und PlantUML tragen nur Text, Baum, Form und teils Symbol, Farbe, Link. Alles
Weitere schreibt Areole als einzeiliges JSON in Kommentare (`text_extras.dart`):

```
mindmap
  %% areole-map: {"relationships":[…],"v":1}     ← Verbindungen, Umrandungen, Design …
  Reise
    Zelt
    %% areole: {"notes":{…},"task":{"progress":0}} ← alles, was die Zeile nicht zeigt
```

PlantUML: `' areole-map: {…}` bzw. `' areole: {…}`.

- JSON-Schlüssel wie in `.areole` (`topicToJson`/`mapToJson` aus `areole_json.dart`).
  Was die Datei sichtbar trägt, steht nicht doppelt drin. `%` steht als `\u0025`, damit
  Mermaid keine Direktive `%%{` sieht.
- **Das Sichtbare gewinnt:** Je Gruppe (Form, Symbole, Zeichenformat, Farbe, Link,
  Seite) wird der Kommentar nur übernommen, wenn er dasselbe Sichtbare ergäbe. Wurde
  die Datei in einem anderen Programm geändert (z. B. `(Kapsel)` → `[Kapsel]`), gilt die
  Datei; Notiz, Aufgabe usw. aus dem Kommentar bleiben.
- IDs stehen nur drin, wenn etwas auf den Zweig verweist (Verbindung, Umrandung, Link).
  Beim Lesen bekommen alle anderen Zweige neue IDs; `adopt` übernimmt die Quellen deshalb
  über die Lage im Baum (`adoptByPosition`).
- Freie Zweige: Mermaid erlaubt nur eine Wurzel → Hauptzweig mit `"floating": true`;
  PlantUML schreibt sie als weitere `*`-Wurzel (ohne Kommentar).
- Abschalten: `MapWriteOptions(textExtras: false)` (im Format-Dialog von „Speichern unter"
  das Häkchen „Areole-Zusatzdaten als Kommentar mitschreiben"; gilt danach auch für Strg+S
  dieser Map) bzw. fest `MermaidFormat(areoleComments: false)`. `losses(map, options:)`
  rechnet mit dem Schalter.

## Mermaid

Syntax geprüft gegen Mermaid **12.3.0** (Quelle der Grammatik `mindmap.jison` im Paket,
Doku `docs/syntax/mindmap.md`).

| Mermaid | Areole |
|---|---|
| Einrückung (Zeichen, wie Mermaid: Eltern = letzter Knoten mit kleinerer Einrückung) | Baum; weitere Wurzeln (ungültig in Mermaid) → freie Zweige |
| `text` (ohne Rahmen) · `[eckig]` · `(rund)` · `((Kreis))` · `{{Sechseck}}` | Standard · Rechteck · abgerundet · Ellipse · Sechseck |
| `))Knall((`, `)Wolke(` | Standard; Form bleibt in der Quelle und wird zurückgeschrieben |
| `id[Text]`, `["Text"]`, ``["`Markdown`"]`` (auch mehrzeilig) | ID bleibt in der Quelle |
| `**fett**`, `*kursiv*` (Mermaid liest jeden Text als Markdown) | Zeichenformat (fett/kursiv) |
| `<br>`, `#40;`, `&amp;`, `&#38;` | Zeilenumbruch bzw. Zeichen |
| `::icon(fa fa-flag)` (ein Symbol je Knoten) | Symbol über `mermaidIcons` (Font Awesome); unbekannte bleiben in der Quelle |
| `:::klasse` | bleibt in der Quelle |
| YAML-Kopf `title:` · `config:` | Dokumenttitel · bleibt |
| `%%{init: …}%%`, `%% Kommentar` | bleiben (vor `mindmap` bzw. vor dem Zweig) |

**Schreiben:** 2 Leerzeichen je Ebene, Rahmen nur bei passender Areole-Form, Texte mit
Klammern in Anführungszeichen. Maskiert wird als `#<Zahl>;`, wo Mermaid sonst Syntax,
HTML oder Markdown sähe: `<`, `>`, `*`, `_`, Backtick, Backslash und `~` immer, `( ) [ { }` ohne Rahmen, `#` vor
`\w+;` bzw. als Überschrift am Anfang, `-`/`+`/`1.` am Anfang (Liste), `&` vor
Entities, `%%`, Rand-Leerzeichen, leerer Text (`#8203;`). Unveränderte Zweige werden
Zeichen für Zeichen wie gelesen geschrieben.

## PlantUML

Syntax geprüft mit **PlantUML 1.2026.9** (`P:\programs\plantuml\plantuml.jar`).

| PlantUML | Areole |
|---|---|
| `*` (OrgMode), `+`/`-` (rechts/links), eingerückte `*` (Markdown) | Baum, Schreibweise bleibt beim Zurückschreiben |
| mehrere `*`-Wurzeln | freie Zweige |
| `left side` / `right side` (gilt bis zum nächsten Wechsel, auch über Wurzeln) | Hauptzweig links: `offsetX = -30, offsetY = 0` (wie die Referenz: CX ±30) |
| `[#Orange]`, `[#FFBBCC]`, `[#abc]`, `[#RRGGBBAA]` | Füllfarbe (148 CSS-Namen); Verläufe u. Ä. bleiben roh |
| `_` (ohne Kasten) | Form „Linie“ |
| `:mehrzeilig …;` | Zeilenumbrüche |
| Creole `**` `//` `__` `--`, `<b> <i> <u> <s>` | fett, kursiv, unterstrichen, durchgestrichen |
| `<&flag>` am Anfang | Symbole über `plantumlIcons` (OpenIconic), mehrere möglich |
| `[[url Text]]` als ganzer Text | Link (relativ/absolut erkannt) |
| `<:1f600:>`, `<U+0041>`, `&#65;`, `~x`, `\n` | Zeichen bzw. Zeilenumbruch |
| `title …` | Dokumenttitel |
| `<style>…</style>`, `skinparam`, `legend…endlegend`, Richtung, `'`/`/' '/`-Kommentare | bleiben erhalten |

**Schreiben:** Maskiert wird mit `<U+XXXX>` (PlantUML löst das erst nach Creole auf):
`< ~ \ [ ]` immer, `& ` vor `#`, `* / _ - "` doppelt bzw. am Rand eines Abschnitts,
`# = | ! @ ' + :` am Zeilenanfang, `;` am Zeilenende mehrzeiliger Texte, Rand-Leerzeichen.

## Verlustliste

Beide Formate melden Verluste per Probe-Rundlauf (`lossesByRoundTrip`) – genau das, was
beim Wiederöffnen fehlt.

| | Mit Areole-Kommentaren (Standard) | Ohne Kommentare |
|---|---|---|
| Mermaid | Bilder, Anhänge (Mediendaten) | alles außer Baum, Text, Form (4 Formen), einem Symbol, fett/kursiv, Titel; freie Zweige werden Hauptzweige |
| PlantUML | Bilder, Anhänge | alles außer Baum, Text, freien Zweigen, Füllfarbe (deckend), ohne Kasten, Symbolen (OpenIconic), fett/kursiv/unterstrichen/durchgestrichen, Link, Seite, Titel |

Beispiel „alle Merkmale“ ohne Kommentare (Mermaid): Anmerkung, Notiz, Zeichenformat,
Link, Symbol, Tag, Fortschritt, Priorität, Termin, Dauer, Ressource, Meilenstein,
Eigenschaft, Formel, Zweigfarbe, Zweigform, Anordnungen, eingeklappt, Filter, Positionen,
Nummerierung, Linienwerte, Verbindungen, Abhängigkeit, Umrandung, Dokumenteigenschaften,
Design, Markierungsliste. Symbole ohne Gegenstück (Flaggen-Farben, Smileys bei PlantUML)
werden als Verlust gemeldet.

## Markdown-Varianten (`markdown_dialects.dart`)

Geprüft mit Markmap (REPL-Beispiel), Obsidian (Gliederung mit YAML-Kopf, Plugin
„Enhancing Mindmap“ mit `mindmap-plugin: basic`), Logseq-Seiten. Befund vorher: der
YAML-Kopf wurde zur Notiz des Hauptthemas, `<!-- markmap: fold -->` blieb im Text,
Logseq-Eigenschaften und `TODO`/`DONE` blieben Text bzw. Notiz.

Jetzt (eigene Erkennung, vom Markdown-Import nach dem KI-Markdown aufgerufen):
- YAML-Kopf: `title` → Titel (und Hauptthema ohne eigenes `#`), `tags` → Tags am
  Hauptthema, `author`; Rest übergangen.
- Markmap `<!-- markmap: fold -->` → eingeklappt (Zuordnung über die Reihenfolge der
  Überschriften/Listeneinträge).
- Logseq: Blöcke mit Tabs/Leerzeichen, `key:: value` → Eigenschaften (`collapsed::` →
  eingeklappt, `id::`/`heading::` entfallen), Seiten-Eigenschaften → Hauptthema
  (`title::`, `tags::`), `TODO DOING NOW LATER WAITING` → Haken offen, `DONE` → erledigt,
  `[#A]`–`[#C]` → Priorität 1–3, `SCHEDULED:`/`DEADLINE:` → Start/Fällig, Folgezeilen →
  Notiz, `#tag`/`#[[tag]]` → Tags. Erkannt nur ohne Markdown-Überschriften.
- XMind-Markdown (`#` Wurzel, `##`…) und Areoles eigener Export liefen schon.
- Am KI-Markdown (`ai_markdown*.dart`) war nichts nötig.

## OPML (`lib/format/opml/`)

| OPML | Areole |
|---|---|
| `_note` (Workflowy, Dynalist), `note` (ältere Dynalist-Dateien) | Notiz |
| `_complete="true"` (Workflowy), `complete="true"`, `checkbox="true"` (Dynalist), `_status="checked/unchecked/indeterminate"` (OmniOutliner) | Fortschritt 100/0/50; Areole schreibt `_complete`, `_status` und für Zwischenstände `_areoleProgress` |
| `category="/a,/b"` | Tags |
| `head/expansionState` (Zeilennummern der sichtbaren Gliederung, Spezifikation) | eingeklappt |
| `ownerName`, `dateCreated` | Autor, Erstelldatum |
| `type="link"` + `url`, `htmlUrl` | Link, relativ bleibt relativ |
| unbekannte Attribute (`colorLabel`, `_mirrorRoot`, `created` …), Kopf-Elemente (`ownerEmail` …) | bleiben erhalten (`ForeignSource('opml', …)`) |

Bleibt Verlust bei OPML: Notiz-Formatierung, Zeichenformat, Symbole, Priorität, Termine,
Eigenschaften, Farben, Formen, Anmerkungen, Verbindungen, Umrandungen u. a.

## Abnahme (2026-11-04)

Die Originalprogramme sind Renderer ohne eigenes Speichern; geprüft wird deshalb: Jede von
Areole geschriebene Datei rendert fehlerfrei, und Dateien aus der Dokumentation bzw. in
allen Schreibweisen werden gelesen.

- **Mermaid:** `@mermaid-js/mermaid-cli` 12.2.0 mit Mermaid 12.3.0 (per npm in einem
  Temp-Ordner, Chrome des Systems). 83 Dateien je Variante (mit/ohne Kommentare): Map mit
  allen Merkmalen, 25 Zufalls-Maps, 5 Beispiel-Maps, 50 Packlisten, 2 bearbeitete Fixtures
  → **166/166 ohne Fehler**. Gegenprobe: eine kaputte Datei meldet „Parse error“.
  Sichtprüfung PNG (Formen, Sonderzeichen, `&amp;` wörtlich, Zeilenumbruch, fett/kursiv).
  Font-Awesome-Symbole zeigt die CLI ohne Icon-Paket nicht an (wie Mermaid vorgesehen).
- **PlantUML:** 1.2026.9 (`-checkonly -failfast2`, dann `-tpng`): 84 Dateien je Variante
  (zusätzlich 3 bearbeitete Fixtures) → **168/168 ohne Fehler**; Gegenprobe mit kaputter
  Datei: Exit 200. Sichtprüfung PNG (Farben, ohne Kasten, Creole, Link, Seiten, zweite
  Wurzel, Titel, Stil-Block).
- Dateien neu erzeugen: `flutter test test/formats/textformats/abnahme_dump_test.dart
  --dart-define=TEXTFORMATS_DUMP=build/textformats_abnahme`, dann
  `java -jar P:\programs\plantuml\plantuml.jar -checkonly -failfast2 <ordner>\*.puml` bzw.
  mermaid-cli (`renderMermaid` aus `@mermaid-js/mermaid-cli` mit einem Browser für alle
  Dateien).
