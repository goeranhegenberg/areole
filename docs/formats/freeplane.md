# FreeMind/Freeplane (`.mm`)

Paket `lib/format/freeplane/`, Format-ID `freeplane`, Tests `test/formats/freeplane/`.

## Lesen und Schreiben

- **Lesen:** FreeMind 0.9/1.0 (`version="1.0.1"`) und Freeplane 1.x
  (`version="freeplane 1.x"`). Erkennung am Inhalt: Wurzel `<map version>` ohne
  Namensraum (WiseMapping hat einen, Wert 0.4).
- **Zurückschreiben** in den Dialekt der Datei: Knoten werden kopiert und nur dort
  geändert, wo das Modell vom gelesenen Stand abweicht. Unbekanntes bleibt stehen
  (Map-Stil, bedingte Stile, Lesezeichen, Zusammenfassungs-Knoten, LaTeX, Skripte,
  Attribut-Formate, `linktarget`, Erstell-/Änderungszeit …).
- **Neue Maps:** `version="freeplane 1.12.15"` (so schreibt Freeplane 1.13 selbst),
  Seiten `left`/`right` und nur Werte, die auch FreeMind 1.0 zeichnet (Formen
  `fork`/`bubble`, Linien ohne `horizontal`/`hide_edge`, Pfeile `Default`/`None`,
  Kontrollpunkte als ganze Pixel). Ohne Map-Stil – Freeplane ergänzt seinen
  Standard beim Öffnen. Erst wenn Freeplane die Datei gespeichert hat, schreibt
  Areole auch Freeplane-Werte (`oval`, `top_or_left` …).
- Ausgabe ASCII mit Zeichenreferenzen (`&#xfc;`), ohne XML-Deklaration.

## Abbildung

| Freeplane | Areole |
|---|---|
| `node`-Baum, `POSITION` (`left`/`right`, `top_or_left`/`bottom_or_right`) | Zweige; Seite = Vorzeichen von `offsetX` (±40 mm, genauer Wert in den Extras) |
| `FOLDED` | `collapsed` |
| `TEXT`, `richcontent TYPE=NODE` (HTML), `LOCALIZED_TEXT` | `text` + `fontRanges` (b/i/u/strike, `span style`, `font`) |
| `richcontent TYPE=NOTE` | `notesXhtml` (Leerraum der HTML-Einrückung bereinigt) |
| `richcontent TYPE=DETAILS` (auch `HIDDEN`) | erste Anmerkung (Callout) des Zweigs; schlichte Anmerkungen (nur Text) werden wieder Details, andere Unterknoten mit Kennzeichen |
| `icon BUILTIN` | Symbole über `freeplaneIcons` (klassisch + **jedes** Areole-Symbol als Emoji-Symbol `emoji-…`); unbekannte bleiben in der Quelle |
| `0%`…`100%`, erweitert `ExternalObject …Progress_tenth_NN.svg` | `task.percentage` (Viertel als Symbol, Zehntel erweitert, sonst Extras); `button_ok` neben `100%` gehört zum Fortschritt |
| `full-1`…`full-9` | `task.priority` |
| Haken | `Check` ↔ `button_ok` (lesen auch `checked`) |
| `LINK` (`#ID` = Zweig) | `hyperlink` (Zweig-Link wie Areole `#xpointer(…[@OId='ID'])`) |
| `attribute` (`FormattedNumber`, `FormattedDate`) | Eigenschaften `number`/`date`/`text` (Typ `currency`/`boolean` über Extras) |
| `TAGS` | `tags`; Tag-Farben im Map-Stil ↔ `tagColors` |
| `arrowlink` (`MIDDLE_LABEL`, Pfeile, `DASH`, `WIDTH`, `SHAPE`, Inklinationen) | Verbindungen (Kontrollpunkte px ↔ mm) |
| `cloud` (`COLOR`, `SHAPE`) | Umrandung (`ARC`/`STAR`/`RECT`/`ROUND_RECT`) |
| `COLOR`, `BACKGROUND_COLOR`, `font`, `edge COLOR/STYLE`, `STYLE`, `MAX_WIDTH` | Schrift, Füll-/Linienfarbe, Form, Linienart, Breite |
| `CHILD_NODES_LAYOUT` | Anordnung (`TOPTOBOTTOM_*` = Map/rechts/links, `LEFTTORIGHT_BOTTOM/TOP` = Organigramm) |
| `hook FreeNode` + Stil `defaultstyle.floating` am Hauptknoten | freie Zweige (`HGAP_QUANTITY`/`VSHIFT_QUANTITY`) |
| `hook FreeNode` sonst | frei positionierter Zweig (`offsetPinned`) |
| Termin `plugins/TimeManagementReminder.xml REMINDUSERAT` | `task.dueDate` |
| `ExternalObject URI` (Bild) | Bild über Nachbardateien (s. u.) |
| `CREATED` am Hauptknoten, `background` im Map-Stil | Erstelldatum, Hintergrund |
| Text mit `=` (Groovy-Formel) | bleibt Text; Areole-Text mit `=` bekommt `FORMAT="NO_FORMAT"` (sonst rechnet Freeplane) |

### Areole-Extras (unsichtbar)

Was Freeplane nicht (genau) trägt, steht als JSON im XML-Attribut `AREOLE` am
`node` bzw. `map` (Felder in `.areole`-Schreibweise, je Feld mit Prüfsumme des
nativen Werts). **Nicht** als Freeplane-Attribute – die sähe der Nutzer.
Geprüft mit Freeplane 1.13.4: unbekannte Attribute an `map`/`node` und unbekannte
Werte im Map-Stil bleiben beim Speichern erhalten; unbekannte **Kind-Elemente**
behält Freeplane auch, FreeMind 1.0.1 bricht daran aber ab („XMLElement cannot be
cast to NodeAdapter") – deshalb nur Attribute. Ändert jemand in Freeplane einen
Wert, passt die Prüfsumme nicht mehr und Freeplanes Stand gilt.

Über Extras: Termine (Start), Dauer/Aufwand, Ressourcen, Meilenstein, Anmerkungen,
Nummerierung, Filterzustand, Formeln, genaue Lage, Abstände, Bildmaße/-lage,
Kapsel/Sechseck-Varianten, nicht darstellbare Linien/Anordnungen, Verbindungs- und
Umrandungsformate, Abhängigkeiten, Dokumenteigenschaften, Map-Design,
Markierungsliste, transparente Farben (in der Datei auf Weiß gemischt).

## Bilder (Nachbardateien)

Freeplane bettet keine Bilder ein (`data:`-URIs zeigt es als Text). Das Format
bleibt bytebasiert; die App reicht Nachbardateien über `SidecarFiles` herein:
`read(bytes, sidecars:)` lädt relative/`file:`-Bilder, `write(map, options:
MapWriteOptions(sidecars:))` legt neue Bilder als `bild-<ID>.<ext>` ab (die App:
`<map>_dateien/`, `lib/features/files/disk_sidecars.dart`; „Speichern unter" in einen anderen
Ordner kopiert die gelesenen Bilder mit). Ohne Nachbardateien (Android, Web): Verweise einer
gelesenen Datei bleiben unverändert stehen, neue Bilder gehen verloren und stehen auf der
Verlustliste (`losses(map, options:)` ohne `sidecars`). Nicht geladene Bilder meldet
`openNotes` („1 Bild (Datei neben der Map) wird nicht angezeigt – der Verweis bleibt
erhalten").

## Verluste

- **Areole → .mm:** Anhänge (Freeplane kennt keine); Bilder ohne Nachbardateien.
  Sonst nichts (Bausatz: alle Merkmale, Beispiel-Maps, 50 Packlisten, Zufalls-Maps).
- **.mm → Areole:** nichts geht verloren (bleibt in der Quelle); ohne Darstellung in
  Areole: Details-Ausblendung, Quell-/Ziel-Beschriftung von Verbindungen,
  Freeplane-Stile/bedingte Stile, LaTeX, Formeln (als Text), Zusammenfassungen,
  Lesezeichen, unbekannte Symbole (z. B. `bee`), Erinnerungs-Wiederholung.
- **Freeplane selbst** ändert beim Speichern: vergibt Farben für neue Tags,
  rechnet Verbindungs-Kontrollpunkte um, ergänzt `SHAPE="ARC"` an Wolken und
  klappte in einer FreeMind-Datei einen Zweig mit Wolke ein. FreeMind-Dateien
  öffnet Freeplane mit dem Hinweis „mit FreeMind erzeugt".

## Abnahme (2026-11-04)

Programme: Freeplane **1.13.4** portabel `P:\programs\freeplane` (JDK 22, Plugins
`codeexplorer` und `ai` deaktiviert, Nutzerordner `P:\programs\freeplane_user` mit
Skript-Freigaben und `skip_template_selection=true`), FreeMind **1.0.1** portabel
`P:\programs\freemind` (Java 8, `-Duser.home=P:\programs\freemind_user`). Beide
laufen unsichtbar auf einem eigenen Windows-Desktop
(`test/formats/freeplane/abnahme/hidden_desktop.ps1`, Bilder per PrintWindow).

Ablauf: `freeplane_abnahme_test.dart` (`FP_SCHRITT=schreiben`) →
`abnahme/fp_abnahme.ps1 -Dir <ordner>` (Freeplane lädt jede Map, Freeplane-PNG,
JSON dessen, was Freeplane sieht, speichert `_fp.mm`) → `FP_SCHRITT=pruefen`.

| Datei | Freeplane 1.13.4 | Areole liest `_fp.mm` | FreeMind 1.0.1 |
|---|---|---|---|
| neue Map mit allen Merkmalen (+ Bild) | öffnet, alles da (Symbole, Fortschritt, Priorität, Termin, Notiz, Details, Tags, Attribute, Wolke, Verbindungen, freie Knoten, Bild) | gleich bis auf Freeplanes Tag-Farben; verloren nur der Anhang (gemeldet) | öffnet nach Rückfrage „konvertieren?", Inhalte da; Log: „Unknown hook FreeNode/ExternalObject" |
| Freeplane-Fixture, in Areole bearbeitet | öffnet, Änderungen da | gleich bis auf Freeplanes Umrechnung eines Kontrollpunkts | – |
| FreeMind-Fixture, in Areole bearbeitet | öffnet (Hinweis FreeMind) | Freeplane klappt „Kind links" ein, Wolke `ARC` | öffnet, Änderungen da |
| 3 Packlisten (.mmap → .mm) | öffnen, Haken (`100%` + `button_ok`), Flaggen | **gleich** | – |

Bilder: `P:\tmp\fp\abnahme\*_fp.png` (Freeplane), `P:\tmp\fp\fm_check\*.png` (FreeMind).
Gefunden und behoben: FreeMind bricht bei Inklinationen mit Einheit („28 pt") und
bei `edge STYLE="horizontal"` ab; Text mit `=` wurde in Freeplane zur Formel.
