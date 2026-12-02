# JSON Canvas / Obsidian (.canvas)

Spezifikation 1.0: https://jsoncanvas.org/spec/1.0/ (MIT). Format-ID `canvas`,
Code in `lib/format/canvas/`, Tests in `test/formats/canvas/`.

## Dateien

| Datei | Inhalt |
|---|---|
| `canvas_format.dart` | `CanvasFormat` (lesen + schreiben, `writableFeatures` = alle), Erkennung am Inhalt |
| `tree_from_graph.dart` | **wiederverwendbar** (draw.io, Excalidraw): Baum aus Knoten mit Rechteck + Kanten |
| `canvas_reader.dart` / `canvas_writer.dart` | Canvas ↔ `MindMap` |
| `canvas_text.dart` | sichtbarer Text eines Knotens ↔ Zweig, Knotengröße schätzen |
| `canvas_markdown.dart` | Markdown maskieren, Notiz-XHTML ↔ Markdown |
| `canvas_layout.dart` | Areole-ähnliche Anordnung in reinem Dart (die Layout-Engine braucht Flutter) |
| `canvas_colors.dart` | Farben `"1"`–`"6"` (Obsidian-Werte) ↔ ARGB |
| `canvas_source.dart` | Rohdaten an den Modellobjekten, Prüfwerte, `withCanvasFiles` |

## Lesen

- **Baum** (`treeFromGraph`): Wurzel = Knoten ohne eingehende Kante; bei mehreren der,
  der am meisten erreicht, dann der größte, dann der zentralste. Breitensuche über die
  Kanten in Datei-Reihenfolge, die erste Kante, die einen Knoten erreicht, wird Eltern-
  kante. Pfeil nur am Anfang (`fromEnd: arrow`, `toEnd: none`) dreht die Richtung.
  Übrige Knoten → weitere Wurzeln = freie Zweige (Offset aus der Lage). Übrige Kanten →
  Verbindungen (Beschriftung, Farbe, Pfeile).
- **Reihenfolge der Kinder:** fremde Dateien nach Lage (Hauptzweige im Uhrzeigersinn ab
  12 Uhr wie in Areole, sonst von oben nach unten bzw. links nach rechts); Dateien mit
  Areole-Marker nach Kanten-Reihenfolge.
- **Hauptzweige** bekommen den Offset aus der Lage zum Hauptthema (Seite links/rechts).
- **Textknoten:** erste nicht leere Zeile = Zweigtext (Überschrift-`#` fällt weg,
  `[Text](Ziel)` und `[[Notiz|Text]]` werden Link), ein `![|Breite](data:…)` wird Bild,
  der Rest ist die Notiz (Markdown → XHTML: Absätze, Listen, Überschriften, Zitate, Code,
  fett/kursiv/durchgestrichen, Links).
- **`link`-Knoten** → Zweig mit Link (Text = URL). **`file`-Knoten** → mit Auflöser
  (`withCanvasFiles((pfad) => bytes, () => format.read(…))`): Bilder werden Bilder, andere
  Dateien Anhänge (außer `.md`); ohne Auflöser relativer Link `Pfad#Unterpfad`.
- **Gruppen:** umschließt eine Gruppe genau einen Teilbaum → Umrandung (Farbe); sonst
  bleibt sie roh erhalten (Lage, Beschriftung).
- **Farben:** Knotenfarbe → Linienfarbe + helle Füllung; `"1"`–`"6"` mit den
  Obsidian-Werten.
- Unbekannte Knotentypen, Kanten zu Gruppen und unbekannte Schlüssel bleiben roh erhalten.

## Schreiben

- Jeder Zweig wird ein Textknoten: Hauptthema als `# Überschrift`, Symbole als Emoji
  vor dem Text, Link als `[Text](Ziel)`, Bild als Data-URI, Notiz als Markdown.
  Markdown-Zeichen im Zweigtext werden maskiert (`\*`, `\#tag`, `1\.` …); Wikilinks
  bleiben Links.
- **Lage** aus `canvas_layout.dart` (Map links/rechts im Uhrzeigersinn, rechts, links,
  Organigramm, Zeitleiste, Baum; freie Zweige und Anmerkungen am Offset, Offsets ×1,6,
  weil Obsidian größer zeichnet). Knotengröße aus dem Text geschätzt (in Obsidian
  geprüft: kein Knoten mit Scrollbalken).
- **Stehende Knoten:** Knoten aus fremden Dateien und in Obsidian verschobene Knoten
  bleiben stehen (Areole merkt sich unter `areole.at`, wo es selbst angeordnet hat).
  Neue Zweige folgen dem Layout relativ zum Elternzweig und rücken nach unten, bis sie
  nichts verdecken. Wird ein stehender Knoten in Areole umbenannt, wächst er um seine
  Mitte.
- Kanten Eltern → Kind ohne Pfeil (Seiten aus der Anordnung), Anmerkungen als Kante mit
  `areole.kind = "callout"`, Verbindungen mit Beschriftung, Farbe, Pfeilen, Umrandungen
  als Gruppe um den Teilbaum (zuerst in `nodes`, also unten).
- Format wie Obsidian: Tabs, je Knoten/Kante eine Zeile.
- **Fremde Dateien** bleiben so nah wie möglich am Original: unveränderte Knoten behalten
  Text, Typ (`file`/`link`), Farbe, Lage und Reihenfolge; Zusatzfelder nur, wo etwas zu
  erhalten ist. Ergibt das Lesen danach nicht denselben Baum (z. B. neue Reihenfolge),
  schreibt Areole den Datei-Marker und die Kanten in Baum-Reihenfolge.

## Areole-Zusatzfelder

Die Spezifikation erlaubt weitere Schlüssel; **Obsidian 1.15.0 behält sie beim Speichern**
(an Knoten, Kanten und auf oberster Ebene; geprüft mit Verschieben, Text ändern, Färben,
Knoten/Kanten hinzufügen und löschen).

| Ort | Schlüssel `areole` |
|---|---|
| Datei | `version` (`1.0`), `map` (Dokumenteigenschaften, Design, Hintergrund, Markierungsliste, Tag-Farben wie in `.areole`), `media` (Anhänge: `data` Base64, `mime`, `name`) |
| Zweig-Knoten | `kind` (`root`, `callout`), `topic` (Zweig wie in `areole.json`, ohne Kinder; nur was der Knoten nicht genau zeigt), `at` (zuletzt von Areole gesetzte Lage `[x, y, b, h]`), `id` (falls die Knoten-ID abweicht) |
| Kante | `kind` (`relationship`, `callout`), `rel` (Verbindungsformat, das die Kante nicht zeigt) |
| Gruppe | `kind: boundary`, `topic` (Zweig-ID), `boundary` (Umrandungsformat) |

**Regel beim Lesen:** Die Zusatzdaten gelten, solange der sichtbare Inhalt noch dem
entspricht, was Areole daraus erzeugen würde. Wurde der Text, die Farbe oder die Lage in
Obsidian geändert, gewinnt das Sichtbare (Symbole, Aufgaben, Eigenschaften … bleiben).

## Verluste

Areole → .canvas → Areole: **keine** (Kreuzmatrix mit allen Merkmalen, Beispiel-Maps,
lokalen Packlisten, Zufalls-Maps). Was Obsidian nur in den Zusatzfeldern hat (also nicht
anzeigt): Aufgaben, Prioritäten, Termine, Eigenschaften, Formeln, Tags, Formen,
Zeichenformate, Einklappen, Filter, Nummerierung, Anordnung, Verbindungs-/Umrandungs-
format, Anhänge, Design, Dokumenteigenschaften. Andere Canvas-Programme, die unbekannte
Schlüssel verwerfen, verlieren genau diese.

In Obsidian geänderte Zweigtexte verlieren ihre Zeichenformat-Bereiche; Notizen, die in
Obsidian bearbeitet wurden, kommen als einfaches XHTML zurück.

## Abnahme mit Obsidian (2026-11-04)

- **Programm:** Obsidian 1.15.0 (Installer 1.5.3 war schon pro Benutzer installiert; das
  App-Paket 1.15.0 hat Obsidian selbst ins Test-Profil geladen). Eigenes Profil
  `--user-data-dir=<Temp>\obs\profile`, eigener Test-Vault im Temp-Ordner, Fenster
  außerhalb des Bildschirms, Steuerung über das DevTools-Protokoll
  (`--remote-debugging-port`, `--disable-features=CalculateNativeWinOcclusion`,
  `--disable-renderer-backgrounding`). Görans eigenes Profil `%APPDATA%\obsidian` und
  sein Vault blieben unberührt (vorher/nachher verglichen).
- **Areole schreibt → Obsidian zeigt:** neue Map mit allen Merkmalen, die fünf
  Beispiel-Maps, die in Areole bearbeitete Fixture, ein in Areole bearbeitetes freies
  Board und eine zweite Runde (in Obsidian bearbeitet, in Areole ergänzt): alle öffnen
  ohne Fehlermeldung, alle Knoten und Kanten da, Emojis, Data-URI-Bild, Notizen mit
  Formatierung, Gruppen und beschriftete Verbindungen sichtbar, kein Knoten mit
  Scrollbalken (per Skript je Knoten `scrollHeight` gegen `clientHeight` geprüft).
  Bildschirmfotos: `P:\tmp\areole_fmt_canvas_abnahme\shot_*.png`.
- **Obsidian bearbeitet → Areole liest:** siehe Fixture
  `aus_obsidian/sommerfest_in_obsidian_bearbeitet.canvas` und deren Test (Umbenennen mit
  Notiz, Färben, Verschieben, neuer Knoten mit Kante, Löschen kommen an; Symbole aus den
  Zusatzfeldern bleiben).

## In der App

- Vault-Auflöser beim Öffnen (Desktop, `FormatFile.readAt` mit `canvasVaultResolver` aus
  `lib/features/files/disk_sidecars.dart`): Ordner mit `.obsidian` über der Datei, sonst ihr
  Ordner; Pfade aus dem Vault heraus werden nicht gelesen. Android/Web: Datei-Knoten bleiben
  Links.
- Hinweise beim Öffnen (`openNotes`): Gruppen, die keinen Teilbaum umschließen, weitere
  Knoten/Kanten (bleiben roh erhalten) und Datei-Knoten, deren Datei nicht gefunden wurde.
