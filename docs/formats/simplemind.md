# SimpleMind (.smmx)

Paket `lib/format/simplemind/` (ID `simplemind`), Tests `test/formats/simplemind/`,
Fixtures `test/fixtures/simplemind/` (Herkunft dort im README).

Das Format ist nicht offiziell beschrieben. Abgeleitet aus Dateien, die
**SimpleMind Pro 2.10.1 (build 6693, Windows)** selbst gespeichert hat, aus den
Vorlagen, die SimpleMind mitbringt (nur gelesen, nicht im Repo), aus dem
Vokabular der Programmdatei und aus [jSimpleMind](https://github.com/hervegirod/jSimpleMind)
(BSD-3, nur gelesen) sowie [mindmap-markdown](https://github.com/djsudduth/mindmap-markdown)
(Apache-2.0, nur gelesen).

## Aufbau

- ZIP mit `document/mindmap.xml` (UTF-8 **mit BOM**, CRLF, ein Element je Zeile,
  `<!DOCTYPE simplemind-mindmaps>`) und Bildern `images/<sha1>.png`
  (Name = SHA-1 der Bilddaten, im XML ohne Endung). Areole schreibt genauso.
- `<simplemind-mindmaps generator="SimpleMindWin32" gen-version="2.10.1" doc-version="3">`
  → `<mindmap>` → `<meta>`, `<topics>`, `<relations>`, `<node-groups>`.
- `<meta>`: `guid` (32 Hex), `title text customized`, `images containsImages`,
  `style key="system.natural-material-colors"` (Stilvorlage), `auto-numbering`,
  `scrollstate`, `selection` (verweist auf Datei-IDs), `main-centraltheme id`.
- `<topics>`: **flache Liste**. `<topic id parent guid x y palette colorinfo …>`;
  `parent="-1"` = Wurzel. Die Wurzel aus `main-centraltheme`, alle weiteren
  Wurzeln sind weitere Hauptthemen. SimpleMind nummeriert die `id` bei jedem
  Speichern in Baum-Reihenfolge neu; die `guid` (22 Zeichen base64url) bleibt –
  fehlt aber an manchen neuen Themen und Labels.
- Boolesche Werte schreibt Windows als `True`/`False`, die Mac-Vorlagen als
  `true` – Areole liest beides.

### Attribute und Kinder eines Themas

| SimpleMind | Bedeutung |
|---|---|
| `x`, `y` | **Mitte** des Themas in px bei 100 % (gemessen: Wurzel 500/400, Thema 750/250 liegt genau 250/150 daneben) |
| `text` | `\N` = Zeilenumbruch, `\\` = Backslash, `\x` → `x` (Backslash fällt weg) |
| `textfmt="rtf1"` | nach dem Entschlüsseln schalten `\*` fett, `\/` kursiv, `\_` unterstrichen, `\~` durchgestrichen, `\^` hoch, `` \` `` tief um; im Attribut also `\\*fett\\*`. Windows zeigt das nicht an (Hinweis „kann keinen formatierten Text anzeigen“), behält es aber; Mac/iOS/Android zeigen es |
| `palette`, `colorinfo` | Farbe aus der Stilvorlage (Index); `colorinfo="-1"` = eigene Farben |
| `<style borderstyle>` | `sbsRoundRect sbsHalfRound sbsDropRoundRect sbsEllipse sbsCircle sbsRectangle sbsDiamond sbsCloud sbsRightArrow sbsLeftArrow sbsParallelogram sbsNone` |
| `<style><font bold italic underline strikethrough scale/>` | `scale` relativ zur Standardschrift |
| `<style><fillcolor/strokecolor/textcolor r g b/>` | Farben; SimpleMind schreibt Füll- und Linienfarbe zusätzlich direkt ins Thema. `<fillcolor none="True"/>` = keine Füllung |
| `icon` | ein Symbol je Thema: `ic8_96_<name>` (Mac-Vorlagen) bzw. `ic8_48_<name>` (Windows), beide werden angezeigt; eigene Symbole heißen nach ihrem SHA-1 |
| `checkbox-mode` + `checkbox` + `checked` + `progress` | `checkbox` (Haken), `progress` (Fortschritt in %), `roll-up-progress` (aus den Unterthemen) |
| `date` | `dd-mm-yyyy` |
| `collapsed`, `hidden` | eingeklappt; verborgen (Thema samt Zweig ausgeblendet, an der Linie ein ⊞) |
| `<layout mode direction flow/>` | Anordnung ab diesem Thema: `free` (nur Wurzel, `direction="manual"`), `strict-horizontal` (`auto`/`right`/`left`), `strict-vertical`, `list` (`right`/`left`), `top-down` (`bottom`, `auto`), `h-linear` (`alternating`), `radial`, `matrix`. Das ältere Attribut `layout="…"` am Thema verwirft 2.10.1 |
| `<note>` | Text mit CRLF nach dem Start- und vor dem Endtag, Zeilen innen mit **einzelnem CR**; `textfmt="rtf1"` mit Markup direkt im Text |
| `<link urllink>` | Web, Datei (auch relativ, z. B. `Unterlagen/plan.pdf`), `diagramref` (andere Map) |
| `<embedded-image name scale>` | Bild am Thema; Anzeige = natürliche Größe × `scale` ÷ 1,88 (400×200 px bei `scale="1"` ≈ 213×106 px; `1.88` = natürliche Größe, Standard) |
| `<hull visible="True"><fillcolor/></hull>` | Zweig-Rand um Thema und Unterthemen (nur Füllfarbe, eine Linienfarbe verwirft SimpleMind) |
| `<children><text guid x y><note>…</note></text>` | **Label** am Thema, `x`/`y` relativ zur Mitte des Themas |
| `<parent-relation>`, `<images>`, `<voice-memo>` | Linie zum Elternthema (Pfad), frei platzierte Bilder, Sprachnotiz |

### Querverweise und Gruppenränder

- `<relation guid source target>` (Datei-IDs) mit
  `<style path-style source-arrow target-arrow line-width><color/></style>`,
  Beschriftung als `<children><text><note>`, Pfad `<path><custom-point/>`,
  `asHierarchy` = als Hierarchie dargestellt. Pfeile: `none singleArrow filledArrow
  openArrow inhibit openCircle filledCircle openDiamond filledDiamond`; Pfade
  `bezier ortho rounded straight`. Ein Strichmuster (`line-style="dash-m"`) verwirft
  SimpleMind – welches Attribut es nutzt, ist offen.
- `<node-group guid><style>…</style><topics><topic id/></topics></node-group>` =
  Gruppenrand um beliebig ausgewählte Themen (Umschalt+Strg+G).

## Abbildung in Areole

| SimpleMind | Areole |
|---|---|
| Baum aus `parent`, Wurzel `main-centraltheme` | `root`, Kinder in Datei-Reihenfolge |
| weitere `parent="-1"` | `floatingTopics` (Offset relativ zur Wurzel) |
| Labels | `callouts` (Text, Offset relativ zum Thema), ohne Unterzweige |
| `hull` | `Boundary` mit Füllfarbe |
| `relation` | `Relationship`: Beschriftung, Farbe, Pfeile (`filledArrow` = Pfeil, `openArrow`, `filledDiamond` = Raute, `filledCircle` = Oval), Pfad (`bezier`, `straight`, `ortho` = rechtwinklig), Breite |
| Gruppenränder, Stilvorlage, Paletten, Scroll-Stand, Pfade, Sprachnotizen, frei platzierte Bilder, unbekannte Symbole/Formen | bleiben in der Quelle (`ForeignSource`) und werden unverändert zurückgeschrieben; Datei-IDs werden umgeschrieben |
| Text, rtf1 | `text` + `fontRanges` (fett/kursiv/unter-/durchgestrichen) |
| `font`, Farben | `font.bold/italic/underline/strikethrough`, `font.size = scale × 10`, `font.color`, `fillColor`, `lineColor` |
| `borderstyle` | `rectangle`, `roundedRectangle` (RoundRect), `ellipse`, `capsule` (HalfRound), `none`; übrige nur in der Quelle |
| `icon` | ein Areole-Symbol über `simplemindIcons` (`smmx_icons.dart`, 36 Paare: Flaggen rot/grün/gelb, Pfeile, Haken = `ok`, Frage, Ausrufezeichen, Daumen, Smileys …) |
| Haken / Fortschritt | `task.percentage` 0/100 bzw. Wert; `roll-up-progress` = kein Wert (Areole zeigt den Durchschnitt selbst) |
| `date` | `task.dueDate` (ohne Uhrzeit) |
| `collapsed`, `hidden` | `collapsed`, `hidden` (Filterzustand) |
| `layout` | Wurzel `free` = `map`; `strict-horizontal auto/right/left` = `map`/`right`/`left`, `list right/left` = `treeRight`/`treeLeft`, `top-down` = `orgChartDown`, `h-linear` = `timeline` |
| `note`, `link`, `embedded-image` | `notesXhtml` (rtf1 → `<b>`, `<i>`, `<u>`, `<s>`), `hyperlink` (relativ ohne Schema), `image` (Medien-ID = SHA-1-Name) |
| `meta/title customized="True"` | `metadata.title` |

### Positionen – Entscheidung

SimpleMind ordnet eine Mindmap standardmäßig **frei** an: jede Position steht
in der Datei, nichts wird beim Öffnen neu berechnet (geprüft: Themen erscheinen
genau an `x`/`y`, auch überlappend). Nur Zweige mit automatischer Anordnung
(`top-down`, `list` …) setzt SimpleMind selbst, und zwar in Datei-Reihenfolge
(geprüft: Kinder mit vertauschten `x` erscheinen in Datei-Reihenfolge).
Areole dagegen ordnet automatisch an; Offsets kennt es an Hauptzweigen
(Seite bzw. Pin), freien Zweigen und Anmerkungen.

- **Lesen:** Hauptzweige einer frei angeordneten Wurzel bekommen ihren Abstand
  zur Wurzel als Offset **ohne Pin** – so bleibt jeder Zweig auf seiner Seite,
  Areoles Layout ordnet sauber, statt SimpleMinds teils überlappende Handlage zu
  übernehmen. Innerhalb jeder Seite werden sie nach ihrer Höhe sortiert (rechts
  von oben nach unten, links von unten nach oben – so wie Areole sie im
  Uhrzeigersinn zeichnet), damit die Reihenfolge der in SimpleMind entspricht.
  Freie Zweige und Labels behalten ihren echten Offset. Alle übrigen Positionen
  bleiben nur in der Quelle.
- **Schreiben:** Unveränderte Themen behalten ihre Position (Unterzweige relativ
  zum Elternthema – wird ein Hauptzweig verschoben, wandert sein Zweig mit).
  Freie Zweige und Hauptzweige mit Pin stehen bei Wurzel + Offset. Alles Neue und
  Hauptzweige, die in Areole umsortiert wurden, berechnet `SmmxAutoLayout`
  (reines Dart, Areole-Map-Layout nachgebildet, Textbreite geschätzt, Platz für
  Labels, Umrandungen, Organigramm- und Zeitleisten-Zweige).
- **Merker `areole-auto`:** Positionen, die Areole selbst berechnet hat, tragen
  `areole-auto="true"` bzw. den genauen Areole-Offset (`x|y`, `pin:x|y`). Der
  Reader macht daraus keine bzw. genau diese Offsets – ein Rundlauf durch Areole
  ändert so nichts (auch keine Rundung). SimpleMind verwirft das unbekannte
  Attribut beim Speichern (geprüft), danach gelten seine Positionen.

## Verluste

**Areole → SimpleMind** (`losses` per Probe-Rundlauf, Meldung genau wie
eingetreten): weitere Symbole (nur eins je Zweig), Symbole ohne Gegenstück,
Tags, Priorität, Starttermin und Uhrzeit, Dauer/Aufwand, Ressourcen,
Meilensteine, Abhängigkeiten (werden nicht geschrieben), Eigenschaften, Formeln,
Anhänge, Bilder außer PNG (SimpleMind zeigt JPEG weder als `.png` noch als `.jpg` an – geprüft), Nummerierung, Linien-/Abstandswerte, Schriftart und Zeichenfarbe/-größe
einzelner Wörter, Bildlage, Organigramm nach oben, Formen Linie/Sechseck,
Strichmuster und Kontrollpunkte von Verbindungen, Linienfarbe/-form/-stil von
Umrandungen, abgeblendete Zweige, Unterzweige von Anmerkungen, Dokument­eigen­schaften
außer dem Titel, Map-Design, Markierungsliste. Deckkraft von Farben wird auf Weiß
gemischt. Interne Links (`#…`) schreibt Areole nicht.

**SimpleMind → Areole** (bleibt in der Quelle und kommt zurück): Gruppenränder,
Stilvorlage und Paletten, Pfade von Querverweisen und Linien, Sprachnotizen,
frei platzierte Bilder, eigene Symbole, Hoch-/Tiefstellung, Formen ohne
Gegenstück, `roll-up-progress`, Anordnungen `strict-vertical`/`radial`/`matrix`.
In Areole sichtbar weichen ab: Positionen unterhalb der Hauptzweige (Areole
ordnet selbst an).

`.smmap`: SimpleMind 2.10.1 kennt nur `.smmx` (dazu `.smmstyle`/`.smmstore`); ein
älteres `.smmap` ließ sich nicht belegen. Reines `mindmap.xml` (ohne ZIP) liest
Areole trotzdem (Erkennung an der Wurzel `simplemind-mindmaps`).

## Abnahme mit SimpleMind (2026-11-04)

- **Programm:** SimpleMind Pro 2.10.1 build 6693, Testversion (30 Tage) von
  simplemind.eu. Der Installer verlangt Admin-Rechte; er ist ein Inno-Setup und
  wurde mit innoextract 1.9 (zlib-Lizenz) nach `P:\programs\simplemind` entpackt –
  läuft ohne Installation und ohne Admin. Daten legt SimpleMind unter
  `%LOCALAPPDATA%\ModelMakerTools\SimpleMind` und `Dokumente\SimpleMind` an.
  Das Android-Gerät bzw. der Emulator war nicht nötig.
- **Bedienung unsichtbar:** SimpleMind lief auf einem eigenen Windows-Desktop
  (`CreateDesktop`, Start per `CreateProcess` mit `lpDesktop`); Steuer-Skripte
  liefen als PowerShell auf demselben Desktop. Tasten/Text per `PostMessage`
  (Strg/Umschalt über `AttachThreadInput` + `SetKeyboardState`), Klicks per
  `WM_LBUTTONDOWN/UP` an das tiefste Kindfenster, Knöpfe per `BM_CLICK`,
  Bildschirmfotos per `PrintWindow`. Menüs gehen über Alt+Buchstabe und Pfeiltasten,
  der Inplace-Editor ist ein eigenes Fenster (`TSMInplaceEditorForm`).
  Kürzel: Tab = Unterthema, Strg+T = Label, Umschalt+Strg+L = Querverweis,
  Umschalt+Strg+G = Gruppenrand, Umschalt+Strg+D = Datum, Strg+S = Speichern.
  Göran wurde nicht gestört, kein Fenster erschien auf seinem Bildschirm.
- **Areole → SimpleMind:** Map mit allen Merkmalen (`fullFeatureMap`), die
  Beispiel-Map „Feldtest“ und eine echte Packliste (lokal, nicht im Repo) öffnen
  ohne Fehlermeldung; Symbole, Haken/Fortschritt, Datum, Notizen, Links, Bild,
  Labels, Umrandung, Querverweise mit Beschriftung, Farben/Formen, Anordnungen,
  freie Zweige, verborgene und eingeklappte Zweige sind da, die Map ist
  ordentlich angeordnet (Bildschirmfotos `build/shots/simplemind/`).
- **SimpleMind → Areole → SimpleMind:** `gartenfest.smmx` (in SimpleMind
  bearbeitet) in Areole gelesen, geändert (umbenannt, neues Thema, Haken,
  Symbol, Notiz, Hauptzweig umsortiert, Querverweis neu), geschrieben, in
  SimpleMind geöffnet – alles da, Gruppenrand und Symbol ohne Gegenstück erhalten,
  umsortierter Zweig steht oben. In SimpleMind ein Thema ergänzt und gespeichert,
  Areole liest beide Dateien wieder vollständig (24 bzw. 34 Zweige, alle
  Verbindungen, Umrandung, freie Zweige).
- **Fixtures:** `gartenfest.smmx`, `feldtest_rundlauf.smmx` (beide zuletzt von
  SimpleMind gespeichert).

## Standardsymbole von SimpleMind 2.10.1

186 Namen (aus der Programmdatei, Präfix `ic8_48_` bzw. `ic8_96_`):

`airplane` `alligator` `alps` `anchor` `apple_fruit` `arrow_divide` `arrow_down` `arrow_join` `arrow_left` `arrow_right` `arrow_up` `attach` `autumn` `award` `baby` `balance` `banana` `bang` `banknotes` `bell` `bird` `black_hat` `blackboard` `blue_hat` `book_open` `boy` `briefcase` `bug` `bumblebee` `cabinet` `cake` `calculator` `calendar` `camera` `campfire` `car` `cat` `chart_bar` `chart_down` `chart_pie` `chart_up` `children` `chili_pepper` `circled_0` `circled_1` `circled_2` `circled_3` `circled_4` `circled_5` `circled_6` `circled_7` `circled_8` `circled_9` `clinic` `cloud` `clover` `coffee` `coins` `compass` `construction` `create` `crown` `cut` `delete` `document` `dog` `dolphin` `dropbox` `dry` `elephant` `email` `emoticon_crying` `emoticon_happy` `emoticon_heart` `emoticon_lol` `emoticon_sad` `emoticon_wink` `facebook` `family` `favorite` `film` `filter` `find` `finish_flag` `firewall` `flower` `folder` `food` `football` `gift` `girl` `globe` `google_drive` `google_plus` `graduation_cap` `green_flag` `green_hat` `hammer` `handshake` `high_priority` `home` `hourglass` `id_card` `information` `instagram` `key` `kicking` `ladybird` `laptop` `light_off` `light_on` `lighthouse` `linkedin` `lion` `lock` `measure` `microphone` `minus` `music` `neutral` `note` `ok` `owl` `partly_cloudy` `party_baloon` `pear` `pencil` `phone` `pill` `pinterest` `plus` `print` `puzzle` `question` `rain` `recycle` `red_flag` `red_hat` `roadworks` `running` `sea_waves` `shield` `shop` `shopping_cart` `skype` `snail` `snapchat` `sport` `steering` `summer` `swimming` `swiss_knife` `sword` `tablet` `target` `thermometer` `thumbs_down` `thumbs_up` `time` `todo` `tools` `trash` `tree` `truck` `twitter` `unlock` `user_female` `user_female_2` `user_finance` `user_male` `user_male_2` `user_officer` `user_worker` `wall` `warning` `water` `whatsapp` `white_hat` `wifi` `wine` `winter` `yellow_flag` `yellow_hat` `youtube`
