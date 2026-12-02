# Referenzprogramm für den Areole-Nachbau

> Stand: 02.11.2026 · Basis: **Referenzprogramm (Version 17, Windows, deutsch)**, lokal installiert
> (Installationsordner des Referenzprogramms), plus Web-Recherche zu den Versionen 2018–2024.
> Ziel: Die Areole-Agenten sollen Struktur, Verhalten und Begriffe **möglichst 1:1** nachbauen –
> die **Optik** dagegen bewusst im INTSODE-Stil (siehe `CLAUDE.md`, Abschnitt 2).

## Inhalt

0. [Quellen und wie sie gewonnen wurden](#0-quellen-und-wie-sie-gewonnen-wurden)
1. [Begriffe: deutsch ↔ englisch ↔ `.mmap`-XML](#1-begriffe-deutsch--englisch--mmap-xml)
2. [Fensteraufbau](#2-fensteraufbau)
3. [Map-Elemente und ihr Verhalten](#3-map-elemente-und-ihr-verhalten)
4. [Layouts und Ansichten](#4-layouts-und-ansichten)
5. [Interaktionsdetails](#5-interaktionsdetails)
6. [Vollständige Tastenkürzel-Tabelle (Referenz 17, deutsch)](#6-vollständige-tastenkürzel-tabelle-referenz-17-deutsch)
7. [Standard-Optik der Default-Map](#7-standard-optik-der-default-map)
8. [Export, Import, Drucken, Vorlagen, Map-Designs](#8-export-import-drucken-vorlagen-map-designs)
9. [Neuerungen der Versionen 2018–2024 (Web)](#9-neuerungen-der-versionen-20182024-web)
10. [Priorisierte Übernahme-Liste für Areole](#10-priorisierte-übernahme-liste-für-areole)
11. [Was Areole besser machen kann](#11-was-areole-besser-machen-kann)
12. [Bildverzeichnis](#12-bildverzeichnis)

---

## 0. Quellen und wie sie gewonnen wurden

| Quelle | Inhalt | Ablage |
|---|---|---|
| Deutsche Offline-Hilfe (CHM) im Installationsordner | Deutsche Offline-Hilfe (284 Seiten, 557 Bilder) – **Hauptquelle für Begriffe, Ribbon, Tastenkürzel, Verhalten** | entpackt mit `hh.exe -decompile` in den Scratch-Ordner; Hilfe-Screenshots als `bilder/ref17_*.png` übernommen |
| Deutsche Sprach-DLL des Programms (Installationsordner) | Deutsche String-Tabellen (4 399 Strings) und **213 Menü-Ressourcen** (Kontextmenüs!) | per `pefile` ausgelesen |
| Bibliothek des Referenzprogramms (`refLibraryPath`), Unterordner `GER\` | Bibliothek: 20 Map-Designs (`Styles/*.mmas`), 15 leere Vorlagen + 54 lokale Vorlagen (`Templates/*.mmat`), Markierungsliste (`Map Marker Lists/Standard.mmms`), 71 Stock-Icons, 3 220 Bilder, 168 Formen, 53 Hintergründe, 77 Map Parts, Web-Export-Vorlagen | gelesen (ZIP + XML); Galerien als `bilder/ref17_*_galerie.png` |
| Application-XSD (Ordner `xsd\` in jeder `.mmap`) | Alle Enumerationen (Formen, Linienstile, Icons, Layouts) | siehe Abschnitt 7.4 |
| Web (Hersteller-Website, Support, Blogs, YouTube, Reviews) | Neuerungen 2018–2024, Screenshots neuerer Versionen | Abschnitt 9; Bilder ohne `ref17_`-Präfix |

**Hilfe-Seiten, die am meisten hergeben** (Dateinamen in der CHM, online gleichnamig in der
Online-Hilfe des Herstellers; Quelle lokal in `CLAUDE.local.md`):
`keyboard_shortcuts`, `the_…_interface_and_ribbons` (Oberfläche und Menüband), `create_topics`, `editing_topics`,
`select_topics_and_objects`, `reorganize_topics`, `collapse_and_expand_topics`, `relationships`, `boundaries`,
`map_layout`, `format_topics_and_objects`, `map_markers`, `task_info`, `document_views`, `map_view`,
`use_outline_view`, `use_gantt_view`, `filter_topics`, `use_slides_view`, `export_maps`, `print`, `use_map_themes`,
`options_edit`, `options_view`, `options_visual_effects`, `touch_gestures`.

---

## 1. Begriffe: deutsch ↔ englisch ↔ `.mmap`-XML

**Wichtig:** Die deutsche Referenz 17 sagt **„Zweig“**, wo das englische „Topic“ sagt. Die UI-Texte von Areole
sollten wahlweise „Thema“ (Areole-Sprache) nutzen, die Hilfe/Tooltips aber die Begriffe der Referenz als Alias kennen
(Suche in der Befehlspalette: „Unterzweig“ findet „Unterthema einfügen“).

| Referenz 17 (de) | Referenz (en) | `.mmap`-XML / Design-Gruppe | Bemerkung |
|---|---|---|---|
| Hauptthema | Central Topic | `ap:OneTopic` (Wurzel) / `RootTopicDefaultsGroup` | genau eins pro Map |
| Hauptzweig | Main Topic | `RootSubTopicDefaultsGroup Level="0"` | Kinder des Hauptthemas |
| Unterzweig | Subtopic | `RootSubTopicDefaultsGroup Level="1"`, `"2"` … | ab Level 2 gilt das Format für alle tieferen Ebenen |
| Freie Anmerkung | Floating Topic | `ap:FloatingTopics` / `LabelTopicDefaultsGroup` | frei platzierbar, eigener Unterbaum |
| Anmerkung | Callout Topic | `ap:Callouts` / `CalloutTopicDefaultsGroup` | Sprechblase an Zweig, Verbindung oder Umrandung |
| Verbindung | Relationship | `ap:Relationships` / `RelationshipDefaultsGroup` | Bézier-Linie zwischen zwei Objekten |
| Umrandung | Boundary | `ap:Boundary` / `BoundaryDefaultsGroup` | gruppierend oder zusammenfassend (Klammer) |
| Klammerzweig | Summary Topic | Callout an Umrandung | „Zusammenfassende Umrandung“ |
| Markierungen | Markers | `ap:MarkersSetGroup` (Markierungsliste) | Oberbegriff für Symbole, Tags, Schrift-/Füllfarben |
| Symbol | Icon (Marker) | `ap:IconMarker`, `urn:…:<IconType>` | Stock-Icons, siehe 7.4 |
| Tag | Tag / Text Marker | `ap:TextLabels` | Text-Etikett unter dem Zweig |
| Priorität | Priority | `ap:Task TaskPriority="urn:…:Prio1…9"` | Icon „1“…„9“ |
| Status / Fortschritt | Progress / Task Complete | `ap:Task TaskPercentage="0…100"` | Kreis-Viertel-Icons |
| Ressourcen | Resources | `ap:Task Resources="A;B"` | spezielle Tags |
| Aufgabeninfo | Task Info | `ap:Task` (Start, Fällig, Dauer, Aufwand, Meilenstein) | Kasten unter dem Zweig |
| Notizen / Zweignotizen | Topic Notes | `ap:NotesGroup` (XHTML) | eigenes Fenster (F11 / Strg+T) |
| Link | Hyperlink | `ap:Hyperlink` | Datei, Ordner, URL, Zweig, E-Mail |
| Dateien anhängen / Anhang | Attachment | `ap:Attachments` + `bin/<GUID>.bin` | in der Datei eingebettet |
| Bild | Image | `ap:OneImage` | am Zweig, als Zweig oder „freies Bild“ |
| Beschriftung | Label | `ap:Label` | Anker für Web-Export (Strg+Umschalt+F5) |
| Erinnerung | Alert / Reminder | `ap:Alerts` | Zweig-Erinnerung |
| Kommentar | Comment | `ap:Comments` | Register „Überprüfen“ |
| Zweigeigenschaften | Topic Properties | `ap:Properties` | benutzerdefinierte Felder, Formeln |
| Zweigstil | Topic Style | `ap:TopicStyles` | benannter Formatsatz |
| Map-Design | Map Theme | `.mmas`, `ap:StyleGroup` | Standardformat aller Objekttypen |
| Map-Vorlage | Map Template | `.mmat` | Map + Design + Inhalt |
| Map Part | Map Part | `.mmmp` | wiederverwendbarer Unterbaum |
| Markierungsliste | Marker List | `.mmms` | |
| Menüband | Ribbon | – | |
| Aufgabenbereich | Task Pane | – | rechte Seitenleiste |
| Arbeitsmappen-Register | Workbook Tabs | – | Map-Tabs unten |
| Registerkarten „Schnelles Hinzufügen“ | Quick-Add Buttons | – | blaue „+“-Rauten am Auswahlrahmen |
| Mini-Symbolleiste | Mini Toolbar / Floating Toolbar | – | erscheint beim Rechtsklick über dem Kontextmenü |
| Gliederungsansicht | Outline View | – | |
| Walk-Through-Ansicht / Folien | Walk-Through / Slides | `ap:Presentation` | |

---

## 2. Fensteraufbau

![Fenster mit Beschriftung](bilder/ref17_fenster_beschriftet.png)
*`ref17_fenster_beschriftet.png` (CHM, Referenz 2016/17): Registerkarte „Datei“ (rot), Symbolleiste für den Schnellzugriff über
dem Menüband, Menüband mit Registern Start · Einfügen · Aufgabe · Entwurf · Erweitert · Überprüfen · Ansicht · Hilfe,
rechts oben „Suchen:“-Feld mit Fernglas-Knopf, Ribbon-Minimieren (^) und Hilfe (?). Rechts der Aufgabenbereich
„Map-Index“ (Markierungen/Elemente). Unten Arbeitsmappen-Register („Map1“) und blaue Statusleiste.*

### 2.1 Titelzeile und Symbolleiste für den Schnellzugriff (QAT)

![QAT](bilder/ref17_schnellzugriff.png)

Standardbelegung (links nach rechts): **Neu ▾** (Neue leere Map / Aus Vorlage), **Öffnen**, **Speichern**,
**Schnelldruck**, **Rückgängig ▾** (mit Verlaufsliste „%d Aktion(en) rückgängig machen“), **Wiederholen ▾**,
**Hilfe ▾**, Anpassen-Pfeil. Anpassbar über „Weitere Befehle…“, Rechtsklick auf Ribbon-Befehl →
„Zur Symbolleiste für den Schnellzugriff hinzufügen“; Position „Unter dem Menüband anzeigen“.
Titel: „<Produktname> - <Mapname>“, ungespeicherte Änderungen mit `*` am Tab.
Quelle: CHM `customize_the_quick_access_toolbar`.

### 2.2 Registerkarte „Datei“ (Backstage)

![Datei → Neu](bilder/ref17_datei_neu.png)

Einträge: **Speichern · Speichern unter · Öffnen · Schließen · Info** (Eigenschaften, Statistik, Schutz) ·
**Zuletzt verwendet · Neu** (Kacheln „Neue leere Map“, „Neu von vorhandener Map“, „Neu aus Online-Galerie“, darunter
Vorlagen-Startseite) · **Importieren** (Word, Project, MPX, OPML) · **Exportieren** (siehe Kap. 8) · **Freigeben/Senden** ·
**Drucken** · **Optionen** · **Hilfe** · **Beenden**.
Neue leere Map auch per **Doppelklick auf leere Fläche der Tab-Leiste** (CHM `create_a_new_map`).

### 2.3 Menüband – alle Register, Gruppen, Befehle (Referenz 17)

Die Screenshots `ref17_ribbon_*_neu.png` zeigen den Stand Referenz 2016/17 (mit „Aufgabe“ und „Erweitert“);
`ref17_ribbon_*.png` ohne „_neu“ den Vorgänger (Referenz 15/2016 v1, Schrift damals Corbel 14) – gut zum Vergleich.

**Start** ![Start](bilder/ref17_ribbon_start_neu.png)

| Gruppe | Befehle |
|---|---|
| Zwischenablage | **Einfügen ▾** (Einfügen · Innerhalb einfügen · Unformatierten Text · RTF · Bitmap · Bild · Link · Notizen · Zweigeigenschaften · Als Anmerkung · Als nächsten Zweig · Inhalte einfügen…), Ausschneiden, **Kopieren ▾** (Als Link kopieren), **Format übertragen** (Doppelklick = Dauermodus) |
| Zweige hinzufügen | **Neuer Zweig ▾** (Pfeil: Zweig davor einfügen), **Neuer Unterzweig**, **Freie Anmerkung**, **Anmerkung** |
| Objekte | **Verbindung ▾** (Verbindung formatieren …), **Umrandung ▾** (Umrandungstypen, Umrandung formatieren) |
| Markierungen | **Symbole ▾**, **Tags ▾**, **Map-Index ▾** |
| Zweigelemente | **Link ▾**, **Dateien anhängen ▾**, **Notizen ▾** (Fensterposition), Dialog-Launcher |
| Schrift | **Schrift ▾** (kompakt) |
| Freigeben | **Freigeben** (Export/Senden/Hersteller-Cloud-Dateien) |
| Löschen | **Löschen ▾** (Zweig(e) löschen, Formate, …) |

**Einfügen** ![Einfügen](bilder/ref17_ribbon_einfuegen_neu.png)

| Gruppe | Befehle |
|---|---|
| Zweige hinzufügen | Neuer Zweig ▾, Neuer Unterzweig, **Übergeordneter Zweig**, Freie Anmerkung, Anmerkung |
| Objekte | Verbindung ▾, Umrandung ▾ |
| Markierungen | Symbole ▾, Tags ▾, Map-Index ▾ |
| Zweigelemente | Link ▾, Dateien anhängen ▾, Notizen ▾, **Bild ▾** (aus Bibliothek / aus Datei), **Beschriftung**, **Erinnerung ▾**, **Datum & Uhrzeit ▾**, **Nummerierung ▾** |
| Zweig | **Map Parts**, **Map einfügen** |

**Aufgabe** ![Aufgabe](bilder/ref17_ribbon_aufgabe.png)

| Gruppe | Befehle |
|---|---|
| Aufgaben | **Aufgabeninfo hinzufügen** (Start = Fällig = heute, Dauer 1 Tag, erstes Status-Symbol), **Priorität ▾**, **Status ▾** (0/25/50/75/100 %, Nächstes Status-Symbol, Entfernen), **Ressourcen ▾** (inkl. „Ressourcen verwalten“), **Meilenstein**, **Aufgabeninfo bis hierhin aufrollen**, **Aufgabenbereich einblenden** |
| Aufgaben senden an | Hersteller-Cloud (Aufgaben), Outlook, SharePoint (für Areole irrelevant) |
| (Zeitplanung) | **Projekt verschieben** (laut Hilfe; je nach Edition) |

**Entwurf** ![Entwurf](bilder/ref17_ribbon_entwurf_neu.png)

| Gruppe | Befehle |
|---|---|
| Map-Format | **Map-Design ▾** (Galerie, Aus Vorlagen-Organizer zuweisen, Aus Datei zuweisen, Map-Design hinzufügen, Design bearbeiten), **Map-Hintergrund**, **Notizenformat**, **Map ausgleichen** |
| Objektformat | **Ausrichten ▾** (Zweige ausrichten, Bild ausrichten), **Zweigstil ▾**, **Zweigform ▾**, **Füllfarbe ▾**, **Linienfarbe ▾**, **Linie ▾** (Linienstil der Unterzweig-Verbindungen), **Layout ▾** (Zweiganordnung), Dialog-Launcher „Zweig formatieren“ |
| Schrift | Schriftart, Größe, Größer/Kleiner (A▲ A▼), **F** · *K* · U · ~~durchgestrichen~~, Schriftfarbe ▾, Ausrichtung ▾, Formatierung löschen |
| Vorlagen | **Vorlagen-Organizer ▾** (Map-Vorlagen, Map-Designs, Markierungslisten, Web-Vorlagen) |

**Erweitert** ![Erweitert](bilder/ref17_ribbon_erweitert.png)

| Gruppe | Befehle |
|---|---|
| Zweigdaten | **Autocalc**, **Formeln**, **Smart Fill ▾**, **Eigenschaften ▾**, **Kalkulationstabelle**, **Excel-Bereich** |
| Zweige bearbeiten | **Zweig aufteilen ▾** (Als mehrere Zweige / Als mehrere Unterzweige), **Sortieren ▾** (Sortieroptionen), **Auswählen ▾** (Alles auswählen, Nebenzweige, Unterzweige, Spezialauswahl, Auswahl umkehren, Power-Auswahl, Gespeicherte Abfragen) |
| Abfragen | Hersteller-Cloud (Aufgaben), Outlook-Elemente, SharePoint-Elemente |
| Datenbanken / Analyse / Brainstorming / Makros | je ein Knopf |

**Überprüfen** ![Überprüfen](bilder/ref17_ribbon_ueberpruefen_neu.png)

| Gruppe | Befehle |
|---|---|
| Dokumentprüfung | Rechtschreibung (F7), Autokorrektur, Sprache festlegen, Map-Statistiken |
| Kommentare | Neuer Kommentar (Strg+F11), Entfernen, Vorheriger, Weiter |
| Nachverfolgung | Überarbeitung starten / beenden, Einstellungen, Map senden ▾ |
| Änderungen | Annehmen ▾, Löschen ▾, Vorheriger, Weiter |

**Ansicht** ![Ansicht](bilder/ref17_ribbon_ansicht_neu.png)

| Gruppe | Befehle |
|---|---|
| Dokumentansichten | **Map**, **Gliederung**, **Verknüpfte Maps**, **Gantt ▾** (Position oben/unten/links/rechts, Filter in Gantt anzeigen, Zwischenzweige anzeigen, Gantt-Diagramm kopieren) |
| Präsentation | **Präsentation ▾** (Folien, Folie von Zweig erstellen, Präsentation abspielen, Walk-Through, Timer) |
| Filter | **Einblenden ▾**, **Ausblenden ▾** (je mit Sofort-Aufgabenfiltern und **Power-Filter…**), **Filter entfernen**, **Zweig ▾** (Zweig allein einblenden, Eine Ebene höher, Andere Zweige einblenden) |
| Detail | **Zweig fokussieren** (F3), **Erweitern ▾** (Unterzweige zählen, Nächste Ebene, Zweig reduzieren, 1/2/Alle Ebenen, Gesamten Zweig reduzieren, Map reduzieren), **Map reduzieren**, **Ein-/Ausblenden ▾** (Elementklassen, „Auf Vorgabe zurücksetzen“) |
| Zoom | **Zoom ▾** (Vergrößern, Verkleinern, Map anpassen, feste Stufen, Mini-Ansicht) |
| Aktivität | Map-Aktivität (Cloud) |
| Fenster | **Fenster ▾** (Anordnen, Aufteilen horizontal/vertikal, Teilung aufheben, Wechseln) |

**Hilfe** ![Hilfe](bilder/ref17_ribbon_hilfe.png): Produkt (Auf Updates überprüfen, Lizenzschlüssel, Weiterempfehlen) · Hilfe (Erste Schritte, Tastenkombinationen, Programm-Hilfe).

**Kontextabhängige Varianten:** Bei Flussdiagramm-Vorlagen tauschen „Start“ und „Einfügen“ ihre Zweig-Gruppe gegen
Flussdiagramm-Formen aus (`home_flow.png`/`insert_flow.png` in der CHM). Rechts oben im Ribbon steht immer das
**Suchen-Feld** (Text eingeben → Fernglas ▾ → „Alles suchen“ wählt alle Treffer aus).

### 2.4 Aufgabenbereiche (rechte Seitenleiste)

Umschaltbar über den Statusleisten-Knopf **„Aufgabenbereiche“** (Strg+Umschalt+F1 = alle ein/aus), optional als
senkrechte Register am rechten Rand (Option „Aufgabenbereich-Register“). Bekannte Bereiche in Referenz 17:

| Bereich | Inhalt |
|---|---|
| **Map-Index** | Umschalter **Markierungen / Elemente**; Markierungen: Gruppen Priorität · Status · Ressourcen · Allgemeine Tags · Flaggen · Pfeile · Smileys · Einzelne Symbole · Füllfarben · Schriftfarben (je auf-/zuklappbar, Zahl der Treffer; Klick wendet Markierung auf Auswahl an/ab). Elemente: Zweige mit Notizen, Links, Anhängen, Bildern, Folien, Zweigstilen, „Von Filtern ignoriert“ – Klick springt zum Zweig. „+“-Menü: Neue Markierung/Gruppe, **Legende in Map einfügen**. |
| **Aufgabeninfo** | Priorität, Status, Start, Fällig, Dauer (Std/Tage/Wochen/Monate), Aufwand (optional), Ressourcen, Meilenstein, Kalender-/Anzeigeoptionen (Aufgabeninfo anzeigen, Jahr anzeigen, Werktage/Feiertage, Aufgabenanzeige: überfällige/gefährdete/abgeschlossene Aufgaben je Farbe hervorheben, „Nur aufgerollte Zweige hervorheben" – die Referenz schreibt die Farbe als Füllfarbe in den Zweig) |
| **Ressourcen** | Ressourcenliste, Auslastung |
| **Bibliothek** | Ordnerbaum (Bilder, Symbole, Formen, Hintergründe, Map Parts, Web), unten Vorschau-Kacheln; Kontextmenü: Zu Zweig hinzufügen, Als neuen Zweig einfügen, **Tastenkombination Strg+1…9** für Symbole, Favoriten, Schlüsselwörter |
| **Map Parts** | wiederverwendbare Teilbäume per Drag & Drop |
| **Zweigstile** | benannte Stile anwenden/verwalten |
| **Suchen** | Volltextsuche in Map/Dateien |
| **Eigene Maps** | Favoriten-Shortcuts |
| **Brainstorming** | 3 Stufen + Ideenkarten (siehe Bild `ref17_brainstorming.png`) |
| **Browser** / **Hersteller-Cloud (Dateien)** | Cloud – für Areole irrelevant |

### 2.5 Statusleiste, Zoom, Map-Tabs

![Statusleiste Zoom](bilder/ref17_statusleiste_zoom.jpg)

Statusleiste (blau, unten), von links: **Hersteller-Cloud (Dateien)/Verbunden** · … rechts:
**Aufgabenbereiche-Knopf** · **Filter ▾** (Trichter mit Menü, zeigt aktiven Filter) · **Erweitern ▾** (Detail-Menü) ·
**Mapansicht** / **Gliederungsansicht** (Umschalter) · ggf. Gantt-Knöpfe (Gantt-Zoom-Regler, Gantt anpassen, Filter in
Gantt) · **Zoom-Prozent** (klickbar, Eingabe) · **– Schieberegler +** · **Map anpassen** · Ansicht-Layout ▾.
Statusleiste per Rechtsklick konfigurierbar. Links unten erscheint bei Filter ein **Filterindikator**
(„Map ist gefiltert“, Rechtsklick → Filter entfernen) – Bild `ref17_filterindikator.png`.

**Arbeitsmappen-Register** (Map-Tabs): unten (Option: oben/aus), Titel = Hauptthema-Text oder Dateiname (Option),
`*` = ungespeichert, `×` schließt, links Vor/Zurück-Pfeile durch die Map-Historie (Alt+←/→). Tabs per Drag
umsortierbar und **abtrennbar** (zweites Fenster/Monitor, seit 2016). Rechtsklick-Menü am Tab (aus der deutschen Sprach-DLL, Menü 387):
Speichern · Drucken · Schließen · Schließen speziell (Alle anderen schließen, Map schließen und löschen) · Als Link kopieren ·
Schreibgeschützt öffnen · Zum Bearbeiten öffnen · Im Explorer anzeigen · … · Anordnen… · Position Arbeitsmappen-Register
(Oben/Unten/Aus) · Map aufteilen (Horizontal/Vertikal/Teilung aufheben) · Registerkarte trennen/anhängen ·
Filter entfernen · Andere Zweige einblenden · Eigenschaften…

Bilder: `ref17_mapansicht.png` (Projekt-Dashboard mit 4 Tabs, Statusleiste „90 %“), `ref17_mehrere_maps_tabs.png`.

### 2.6 Kontextmenüs (wörtlich aus der deutschen Sprach-DLL)

**Rechtsklick auf Zweig** (Menü „ItemPopup“; darüber erscheint die **Mini-Symbolleiste**, Bild `ref17_minisymbolleiste.png`:
Schriftart, Größe, A▲ A▼, F, U, Ausrichtung, Schriftfarbe, Layout/Wachstum ▾, Optionen ▾ / Ausschneiden, Kopieren, Einfügen,
Format übertragen, Löschen, Umrandung/Verbindung, Tags ▾, Bild ▾, Notizen ▾, Anhang ▾, Link ▾):

```
Ausschneiden · Kopieren · Als Link kopieren
Einfügen ▸  Einfügen | Innerhalb einfügen | Unformatierten Text einfügen | Formatierten Text einfügen (RTF)
            Bitmap einfügen | Bild einfügen | Link einfügen | Notizen einfügen | Zweigeigenschaften einfügen
            Als Anmerkung einfügen | Als nächsten Zweig einfügen | Inhalte einfügen…
────
Nur Zweig löschen · Zweig und Unterzweige löschen · Zweig formatieren… · Zweig(e) senden an ▸
Folie von Zweig erstellen · Position zurücksetzen
Erweitern ▸  Unterzweige zählen | Nächste Ebene | Zweig reduzieren | 1 Ebene | 2 Ebenen | Alle Ebenen
             Gesamten Zweig reduzieren | Map reduzieren | Zweig fokussieren
────
In Gantt-Diagramm anzeigen
────
Einfügen ▸  Zweig | Zweig (wie vorheriger Nebenzweig) | Unterzweig | Oberzweig | Anmerkung | Freie Anmerkung
            Freihandeingabe | Umrandung | Verbindung | Map Part… | Map…
────
Symbole · Tags · Notizen · Bild · Dateien anhängen… · Link hinzufügen… · Link bearbeiten…
────
Optionen ▸ (u. a. Filter ignorieren, Angedockt bei freien Anmerkungen)
```

**Rechtsklick auf Map-Hintergrund** („MainPopup“): Einfügen · Hauptzweig einfügen · Freie Anmerkung einfügen ·
Freies Bild einfügen ▸ (Aus Bibliothek / Aus Datei…) · Verbindung einfügen · Map anpassen · Map reduzieren ·
Map ausgleichen · Hintergrund ▸ (Bild aus Bibliothek zuweisen…, Eigenschaften Hintergrund) · Vollbildmodus ·
Alle Zweigpositionen zurücksetzen · Alle Zweige aktualisieren.

**Rechtsklick auf Verbindung** („RelationshipPopup“): Einfügen · Anmerkung einfügen · Löschen · Verbindung formatieren… ·
Verbindungsform ▸ (Form: Bezier | Gerade | Gekrümmt | Winklig | Rechtwinklig; Pfeile: Kein–Offener Pfeil |
Oval–Offener Pfeil | Karo–Offener Pfeil | Offener–Offener Pfeil | Karo–Karo | Oval–Oval | Kein–Kein) · **Umkehren** ·
**Springen zu <Zweig A>** / **Springen zu <Zweig B>** · **Automatisch anpassen**.

**Rechtsklick auf Umrandung**: Ausschneiden · Kopieren · Einfügen · Löschen · **Klammerzweig einfügen** ·
Umrandung formatieren… · Umrandungsform ▸.

**Rechtsklick auf Status-Symbol**: 0 / 25 / 50 / 75 / 100 Prozent · Nächstes Status-Symbol · Entfernen.
**Rechtsklick auf Symbol allgemein**: Ersetzen durch ▸ · Weitere Symbole · Name der Markierung bearbeiten · Weitersuchen /
Vorigen suchen · Schnellfilter ▸ (Zweige mit dieser Markierung anzeigen/ausblenden, Filter entfernen) · Entfernen ·
Alle Symbole entfernen.
**Rechtsklick auf Link-Symbol**: Link öffnen · Link hinzufügen… · Link bearbeiten… · Verknüpfte Map einfügen ·
Link ausschneiden/kopieren/einfügen · Nach oben verschieben · Link entfernen · In Explorer anzeigen · Links verwalten….
**Rechtsklick auf Notiz-Symbol**: Notizen bearbeiten · Notizen ausschneiden/kopieren/einfügen · Notizen drucken… ·
Notizen-Schnelldruck · Notizen entfernen.
**Rechtsklick auf Ein-/Ausklapp-Knopf**: Kontextmenü mit **„Unterzweige zählen“** (Zähler an/aus).
**Format-Dialoge, Knopf „Map-Design ▾“**: Als Standarddesign für diese Map speichern · Auf Standarddesign für diese
Map zurücksetzen · Auf übergeordnetes Design zurücksetzen · Auf Systemvorgabe zurücksetzen.

---

## 3. Map-Elemente und ihr Verhalten

![Thementypen](bilder/ref17_thementypen.png)
*`ref17_thementypen.png`: blaues Hauptthema (Mitte), grüne Hauptzweige, graue Unterzweige, gelbe Anmerkung (Callout,
Sprechblase), orange freie Anmerkung links oben; Ein-/Ausklapp-Kreise mit „–“.*

### 3.1 Hauptthema (Zentralthema)
- Wird bei jeder neuen Map automatisch angelegt („Hauptthema“), kann nicht gelöscht/entfernt werden, hat kein Elternthema
  (deshalb kein „Übergeordneter Zweig“ und keine Anmerkung am Hauptthema).
- Hat **zwei Schnell-Hinzufügen-Rauten (links und rechts)** → neuer Hauptzweig auf dieser Seite.
- Bei ausgewähltem Hauptthema wirken Layout-/Nummerierungs-/Sortier-/Reduzieren-Befehle auf die **ganze Map**;
  „Allgemeines Layout“ (Organisches Aussehen, Schatten, Linienbreite Hauptzweige, Mindesthöhe Hauptzweige) nur hier.
- Ziehen am Hauptthema **verschiebt die ganze Map** (Panning).

### 3.2 Hauptzweig (Main Topic)
- Kinder des Hauptthemas; Verteilung links/rechts automatisch (Option „Neue Hauptzweige symmetrisch anordnen“ –
  abwechselnd rechts/links). Sortierung: **beginnt rechts oben und läuft im Uhrzeigersinn**.
- Hat einen **Ziehpunkt** (kleines Dreieck, Bild `ref17_hauptzweig_ziehpunkt.png`); Ziehen daran, mit **Alt** oder mit
  **rechter Maustaste** = frei positionieren (Ziehpunkt wird schwarz = „frei positioniert“, bleibt ungefähr dort,
  weicht bei Überschneidung leicht aus). Zurück: Rechtsklick → „Position zurücksetzen“, alle: Strg+Alt+Leertaste.
- „Map ausgleichen“ (Alt+Strg+B) verteilt Hauptzweige gleichmäßig auf beide Seiten.

### 3.3 Unterzweig (Subtopic)
- Ab Ebene 2 (Level 1 im XML) eigenes Format, ab Ebene 3 gilt das Level-2-Format für alle tieferen Ebenen.
- Standard ab Ebene 3: **Form „Linie“** (nur Unterstrich, keine Box) – sehr typisch für die Referenz.

### 3.4 Freie Anmerkung (Floating Topic)
- Einfügen: Befehl „Freie Anmerkung“ und dann auf den Hintergrund klicken; **Klick auf Map-Hintergrund + an blauem Pfeil
  tippen**; **Doppelklick auf Map-Hintergrund** (Option); **Umschalt+Ziehen** löst einen Zweig ab bzw. verschiebt frei;
  Einfügen aus Zwischenablage bei leerer Auswahl.
- Hat eigenen Unterbaum (eigene Design-Gruppe „Label…“), nur **eine** Schnell-Hinzufügen-Raute (rechts → Unterzweig).
- Option **„Angedockt“**: Freie Anmerkung weicht wachsenden Zweigen aus; deaktivieren erlaubt Überlappung, wird beim
  Verschieben automatisch wieder aktiv.
- Seit 2016 auch in der Gliederungsansicht sichtbar.

### 3.5 Anmerkung (Callout)
![Anmerkung](bilder/ref17_anmerkung_schnell_hinzufuegen.png)
- An Zweig (nicht Hauptthema), an Verbindung („Anmerkung einfügen“ = Beschriftung) oder an Umrandung (= Klammerzweig).
- Tastatur **Strg+Umschalt+Enter**. Form Standard: abgerundete Sprechblase mit Spitze zum Zweig, gelblich.
- Bewegt sich beim Verschieben mit dem Elternzweig; anderes Elternteil nur per Ausschneiden/Einfügen.
- Kann Unterzweige haben (eine „+“-Raute rechts). Beim „Zweig entfernen“ des Elternzweigs werden Anmerkungen zu freien Anmerkungen.

### 3.6 Verbindung (Relationship)
![Verbindung](bilder/ref17_verbindung_linie.png) ![Anfasser](bilder/ref17_verbindung_anfasser.png) ![Beschriftung](bilder/ref17_verbindung_beschriftung.png)
- Erstellen: Befehl „Verbindung“ → Cursor wird zum Verbindungssymbol → auf ersten, dann zweiten Zweig klicken.
  (Neuere Versionen zusätzlich: Thema auf Thema ziehen → „Insert Relationship“, Kürzel Strg+Umschalt+R – siehe 9.2.)
- Standardoptik: **orange-braun gepunktet (`#C04B00`, RoundDot, 1,5), Bézier, Start ohne Pfeil, Ende mit Pfeil**.
- Ausgewählt: **rote runde Anschlusspunkte** an beiden Enden (ziehen = anderer Anschlusspunkt am Zweig oder anderer Zweig)
  und **zwei gelbe Rauten/Quadrate als Bézier-Kontrollpunkte** (ziehen = Form ändern → „Automatisch anpassen“ wird aus).
  Zwischen den gelben Rauten erscheint das editierbare Feld **„Beschriftung“** (bleibt nur sichtbar, wenn bearbeitet).
- „Automatisch anpassen“ (Standard an): Linie folgt optimalem Pfad, wenn Zweige verschoben werden.
- **Teilverbindung**: Ist ein Ende unsichtbar (eingeklappt, gefiltert, andere Folie), zeigt der sichtbare Zweig einen kurzen
  Pfeil-Stummel; Hover → Tooltip „Zugehörig: <Zweig>“; Doppelklick klappt den Weg dorthin auf (`ref17_verbindung_hover.png`).
- Kontextmenü: Umkehren, Springen zu A/B, Form, Pfeilkombinationen; Doppelklick/Alt+Enter = Formatieren-Dialog.
- In der Gliederungsansicht unsichtbar.

### 3.7 Umrandung (Boundary)
![Umrandungstypen](bilder/ref17_umrandungen_typen.png) ![Umrandung ausgewählt](bilder/ref17_umrandung_schnell_hinzufuegen.png)
- Zwei Arten: **gruppierend** (Umriss um Zweig + Unterbaum, optional Füllung) und **zusammenfassend (Klammer)** –
  Klammer rechts am Unterbaum, an die ein **Klammerzweig** angehängt wird (der wieder wachsen kann).
- Erstellen: Zweig wählen → Umrandung ▾ → Typ (Strg+Umschalt+B = Standardtyp). Umrandungen können verschachtelt sein.
- Formen: Gerade Linien, Zickzack, Wolken (Scallops), Wellen, **Gekrümmte Linien (Standard)**, Rechteck, Abgerundetes
  Rechteck; Klammern: Eckig, Winkel, Bogen, Kurve (`SummaryElbow`, `SummaryShearedElbow`, `SummaryArc`, `SummaryCurve`).
- Ausgewählt: blauer Rahmen + eine „+“-Raute rechts (→ Klammerzweig/Anmerkung).
- In der Gliederungsansicht unsichtbar.

### 3.8 Notizen
![Notiz-Symbol](bilder/ref17_notizen.png)
- Rich-Text (Schrift, Farben, Listen, **Tabellen**, Bilder, Links, Datum) im **Notizenfenster** (rechts senkrecht oder
  unten waagerecht, „Größer“-Knopf, eigene Symbolleiste). Öffnen: **F11** oder **Strg+T**, Rechtsklick → Notizen,
  Klick aufs Notiz-Symbol. Fenster bleibt offen und zeigt die Notiz des jeweils gewählten Zweigs;
  Strg+Umschalt+Bild↓/↑ = nächste/vorige Notiz.
- Am Zweig erscheint ein **Notizblock-mit-Stift-Symbol** rechts neben dem Text; Hover zeigt Vorschau.
- Standard-Notizschrift im Design: **Verdana 10 pt, schwarz**.

### 3.9 Links, Anhänge, Bilder, Beschriftung, Erinnerung
- **Link** (Strg+K): Datei, Ordner, Webseite, anderer Zweig (auch in anderer Map), neues Dokument, E-Mail. Mehrere Links
  pro Zweig (Mehrfach-Link-Symbol mit Liste). Symbol zeigt Ziel-Typ (Map, Ordner, Web; optional Favicon). Absolut/relativ.
- **Anhang** (Strg+Umschalt+H): Datei wird **in die .mmap eingebettet** (`bin/`); Büroklammer-Symbol; mehrere pro Zweig;
  „Anhänge verwalten“ (Strg+Umschalt+T).
- **Bild**: am Zweig (Position Text links/rechts/oben/unten vom Bild, `TopicTextAndImagePosition`), als eigener Zweig oder
  **freies Bild** (frei verschiebbar). Skalieren an blauen Ziehpunkten. Formate bmp, emf, wmf, gif, jpg, pcx, png.
  Bibliothek mit 3 220 Clipart-Bildern in 17 Kategorien.
- **Beschriftung** (Label, Strg+Umschalt+F5): kurzer Text als Anker (Web-Export).
- **Erinnerung**: Zweig-Erinnerung mit Datum/Uhrzeit und Popup.
- **Datum & Uhrzeit**: Strg+Umschalt+D (aktuell), Alt+Strg+D (Dialog) – fügt Text in den Zweig ein.

### 3.10 Markierungen (Symbole, Tags, Prioritäten, Fortschritt, Farben)
![Map-Index](bilder/ref17_fenster_beschriftet.png) ![Stock-Icons](bilder/ref17_stock_icons_galerie.png)

**Standard-Markierungsliste (`Standard.mmms`, Referenz 17 deutsch):**

| Gruppe | Einträge (Name → Icon) | exklusiv? |
|---|---|---|
| **Priorität** | Priorität 1 … 5 (Ziffer in farbigem Quadrat: 1 rot, 2 blau, 3 grün, 4 orange, 5 lila) – XML erlaubt Prio1…Prio9 | ja (eine pro Zweig) |
| **Status** | Nicht fertig (0 %, leerer Kreis) · Zu einem Viertel fertig (25 %) · Zur Hälfte fertig (50 %) · Zu drei Vierteln fertig (75 %) · Fertig (100 %, grüner Haken; in älteren Versionen blauer Haken) | ja |
| **Ressourcen** | spezielle Tags aus Aufgabeninfo | – |
| **Allgemeine Tags** | frei angelegte Tags | – |
| **Flaggen** | Ja (grün) · Vielleicht (gelb) · Diskussion (orange) · Risiko (rot) · Verschieben (lila) · Rückstellen (blau) · Nein (schwarz) | ja |
| **Pfeile** | Auf · Nach unten · Links · Rechts | ja |
| **Smileys** | Glücklich · Neutral · Verärgert | ja |
| **Einzelne Symbole** | Pro (Daumen hoch) · Contra (Daumen runter) · Frage · Achtung · Entscheidung (Richterhammer) · Datum (Kalender) · Kosten (Dollar) · Alarm | nein |
| **Füllfarben / Schriftfarben** | benannte Farben werden Markierungen (z. B. „rot = wichtig“) | – |

Verhalten (CHM `map_markers`):
- Anwenden über Einfügen → Symbole ▾ (Galerie), Map-Index-Liste, Mini-Symbolleiste, Tastatur
  (**Strg+Umschalt+1…9** Priorität, **Strg+Umschalt+0** Prioritäten entfernen, **Alt+Strg+P / Alt+Strg+Umschalt+P**
  Fortschritt vor/zurück, **Strg+1…9** frei belegbare Bibliotheks-Symbole, **Alt+Strg+0** alle Symbole entfernen).
- **Toggle**: Klick auf ein Symbol, das schon am Zweig ist, entfernt es; bei Mehrfachauswahl mit gemischtem Zustand
  zuerst entfernen, zweiter Klick setzt es bei allen.
- **Klick auf ein Symbol am Zweig schaltet zum nächsten Symbol der Gruppe** (Priorität 1→2→…, Status 0→25→50→…,
  Flagge grün→gelb→…). → Genau das ist die Grundlage für Areoles Abhak-Modus.
- Gruppen können „einander ausschließend“ sein (Standard bei Priorität/Status/Flaggen/Pfeilen/Smileys).
- Symbole per Drag auf anderen Zweig = kopieren, mit Strg = verschieben (sic, Konvention der Referenz).
- Priorität/Status-Symbole sind **gekoppelt an die Aufgabeninfo** (Symbol setzen = Aufgabeninfo setzen und umgekehrt).
- **Tags**: Textetiketten **unter** dem Zweigtext (seit 2016 mit Hintergrundfarbe, Bild `ref17_markierungen.jpg`:
  `XXX: YYY` = Gruppenname: Tag; Gruppennamen ein-/ausblendbar). Mehrere Tags/Gruppen pro Zweig.
- **Legende**: Map-Index → „+“ → „Legende in Map einfügen“ erzeugt einen Zweig-Baum mit Gruppen und benannten
  Markierungen (nicht automatisch aktualisiert).
- „Größere Symbole und Aufgabeninfo-Bilder anzeigen“ (Option Visuelle Effekte).
- Gliederungsansicht zeigt nur Icon- und Schriftfarben-Markierungen (Symbol-Spalte links).

### 3.11 Aufgabeninfo
![Aufgabeninfo am Thema](bilder/ref17_aufgabeninfo_am_thema.jpg)
- Felder: Priorität, Status/Fortschritt %, Startdatum, Fälligkeitsdatum, Dauer (Stunden/Tage/Wochen/Monate, Werktage
  nach Map-Kalender), Aufwand (optional), Ressourcen (Komma/Semikolon), Meilenstein, Kategorie (→ Tags).
- **Darstellung am Zweig**: Prioritäts- und Status-Icon vor dem Text; darunter ein **kleiner Kasten** mit Kalender-Icon
  `07.09 - 11.09 : 5 Werktag(e)` und Personen-Icon `R: <Ressourcen>` (Bild oben). Im Gantt-Screenshot erscheint der
  Kasten orange hinterlegt (`ref17_gantt_ansicht.png`).
- Direkt am Zweig editierbar: Klick aufs Datum → Popup-Kalender. Aufgabeninfo-Elemente per Drag auf andere Zweige
  kopieren (Strg = verschieben). Rechtsklick → „<Element> entfernen“ / „Alle Aufgabeninfo-Textelemente entfernen“.
- **Aufrollen**: Elternaufgaben berechnen Start/Ende/Fortschritt aus Kindern (berechnete Werte grau, schreibgeschützt).
- Überfällige Aufgaben werden in neueren Versionen mit Warn-Icon/rot markiert.

### 3.12 Zweigeigenschaften, Formeln, Smart Fill, Nummerierung
- **Eigenschaften**: benutzerdefinierte Felder (Text, Zahl, Währung, Datum, Liste, Prozent …) pro Zweig, als Tabelle
  unter dem Zweig; **Autocalc**/**Formeln** rechnen über Unterzweige (Summe etc.).
- **Smart Fill**: bis zu 3 Regeln (Eigenschaft + Bedingung → Füllfarbe), überschreibt manuelle Füllfarbe.
- **Nummerierung**: Schemata (1. / 1.1 / A. / I. …) ab gewähltem Zweig bis zu einer Tiefe; automatisch neu durchnummeriert;
  Nummern nicht direkt editierbar.
- **Zweig aufteilen**: Text an Leerzeichen in mehrere Neben- oder Unterzweige teilen (Alt+Strg+Enter / Alt+Strg+Einfg);
  an Cursorposition teilen (Alt+Umschalt+↓ / →). Nicht rückgängig machbar (!).

---

## 4. Layouts und Ansichten

### 4.1 Zweiganordnung (Layout) – pro Zweig vererbt
Gewählt über Entwurf → Layout ▾ bzw. Dialog „Zweig formatieren → Layout Unterzweige“; gilt für den gewählten Zweig und
seine Unterzweige (Hauptthema = ganze Map). XML: `SubTopicsGrowth` (Horizontal/Vertical), `SubTopicsGrowthDirection`,
`SubTopicsShape` (Vertical, ConvexEllipse, ConcaveEllipse, ConvexCorner, ConcaveCorner, Inclined, Declined),
`SubTopicsAlignment`.

| Layout (de) | Beschreibung | Vorlage (Leere Vorlagen) |
|---|---|---|
| **Map** (radial/Standard) | Hauptzweige links und rechts vom Hauptthema, Unterzweige wachsen horizontal nach außen | Standard-Map, Radiale Map |
| **Rechts ausgerichtete Map** / links | alle Hauptzweige auf einer Seite | Rechts ausgerichtete Map |
| **Baum** (Tree) | Unterzweige untereinander, eingerückt, senkrechte Sammellinie links (`SubTopicsTreeConnectionPoint="Inside"`) | Baum-Map |
| **Organigramm** | Wachstum nach unten, Organigramm-Tiefe einstellbar (Standard 3 Ebenen, darunter wieder Map-Layout) | Organigramm-Map |
| **Zeitachse** (Timeline, Referenz 17 neu) | horizontale (oder vertikale) Zeitleiste als dicker Balken, Ereignisse als Zweige daran, Unterzweige darunter | Zeitachse |
| **Konzept-Map** | Flussdiagramm-Mechanik: freie Positionierung + beschriftete Verbindungen | Konzept-Map |
| **Flussdiagramm** | freie Positionierung, Formen (Daten, Datenbank, Entscheidung/Karo, Dokument, Vordefinierter Vorgang, Kapsel), Schwimmbahnen horizontal/vertikal; Schnell-Hinzufügen-Rauten in **alle 4 Richtungen**; Reduzieren/Nummerieren/Aufteilen deaktiviert | Flussdiagramm, Schwimmbahn-Vorlagen |

![Leere Vorlagen](bilder/ref17_leere_vorlagen_galerie.png)
*`ref17_leere_vorlagen_galerie.png`: Vorschaubilder aller leeren Vorlagen (aus den `.mmat`-Dateien gerendert).*
![Flussdiagramm](bilder/ref17_flussdiagramm_typen.png) ![Zeitachse](bilder/ref17_zeitachse.png)

**Linienstil der Unterzweig-Verbindungen** (Entwurf → Linie ▾): Keine Linie · Gerade · Bogen · Kurve · Winkelform ·
**Abgerundete Winkelform (Standard)** · Eckige Winkelform · Winkel (`None, Straight, Arc, Curve, Elbow, RoundedElbow,
ShearedElbow, Angle`). **Linienanker** (`SubTopicsConnectionPoint`): Mitte, Außen (Standard), Verteilt, Innen.
**Allgemeines Layout**: Organisches Aussehen (Hauptäste wie handgezeichnet, sich verjüngend), Schatten, Linienbreite
Hauptzweige, Mindesthöhe Hauptzweige.

### 4.2 Dokumentansichten

| Ansicht | Kern | Bild |
|---|---|---|
| **Mapansicht** | Standard; alle Elemente sichtbar; Raster optional („An Raster ausrichten“) | `ref17_mapansicht.png` |
| **Gliederung** (Outline) | Baumliste mit ⊞/⊟, Spalten **Symbole** (links) · **Zweige** · **Notizen** · **Links** · **Angehängte Dateien** (Spalten per Rechtsklick auf Kopf wählbar); Hauptthema als blaue Kopfzeile; **nicht** sichtbar: Füllfarben, Verbindungen, Umrandungen, Aufgabeninfo, Beschriftungen, Bilder. Navigation: Bild↑/↓, Pos1/Ende, ← Eltern, → erstes Kind. D&D: linke Hälfte des Ziels = Nebenzweig, rechte Hälfte = Unterzweig. | `ref17_gliederungsansicht.png` |
| **Verknüpfte Maps** | Vorschaukacheln der per Link verbundenen Maps (1., 2., alle Ebenen), Tab „M: <Map>“; Befehle auf mehrere Maps | `ref17_mehrere_maps_tabs.png` |
| **Gantt** | **unter** (oder neben) der Map angedockt: links Aufgabenliste (Aufgabe · Start · Fällig · Status · Ressourcen), rechts Balken; Wochenenden grau, Heute-Linie, Abhängigkeiten als Pfeile, Meilenstein-Raute, Balken ziehen = verschieben, Enden ziehen = Dauer (rastet auf Tage), Map-Zweig ins Gantt ziehen = Aufgabe; eigener Zoom-Regler in der Statusleiste | `ref17_gantt_ansicht.png` |
| **Folien** | links Folien-Leiste mit Miniaturen; Folie = Ausschnitt eines Zweigs; „Map anzeigen“ oben rechts; Anheften/Lösen der Seitenumrandung; „Präsentation abspielen“ | `ref17_folienansicht.png` |
| **Walk-Through / Präsentation** | Vollbild, nur Map + untere Steuerleiste (Map öffnen ▾, Optionen ▾, Start, Vorheriger, Weiter, Zoom, Präsentation beenden); Zweige auf-/zuklappbar, sogar editierbar | `ref17_praesentation.png` |
| **Analyseansicht** | 2-Achsen-/Quadranten-/Band-Diagramm, Zweige hineinziehen, Markierungen automatisch zuweisen | `ref17_analyseansicht.png` |
| **Brainstorming** | Modus mit Aufgabenbereich (1. Herausforderung definieren, 2. Ideen entwickeln, 3. Kategorisieren und Optimieren), Ideenkarten, Timer | `ref17_brainstorming.png` |

Wechsel: Ansicht → Dokumentansichten oder Statusleisten-Knöpfe; jede Map merkt sich ihre letzte Ansicht.
**Fenster teilen** (horizontal/vertikal): zwei unabhängige Ansichten derselben Map (eigener Zoom, Filter, Auswahl).
**Mini-Ansicht**: Übersichtsfenster mit blauem Sichtrechteck (`ref17_mini_ansicht.png`).

### 4.3 Filter, Fokus, Detail
- **Filter wirken kumulativ** und werden **mit der Map gespeichert**. Aktiver Filter → Filterindikator links unten.
- **Direkt**: Auswahl → Einblenden (nur Auswahl zeigen) / Ausblenden (Auswahl verstecken).
- **Sofort-Aufgabenfilter** in den Menüs Einblenden/Ausblenden (z. B. überfällig, fällig heute/diese Woche, Priorität …).
- **Power-Filter** (= Power-Auswahl als Filter): Kriterien-Kategorien **Markierungen** (eine/alle), **Aufgabeninfo**
  (Start, Fällig, Dauer, Aufwand), **Zweigstil**, **Info überarbeiten** (Autor, Zeitraum), **Text und andere Eigenschaften**
  (Text, hat Notizen/Links/Anhänge/Bilder/Beschriftung/Erinnerung …, alle/eine); „Zweige erweitern, um alle Treffer
  anzuzeigen“; „Zunächst Filter entfernen“; **Gespeicherte Abfragen**. Modi: Ausblenden oder **Abblenden** (Fade).
- **Schnellfilter** am Symbol/Tag (Rechtsklick).
- **Zweig allein einblenden** (F4) + „Eine Ebene höher einblenden“ + „Andere Zweige einblenden“.
- **Filter ignorieren** pro Zweig (Optionen → Filter ignorieren), gelistet im Map-Index.
- **Zweig fokussieren** (F3): zentriert, erweitert den Zweig optimal, reduziert Geschwister/Hauptzweige.
- **Detailebenen**: Alt+Umschalt+1…9, Alt+Umschalt+. (alle), Strg+D (nächste Ebene), Map reduzieren (Strg+F3).
- **Ein-/Ausblenden**: ganze Elementklassen ausblenden (Notizen-Symbole, Links, Anhänge, Tags, Gruppennamen für Tags,
  Aufgabeninfo, Verbindungen, Umrandungen, Bilder, Ziehpunkte für Hauptzweige, Revisionsnummer/Änderungsdatum,
  Folien-Symbole …), „Auf Vorgabe zurücksetzen“.

---

## 5. Interaktionsdetails

### 5.1 Themen einfügen
| Was | Tastatur | Maus |
|---|---|---|
| Hauptzweig | Enter (bei Auswahl Hauptthema) bzw. Einfg | Doppelklick auf Map-Hintergrund (Option), „+“-Raute links/rechts am Hauptthema |
| Nebenzweig danach | **Enter** | „+“-Raute unten am Auswahlrahmen |
| Nebenzweig davor | **Umschalt+Enter** | „+“-Raute oben |
| Unterzweig | **Einfg** oder **Strg+Enter** | „+“-Raute in Wachstumsrichtung (rechts bzw. links) |
| Übergeordneter Zweig | **Strg+Umschalt+Einfg** | „+“-Raute zur Elternseite (links bei rechtem Ast) |
| Anmerkung (Callout) | **Strg+Umschalt+Enter** | Befehl „Anmerkung“ |
| Freie Anmerkung | – | Klick/Doppelklick auf Hintergrund, Umschalt+Ziehen |

> **Korrektur zum Areole-Konzept (`CLAUDE.md`, Abschnitt 2):** Dort steht „Strg+Shift+Enter = Elternthema“. In
> Referenz 17 (de und en) ist **Strg+Umschalt+Enter = Anmerkung (Callout)** und **Strg+Umschalt+Einfg = Übergeordneter
> Zweig**. Bitte im Konzept korrigieren.

**Schnell-Hinzufügen-Rauten** (Bild `ref17_thema_schnell_hinzufuegen.png`): Der ausgewählte Zweig bekommt einen
**blauen, dicken, abgerundeten Auswahlrahmen** mit **vier blauen Rauten mit weißem „+“** (oben, unten, links, rechts).
Oben/unten = Nebenzweig davor/danach, außen = Unterzweig, innen (zum Elternteil) = übergeordneter Zweig.
Hauptthema: links/rechts = Hauptzweig. Freie Anmerkung/Anmerkung/Umrandung: nur eine Raute.
Ab **Zoom ≤ 50 %** werden Auswahlrahmen-Rauten nicht angezeigt; per Option komplett abschaltbar (Flussdiagramm/Zeitachse
zeigen sie immer). Flussdiagramm: Rauten in Grün (`ref17_neues_thema_start.png`), Zweig wird in Klickrichtung angelegt
und mit Pfeil verbunden.

**Neuer Zweig** erscheint mit Platzhaltertext („Hauptzweig“, „Unterzweig“, „Zweig“) **ausgewählt und im Tippmodus**:
direkt lostippen ersetzt den Text, Enter bestätigt (Enter danach erzeugt den nächsten Nebenzweig → schnelles
Listentippen). Option „Eingabe ersetzt Auswahl“.

### 5.2 Text bearbeiten (Inline)
- Zweig ausgewählt + **Tippen** = Text ersetzen. **F2** = Bearbeiten (Text markiert), erneuter Klick in den Text = Cursor setzen.
- **Leertaste** = Bearbeiten am Ende, **Umschalt+Leertaste** = am Anfang (Hilfe widerspricht sich an einer Stelle; Tabelle
  der Tastenkürzel ist maßgeblich: Leertaste = Ende, Umschalt+Leertaste = Anfang).
- **Umschalt+Enter** (oder Strg+Enter) im Editiermodus = Zeilenumbruch; Enter = fertig; **Esc** = abbrechen.
- Pos1/Ende (Zeile), Strg+Pos1/Strg+Ende (ganzer Text); Fett/Kursiv/Unterstrichen auf markierte Zeichen.
- Mauszeiger nahe Text zeigt kleinen Text-Cursor-Strich (Hinweis, dass Klick in den Text editiert).
- **Breite**: Ziehen am seitlichen Rand des Auswahlrahmens (Doppelpfeil, Bild `ref17_thema_breite_aendern.png`) setzt
  feste Breite → Textumbruch; **Doppelklick auf den Rand** = zurück auf einzeilig/Auto. Design: `TopicWidthControl`
  (AutoWidth/FixedWidth/NoWrap), bevorzugte Breite pro Ebene.

### 5.3 Auswahl
- Klick = auswählen (blauer Rahmen). **Strg+Klick** = hinzufügen/entfernen. **Umschalt+Pfeile** = erweitern.
- **Gummiband** auf Hintergrund (halbtransparentes blaues Rechteck, `ref17_auswahlrechteck.png`) wählt alle berührten Zweige.
- Klick auf Hintergrund = Auswahl aufheben. Strg+A = alles. Weitere: siehe Tastenkürzel (Nebenzweige, Unterzweige, Eltern).
- **Auswahlverlauf**: Rücktaste/Strg+Rücktaste springt durch zuvor gewählte Zweige.
- **Hover-Hervorhebung** (Option): Zweig unter dem Cursor bekommt Rahmen/Highlight.
- Nicht ausgewählte Objekte können beim Bearbeiten abgeblendet werden (`FadeNotSelectedObjects`).

### 5.4 Drag & Drop
![Drag & Drop](bilder/ref17_thema_umsortieren.png) ![Flussdiagramm-Drag](bilder/ref17_drag_drop.png)
- Zweig(e) ziehen → **halbtransparente Kopie** folgt dem Cursor; **Ziel-Anzeige**: Der künftige Elternzweig wird **rot/rosa
  hervorgehoben (dicker Rahmen)**, die Einfügeposition als **roter Linien-Platzhalter/Strich** zwischen den Geschwistern
  (Bild: „Küche“ rot umrahmt, rosa Balken zeigt Platz zwischen „Souschef“ und „Abteilungsköche“).
- Die Referenz wählt automatisch die beste Ablage (Unterzweig / Nebenzweig je nach Position relativ zum Ziel).
- **Strg** = kopieren, **Umschalt** = als freie Anmerkung lösen/verschieben, **Alt** oder **rechte Maustaste** =
  Hauptzweig frei positionieren.
- Auch zwischen zwei geöffneten Maps (Tabs abgetrennt) und in Gliederung, Folien, Walk-Through.
- Option „An Raster ausrichten“.
- Symbole, Tags, Aufgabeninfo-Elemente sind ebenfalls ziehbar (kopieren; Strg = verschieben).
- Esc bricht ab.

### 5.5 Ein-/Ausklappen
![Ausgeklappt](bilder/ref17_ausgeklappt.png) ![Eingeklappt mit Zähler](bilder/ref17_eingeklappt_zaehler.png)
- Jeder Zweig mit Kindern zeigt **auf der Verbindungslinie direkt außerhalb des Zweigs** einen **kleinen weißen Kreis**:
  **„–“** = ausgeklappt; eingeklappt = **Kapsel mit Anzahl der versteckten direkten Unterzweige** (seit 2016,
  vorher „+“). Option „Unterzweige zählen“ per Rechtsklick auf den Knopf.
- Wo die Hauptast-Linie vom Hauptthema am Hauptzweig ankommt, sitzt ein **kleiner hohler Kreis** (Anschlusspunkt), siehe
  `ref17_mapansicht.png` und `ref17_umrandung_schnell_hinzufuegen.png`.
- **Strg+Klick** = Ebene für Ebene; **Umschalt+Klick** = alle Ebenen auf/zu.
- Gedruckt/exportiert wird **so wie angezeigt** (eingeklappt bleibt eingeklappt).
- Kollaps-Knöpfe per Design ausblendbar (`HideCollapseSign`).

### 5.6 Formatierung
- Ribbon Entwurf/Start, **Mini-Symbolleiste** beim Rechtsklick, Dialog **„Zweig formatieren“** (Register: Form und Farbe ·
  Layout Unterzweige · Ausrichtung, Größe und Ränder · Allgemeines Layout [nur Hauptthema]) mit **Übernehmen**-Knopf und
  **Map-Design ▾**-Knopf (als Standard dieser Ebene speichern / zurücksetzen).
- Doppelklick auf Auswahlrahmen (Option) / **Alt+Enter** auf Objekt = Formatieren-Dialog.
- **Format übertragen** (Pinsel; Doppelklick = mehrfach, Esc beendet); **Formatierung löschen** (Strg+Leertaste) setzt auf
  Design zurück.
- Zweigformen: Keine Linie, Linie, Rechteck, **Abgerundetes Rechteck**, Sechseck, Achteck, Kreis, Oval, Karo, Kapsel,
  Daten, Datenbank, Vordefinierter Vorgang, Dokument, **Eigene Bilder** (beliebiges Bild als Form, mit Textbereich).
- Füllfarbe mit Transparenz; **Farbverläufe** global per Option „Füllfarbverlauf anzeigen“ (deshalb wirken Maps der Referenz
  „glänzend“). Linienfarbe färbt **Formrand und abgehende Verbindungslinie**.
- **Großschreibung** pro Ebene (Design): z. B. Hauptthema „Satzanfang groß“.
- Zweigstile (benannt) und Map-Designs (siehe 8.4).

### 5.7 Auto-Layout und Abstände
- Auto-Layout ist immer an (`UseAutoLayout="true"`): Zweige rücken bei jeder Änderung nach, Hauptzweige verteilen sich
  links/rechts, freie Anmerkungen weichen aus (wenn „angedockt“).
- Abstände pro Ebene im Design (Werte in mm, siehe 7.2): `DistanceFromParent` (Abstand Eltern→Kinder),
  `DistanceBetweenSiblings` (zwischen Geschwistern), jeweils horizontal und vertikal getrennt;
  `MinimumMainTopicsHeight` (Mindesthöhe Hauptzweige).
- Auswahl wird beim Hinzufügen per **animiertem Bildlauf** in den sichtbaren Bereich geholt (Option).

### 5.8 Navigation, Zoom, Pan
- Pfeiltasten springen räumlich (vom Hauptthema ← / → zum obersten Hauptzweig der Seite); Tab/Umschalt+Tab = Dokumentreihenfolge.
- Pan: Ziehen auf Hintergrund **oder am Hauptthema**, Bildlaufleisten, Mausrad (vertikal), Umschalt+Rad (horizontal).
- Zoom: Strg+Mausrad, Strg++ / Strg+-, Strg+0 = 100 %, Strg+F5 = Map anpassen, Alt+F3 = Objekt zentrieren.
- Touch (Windows-Gesten): Tippen = Klick, Drücken+Halten = Kontextmenü (blauer Ring), Ziehen auf Hintergrund = Scrollen,
  2-Finger-Pinch = Zoom, 2-Finger-Tipp = Zoom/Map anpassen, **Drehen** = Zweig auf-/zuklappen, Schubsen links/rechts = Map
  wechseln (CHM `touch_gestures`). Zusätzlich Stiftmodus (Freihand, Gesten) – für Areole nicht nötig.

---

## 6. Vollständige Tastenkürzel-Tabelle (Referenz 17, deutsch)

Quelle: CHM `keyboard_shortcuts.htm` (wörtlich), ergänzt um Hinweise aus `select_topics_and_objects`,
`collapse_and_expand_topics`, `map_markers`, `editing_topics`. **Fett** = häufig benutzt.
Gegengeprüft (2026-11-19) mit den Tastaturtabellen (Accelerator-Ressourcen) des Programms und der deutschen
Sprach-DLL: wo die Hilfe falsch lag, steht hier die echte Belegung (Auswahlverlauf, Umschalt+F3); Kürzel, die nur
in den Tabellen stehen, sammelt 6.1. Der Test `test/input/shortcuts_reference_test.dart` liest **alle Tabellen
dieses Kapitels** und prüft sie gegen die Befehls-Registry von Areole; Ausnahmen nur laut 6.2.

### Map-Dokumente
| Aktion | Taste |
|---|---|
| **Neue Map** | **Strg+N** |
| **Map öffnen** | **Strg+O** |
| Suche nach Map | Alt+Strg+Umschalt+F |
| **Speichern** | **Strg+S** |
| Speichern unter | F12 |
| Map schließen | Strg+W, Strg+Umschalt+F4 |
| Seitenansicht | Strg+F2 |
| **Drucken** | **Strg+P** |
| Vorige/nächste angezeigte Map | Alt+← / Alt+→ |
| Nächste Map | Strg+F6, Strg+Tab |
| Vorherige Map | Strg+Umschalt+F6, Strg+Umschalt+Tab |

### Navigieren
| Aktion | Taste |
|---|---|
| **Zweig darüber/darunter/links/rechts** | **Pfeiltasten** |
| Nächster/vorheriger Zweig (Dokumentreihenfolge) | Tab / Umschalt+Tab |
| Oberster / unterster Nebenzweig | Pos1 / Ende |
| Auswahlverlauf zurück / vor | Rücktaste / Umschalt+Rücktaste |

### Anzeigen (Map-Fenster)
| Aktion | Taste |
|---|---|
| **Vergrößern / Verkleinern** | **Strg++ / Strg+-** (auch Strg+=) |
| **Map an Bildschirm anpassen** | **Strg+F5** |
| 100 % | Strg+0 |
| Bildlauf klein | Strg+Pfeiltasten |
| Bildlauf groß | Bild↑/Bild↓, Strg+Bild↑/Strg+Bild↓ |
| Map zentrieren und alle Zweige reduzieren | Strg+F3 |
| Objekt zentrieren | Alt+F3 |

### Map-Ebenen und Filtern
| Aktion | Taste |
|---|---|
| **Zweig fokussieren** | **F3** |
| Nächste Zweigebene anzeigen | Strg+D |
| 1 / 2 / … 9 Ebenen anzeigen | Alt+Umschalt+1 … 9 |
| Alle Ebenen anzeigen | Alt+Umschalt+. (Punkt) |
| Ausgewählten Zweig reduzieren | Alt+Umschalt+0 |
| Gesamten Zweigbaum reduzieren | Alt+Umschalt+, (Komma) |
| Map reduzieren | Strg+F3 |
| Filter entfernen | Alt+Strg+Umschalt+A |
| Zweig allein stehend / Andere anzeigen | F4 |

### Benutzeroberfläche
| Aktion | Taste |
|---|---|
| **Notizenfenster ein/aus** | **F11**, **Strg+T** |
| Nächste/vorige Zweignotiz (im Notizenfenster) | Strg+Umschalt+Bild↓ / Bild↑ |
| Aufgabenbereiche ein/aus | Strg+Umschalt+F1 |
| Menüband erweitern/reduzieren | Strg+F1 |
| Alt-Tasten-Hinweise (KeyTips) | F10 oder Alt |
| Kontextmenü | Umschalt+F10 |
| Fenster „Hersteller-Cloud (Dateien)“ umschalten | Alt+Q |

### Hinzufügen – Zweige
| Aktion | Taste |
|---|---|
| **Unterzweig** | **Einfg** oder **Strg+Enter** |
| **Nebenzweig (danach)** | **Enter** |
| Nebenzweig davor | Umschalt+Enter |
| **Übergeordneter Zweig** | **Strg+Umschalt+Einfg** |
| **Anmerkung (Callout)** | **Strg+Umschalt+Enter** |

### Hinzufügen – Elemente
| Aktion | Taste |
|---|---|
| Anhang hinzufügen | Strg+Umschalt+H |
| Anhänge verwalten | Strg+Umschalt+T |
| **Link hinzufügen** | **Strg+K** |
| Beschriftung hinzufügen | Strg+Umschalt+F5 |
| Kommentar hinzufügen | Strg+F11 |
| **Notizen hinzufügen** | **Strg+T** |
| **Umrandung hinzufügen** | **Strg+Umschalt+B** |
| Symbol hinzufügen (in der Bibliothek belegbar) | Strg+1, Strg+2 … |
| Alle Symbole entfernen | Alt+Strg+0 |
| **Priorität 1…9** | **Strg+Umschalt+1 … 9** |
| Alle Prioritäten entfernen | Strg+Umschalt+0 |
| **Fortschritt vor / zurück durchlaufen** | **Alt+Strg+P / Alt+Strg+Umschalt+P** |
| Map Part hinzufügen | Strg+Umschalt+N |
| Map Part aktualisieren / alle | F5 / Umschalt+F5 |
| Aktuelles Datum und Uhrzeit einfügen | Strg+Umschalt+D |
| Datum und Uhrzeit (Dialog) | Alt+Strg+D |

### Bearbeiten und Auswählen
| Aktion | Taste |
|---|---|
| **Rückgängig** | **Strg+Z**, Alt+Rücktaste |
| **Wiederholen** | **Strg+Y** |
| **Alles auswählen** (bzw. im Notizenfenster allen Text) | **Strg+A** |
| Auswahl erweitern | Umschalt+Pfeiltasten |
| Alle Nebenzweige / nur unterhalb / nur oberhalb | Strg+Umschalt+A / Umschalt+Ende / Umschalt+Pos1 |
| Neben- und Oberzweige dazu / nächste Unterzweigebene dazu | Strg+Umschalt+← / Strg+Umschalt+→ |
| Übergeordneten Zweig auswählen | Strg+Rücktaste |
| Unterzweige auswählen (Hilfe: „Zweig, Unterzweige, Umrandungen und Verbindungen“) | Umschalt+F3 |

### Ausschneiden, Kopieren, Einfügen, Löschen
| Aktion | Taste |
|---|---|
| **Kopieren** | **Strg+C**, Strg+Einfg |
| Als Link kopieren | Alt+Strg+C |
| **Ausschneiden** | **Strg+X**, Umschalt+Entf |
| **Einfügen** (als Unterzweig der Auswahl; ohne Auswahl als freie Anmerkung) | **Strg+V**, Umschalt+Einfg |
| Innerhalb einfügen (Text in den Zweig) | Alt+Strg+Umschalt+V |
| Als nächsten Zweig einfügen (Nebenzweig) | Alt+Strg+V |
| Als Anmerkung einfügen | Strg+Umschalt+V |
| **Zweig/Objekt löschen** (mit Unterzweigen) | **Entf** |
| Zweig entfernen, Unterzweige behalten | Strg+Umschalt+Entf |

### Zweigtext
| Aktion | Taste |
|---|---|
| **Bearbeitungsmodus** | **F2** (dann in den Zweig klicken) |
| Bearbeiten, Cursor am Ende | Leertaste |
| Bearbeiten, Cursor am Anfang | Umschalt+Leertaste |
| *im Editiermodus:* Zeilenumbruch | Umschalt+Enter |
| *im Editiermodus:* Zeilenanfang / Textanfang / Textende | Pos1 / Strg+Pos1 / Strg+Ende |
| *im Editiermodus:* Zweig teilen → Nebenzweig / Unterzweig | Alt+Umschalt+↓ / Alt+Umschalt+→ |
| *im Editiermodus:* abbrechen | Esc |
| Zweig an Leerzeichen in mehrere Zweige / Unterzweige teilen | Alt+Strg+Enter / Alt+Strg+Einfg |
| **Suchen** (Weitersuchen Enter, Vorigen Umschalt+Enter) | **Strg+F** |
| Suchtext eingeben | Strg+G |
| Ersetzen | Strg+H |
| Rechtschreibung | F7 |

### Zweige verschieben
| Aktion | Taste |
|---|---|
| **Eine Position nach oben / unten** | **Alt+Strg+↑ / Alt+Strg+↓** |
| An 1. / letzte Position | Alt+Strg+Pos1 / Alt+Strg+Ende |
| Alle Hauptzweigpositionen zurücksetzen | Alt+Strg+Leertaste |
| Map ausgleichen | Alt+Strg+B |

### Formatierung
| Aktion | Taste |
|---|---|
| **Fett** (an/aus) | **Strg+Umschalt+F** |
| **Kursiv** | **Strg+Umschalt+K** |
| Unterstrichen | Strg+Umschalt+U |
| Durchgestrichen | Strg+Umschalt+S |
| Schriftgrad größer / kleiner | Strg+Umschalt+: / Strg+Umschalt+; |
| **Formatierung löschen** | **Strg+Leertaste** |
| Füllfarbe | Strg+Umschalt+C |
| Schriftfarbe / Freihandfarbe | Strg+Umschalt+G |
| Formatieren-Dialog für Objekt | Alt+Enter |

### Hilfe / Windows
| Aktion | Taste |
|---|---|
| Hilfe (Areole: Tastenkürzel-Übersicht) | F1 |
| Menü/Dialog schließen, Vorgang abbrechen | Esc |
| Beenden | Alt+F4 |

### 6.1 Weitere Kürzel aus den Tastaturtabellen (nicht in der Hilfe)
Aus den Accelerator-Tabellen von Programm und deutscher Sprach-DLL, Befehlsname aus Menü- bzw. String-Ressource.

| Aktion | Taste |
|---|---|
| Format übertragen | Strg+Umschalt+Leertaste |
| Link öffnen | Strg+J |
| Link hinzufügen (weiterer Link am Zweig) | Strg+Umschalt+Y |
| Öffnen / Speichern | Strg+F12 / Umschalt+F12 |
| Walk Through / Präsentation abspielen | F8 / Umschalt+F9 |
| Ersten / letzten Zweig auswählen | Strg+Pos1 / Strg+Ende |
| Keine Details (wie Alt+Umschalt+0) | Alt+Umschalt+- |
| Kontextmenü (Windows-Menütaste) | Menü |

Nicht übernommen (nur im Notizen-/Tabelleneditor bzw. ohne Gegenstück): Strg+E/L/R (Zellen ausrichten),
Strg+M / Strg+Umschalt+M (Einzug), Alt+F5 (Tabelle markieren), Alt+F8 / Alt+Umschalt+F11 (Makros), sowie Kürzel ohne
Namen in der Sprach-DLL (Strg+Umschalt+X/Z, Umschalt+F2/F4/F8, F9, Strg+Alt+Umschalt+C/D/R/S/W/X – interne
Werkzeuge). Strg+Enter steht in einer Tabelle zusätzlich als „In aktueller Map suchen“ (nur im Suchfeld).

### 6.2 Abweichungen in Areole
Jede Zeile hier ist eine bewusste Ausnahme von „alle Tastenkürzel der Referenz gelten“ (der Test liest diese Tabelle).

| Taste | Referenz | Areole | Grund |
|---|---|---|---|
| Tab | Nächster Zweig | Unterzweig (Konzept §2); „Nächster Zweig“ in der Palette, Umschalt+Tab = vorheriger Zweig | gewohnte Gliederungs-Bedienung |
| F10 | Tasten-Hinweise (KeyTips) | – | kein Menüband; alle Befehle über die Palette Strg+Umschalt+P |
| Alt | Tasten-Hinweise (KeyTips) | – | wie F10 |
| Strg+F1 | Menüband erweitern/reduzieren | – | kein Menüband |
| Alt+Q | Cloud-Dateien | – | Hersteller-Cloud nicht nachgebaut |
| F5 | Map Part aktualisieren | – | Map-Teile werden als Kopie eingefügt, nicht verknüpft |
| Umschalt+F5 | Alle Map Parts aktualisieren | – | wie F5 |
| Alt+F4 | Beenden | Betriebssystem | schließt das Fenster (mit Rückfrage bei Änderungen) |
| Esc | Abbrechen | Auswahl aufheben / Werkzeug, Ziehen, Editor, Dialog abbrechen | wie die Referenz, aber kein eigener Registry-Befehl in Dialogen |
| Leertaste | Bearbeiten, Cursor am Ende | gleich, aber direkt in der Map-Fläche | gedrückt halten + ziehen verschiebt zusätzlich die Ansicht |
| Umschalt+Leertaste | Bearbeiten, Cursor am Anfang | gleich, direkt in der Map-Fläche | – |

Areole-Ergänzungen auf freien Tasten: Alt+0…4 Fortschritt 0–100 %, Strg+Alt+K Abhaken, Strg+Umschalt+P
Befehlspalette, Strg+Umschalt+E Exportieren, Strg+Alt+N Neu aus Vorlage, Strg+Alt+G Gantt, Strg+Umschalt+M/O
Map-/Gliederungsansicht, Strg+Umschalt+L Filter, Strg+Umschalt+R Verbindung, Strg+B/I/U wie Referenz 24.

> Hinweis zu den englischen Versionen: Dort sind Fett/Kursiv/Unterstrichen **Strg+B / Strg+I / Strg+U** (Strg+Umschalt+…
> ist die deutsche Lokalisierung). Areole sollte **beide** Belegungen akzeptieren, weil viele Nutzer Office-Gewohnheiten
> haben. Die online gepflegte englische Liste ist in Kapitel 9 genannt (Quelle lokal).

---

## 7. Standard-Optik der Default-Map

### 7.1 So sieht die Default-Map aus
![Standard-Map](bilder/ref17_standard_map_vorschau.png)
*`ref17_standard_map_vorschau.png` (Preview aus `Standard-Map.mmat`): helles graues Hauptthema mit dunklem Rand in der Mitte,
vier blau umrandete Hauptzweige (hellblaue Füllung), grün umrandete Unterzweige (hellgrüne Füllung),
abgerundete Winkel-Linien (RoundedElbow), Hauptzweige links und rechts symmetrisch.*

### 7.2 Exakte Werte aus `Library\GER\Styles\Standard.mmas` (= Design von „Standard-Map“)

Farben als `#RRGGBB` (im XML `AARRGGBB`), Längen in **mm** (Einheit der Referenz), Schrift in pt.

| Objekt | Form | Füllung | Linie/Rand | Schrift | Breite/Abstände |
|---|---|---|---|---|---|
| **Hauptthema** | Abgerundetes Rechteck | `#F4F4F4` | `#333333` | **Segoe UI 14**, `#1E1E1E`, zentriert, Satzanfang groß | Breite 80, Ränder L/R 4, O/U 2,5; Kinderabstand 30, Geschwister 7; Wachstum links+rechts, Linie RoundedElbow |
| **Hauptzweig** (Level 0) | Abgerundetes Rechteck | `#EEF4FA` (hellblau) | `#3170AF` (blau) | **Segoe UI 12**, `#0F252D`, linksbündig | Breite 66,8; Ränder L/R 5, O/U 2; Abstand Eltern 2, Geschwister 3,4 |
| **Unterzweig** (Level 1) | Abgerundetes Rechteck | `#EDF6F0` (hellgrün) | `#6EBB89` (grün) | **Segoe UI 10**, `#112B21` | Breite 60,7; Ränder L/R 3, O/U 0,5 |
| **Unterzweig ab Level 2** | **Linie** (nur Unterstrich) | transparent | `#999999` | **Segoe UI 9**, `#141414` | Geschwister 3 |
| **Anmerkung (Callout)** | Abgerundete Sprechblase | `#F4F3EB` | `#C4A224` (senf) | Segoe UI 10, `#332B09` | Breite 61 |
| Callout-Unterzweig | Linie | transparent | `#C4A224` | Segoe UI 9 | |
| **Freie Anmerkung** | Abgerundetes Rechteck | `#F8F8F8` | `#333333` | Segoe UI 12, `#333333` | Breite 90 |
| Freie-Anmerkung-Unterzweige | Linie | `#FFFFFF` | `#748A9F` | Segoe UI 9, `#333333` | |
| Organigramm-Zweig | Abgerundetes Rechteck | `#EEF4FA` | `#3170B3` | Segoe UI 12, zentriert | Breite 50 |
| Organigramm-Unterzweige | Abger. Rechteck → Rechteck → Linie | `#EAF5EE`/`#EDF6F0`/– | `#6EBB89`/`#999999` | 10/10/9 pt, zentriert | Linie Elbow |
| Zeitachsen-Zweig | Abgerundetes Rechteck | `#EEF4FA` | – | Segoe UI 12 | |
| **Verbindung** | Bézier | – | `#C04B00`, **gepunktet (RoundDot)**, 1,5 | – | Start: kein Pfeil, Ende: Pfeil |
| **Umrandung** | **Gekrümmte Linien** | – | durchgezogen, 1 | – | Rand 0 |
| Hintergrund | – | `#FFFFFF` | – | – | – |
| Notizen | – | – | – | **Verdana 10**, schwarz | – |
| Struktur | Auto-Layout an, Organisch aus, Linienbreite Hauptzweige 0,1, Mindesthöhe Hauptzweige 12, Kollaps-Knöpfe sichtbar, nicht gewählte Objekte abblenden | | | | |

Hinweis: In der Referenz wird die Verbindungslinie **in der Linienfarbe des Kindes** gezeichnet; deshalb laufen blaue
Linien zu den Hauptzweigen und grüne zu den Unterzweigen.

### 7.3 Mitgelieferte Map-Designs (20)
![Map-Designs](bilder/ref17_map_designs_galerie.png)
*`ref17_map_designs_galerie.png`: Klassisch, Map – Aquamarin/Blau/Grau/Hellgrün/Hersteller-Design, Motiv – Diagrammpapier/
Seifenblasen/Weltraum, Organigramm – Blau/Hellgrün/Marineblau, Rechts – Aquamarin/Blau/Grau/Kalt/Marineblau/Rot,
Standard – Projector, Standard. Typisch: Farbverlauf-„Glas“-Optik, dunkle Hintergründe bei Blau/Grau/Weltraum, ovales
Hauptthema bei Aquamarin/Seifenblasen.*

Zum Vergleich „Map – Hersteller-Design“ (das klassische Branding des Herstellers): Hauptthema **rot `#C4262E`, Verdana 12 fett, weiß**,
Hauptzweige **dunkelblau `#003591`, Verdana 10 fett, weiß**, Unterzweige ohne Form, Linien Arc/Elbow,
Linienbreite Hauptzweige 0,6. Ältere Versionen (Referenz 15/2016 v1) nutzten **Corbel 14** und blau-glänzende Zweige
(`ref17_mapansicht.png`, `ref17_gantt_ansicht.png`).

### 7.4 Enumerationen aus der Application-XSD (für Parser und Format-UI)

- **SubTopicShape**: None, Line, Rectangle, RoundedRectangle, Hexagon, Octagon, Circle, Oval, Image, Diamond, Capsule, Data, Database, PredefinedProcess, Document
- **CalloutFloatingTopicShape**: None, CalloutLine, RectangleBalloon, RoundedRectangleBalloon, OvalBalloon, ThoughtBubble, Highlight, Image, Rectangle, Hexagon, Octagon, Diamond, Capsule, Data, Database, PredefinedProcess, Document
- **LabelFloatingTopicShape**: None, Rectangle, RoundedRectangle, Oval, Highlight, Image, Hexagon, Octagon, Circle, Line, Diamond, Capsule, Data, Database, PredefinedProcess, Document
- **BoundaryShape**: Lines, Zigzag, Scallops, Waves, CurvedLine, Rectangle, CurvedRectangle, SummaryShearedElbow, SummaryElbow, SummaryArc, SummaryCurve
- **SubTopicsConnectionStyle**: None, Straight, Arc, Curve, Elbow, RoundedElbow, ShearedElbow, Angle
- **SubTopicsConnectionPoint**: Center, Outside, Spread, Inside
- **SubTopicsShape**: Vertical, ConvexEllipse, ConcaveEllipse, ConvexCorner, ConcaveCorner, Inclined, Declined
- **SubTopicsGrowth**: Horizontal, Vertical · **SubTopicsGrowthDirection**: AutomaticHorizontal, Left, Right, LeftAndRight · **SubTopicsVerticalGrowthDirection**: AutomaticVertical, Up, Down, UpAndDown
- **SubTopicsAlignment**: Top, Center, Bottom, Flow, Line · **SubTopicsVerticalAlignment**: Left, Middle, Right, Line
- **StructureGrowthDirection**: Left, Right, LeftAndRight, Automatic
- **LineShape** (Verbindung): Bezier, Straight, Angled, Curved, RightAngle · **ConnectionShape** (Pfeilenden): NoArrow, Arrow, OpenArrow, StealthArrow, DiamondArrow, OvalArrow
- **LineDashStyle**: Solid, RoundDot, SquareDot, Dash, DashDot, LongDash, LongDashDot, LongDashDotDot
- **TopicWidthControl**: FixedWidth, AutoWidth, NoWrap · **TopicTextAndImagePosition**: TextLeftImageRight, TextRightImageLeft, TextTopImageBottom, TextBottomImageTop
- **TaskPriority**: Prio1 … Prio9
- **IconType** (71 Stock-Icons, Bild `ref17_stock_icons_galerie.png`): SmileyHappy, SmileyNeutral, SmileySad, SmileyAngry, SmileyScreaming, Clock, Calendar, Letter, Email, Mailbox, Megaphone, House, Rolodex, Dollar, Euro, FlagRed, FlagBlue, FlagGreen, FlagBlack, FlagOrange, FlagYellow, FlagPurple, TrafficLightsRed, Marker1…Marker7, Resource1, Resource2, PadlockLocked, PadlockUnlocked, ArrowUp, ArrowRight, ArrowLeft, ArrowDown, TwoEndArrow, Phone, Cellphone, Camera, Fax, Stop, ExclamationMark, QuestionMark, ThumbsUp, ThumbsDown, OnHold, Hourglass, Emergency, NoEntry, Bomb, Key, Glasses, JudgeHammer, Rocket, Scales, Redo, Lightbulb, CoffeeCup, TwoFeet, Meeting, Check, Note, Book, MagnifyingGlass, BrokenConnection, Information, Folder, Unknown
- **ImageTileOption** (Hintergrund): Center, StretchFit, NoFlip, FlipX, FlipY, FlipXY, Watermark

Die Icon-Vorlagen liegen als `.ico` in der Bibliothek des Referenzprogramms (`refLibraryPath`), Unterordner `GER\Icons\`
(Dateiname = kebab-case des IconType). **Nicht ins Repo kopieren** (Urheberrecht beim Hersteller) – Areole zeichnet eigene Vektoren mit gleicher
Bedeutung und Farbcodierung.

---

## 8. Export, Import, Drucken, Vorlagen, Map-Designs

### 8.1 Export (Datei → Exportieren bzw. Speichern unter → Dateityp)
| Ziel | Details |
|---|---|
| **Hersteller-Viewer (PDF/SWF)** | interaktive PDF (Flash-basiert, heute tot) – in neueren Versionen „PDF“ und **HTML5 interaktiv** |
| **Als Bild** | BMP, GIF, JPEG, PNG (Farbtiefe, Größe, Auflösung, Transparenz) · EMF, WMF (Vektor) – immer ganze Map, so wie angezeigt |
| **Pack & Go** | ZIP mit Map + verlinkten Maps/Dokumenten (1. Ebene), Kennwort, Kommentar |
| **Kalkulationstabelle (CSV)** | nur sichtbare Zweige; Optionen für Spalten |
| **PowerPoint** | Folien oder ganze Map, Zweige als Aufzählung oder Objekte |
| **Word** | Gliederung mit Nummerierungsschema, Notizen, Bilder, Vorlage, Kopf/Fußzeile |
| **Webseiten** | Vorlagen: Anklickbare Imagemap, Dynamische Gliederung, Eine Seite, Einfache Gliederung, Präsentation, Statische Gliederung |
| **OPML** | Text-Gliederung, Symbole entfallen |
| **Microsoft Project / MPX** | Aufgaben mit Prioritäten |
| **Excel** (Add-In) | Zweige/Eigenschaften nach Excel |
| Einfache Gliederung | Text/HTML (Transformationen) |
| Zwischenablage | Zweige kopieren → als Bitmap oder Text in andere Apps einfügen; Strg+C am Hauptthema = ganze Map |

### 8.2 Import
Word-Dokumente (Gliederung), Microsoft Project, MPX, OPML; Einfügen von Text aus der Zwischenablage erzeugt aus
eingerückten Zeilen Zweig-Hierarchien; Outlook/SharePoint/Datenbank-Linker (für Areole irrelevant).

### 8.3 Drucken
Ganze Map oder ausgewählte Zweige · Folien · **Gliederung** (eigene Druckvorlagen in `Outline Print Templates`) · Notizen
(einzeln/alle) · Gantt-Diagramm. Optionen: Drucker, Bereich, Kopien, **Skalierung über mehrere Seiten**, Seite einrichten
(Ausrichtung, Ränder, Kopf-/Fußzeile, Rahmen), **Seitenansicht** (Strg+F2). Gedruckt wird der angezeigte Zustand
(eingeklappt bleibt eingeklappt, Gefiltertes fehlt); per „Ein-/Ausblenden“ Elemente vor dem Druck verstecken.

### 8.4 Vorlagen und Map-Designs
- **Datei → Neu**: Startseite „Vorlagen“ mit **Leere Vorlagen** (Standard-Map, Radiale Map, Rechts ausgerichtete Map,
  Baum-Map, Organigramm-Map, Zeitachse, Konzept-Map, Flussdiagramm – jeweils auch als „Tablet“-Variante mit größeren
  Zielen), **Meine Vorlagen**, **Lokale Vorlagen** (Management, Meetings und Events, Persönliche Produktivität,
  Problemlösung, Projektmanagement, Strategieplanung, Flussdiagramme, Zeitachsen – 54 Vorlagen, z. B. „Reiseplanung“,
  „Aufgabenliste“, „SWOT-Analyse“), **Online-Vorlagen**. Vorschau mit Beschreibung und „Map erstellen“
  (Bild `ref17_vorlagen_vorschau.png`).
- **Vorlagen-Organizer** (Entwurf): Map-Vorlagen, Map-Designs, Markierungslisten, Web-Vorlagen verwalten.
- **Map-Design** (= Theme, `.mmas`): enthält Format für Hauptthema, Hauptzweige, Unterzweige je Ebene, Organigramm-,
  Anmerkungs-, freie Zweige, Flussdiagramm, Umrandungen, Verbindungen, Hintergrund, Notizschrift, Zweigstile.
  Zuweisen überschreibt **keine** individuell formatierten Zweige (vorher Formatierung löschen). „Design bearbeiten“-Ansicht
  zeigt eine Muster-Map mit allen Objekttypen zum Umformatieren. Speichern als `.mmas`.
- **Map Parts**: Teilbäume als Bibliothekselemente (Ordner Analyse, Brainstorm, Meetings, Projekte, Verschiedenes …).

---

## 9. Neuerungen der Versionen 2018–2024 (Web)

**Beste Online-Quelle:** die offizielle Windows-Hilfe des Herstellers als statisches HTML (ohne JavaScript per curl
abrufbar): für Referenz 22–26 je Seite eine `.html`-Datei mit Inhaltsverzeichnis `navigation.js` (u. a. Seiten zu
Tastenkürzeln, Neuerungen, Create topics, Work with relationships, Floating toolbar), für Referenz 2018–21 `.htm`-Dateien
mit den gleichen Namen wie in der CHM von Referenz 17 (z. B. `keyboard_shortcuts.htm`). Dazu Release Notes (2019.1,
2020 SP1), ein Review zu 2019 und eine Pressemitteilung zu 2018.
Quellen (Online-Hilfe, Release Notes, Videos) stehen lokal in `CLAUDE.local.md` bzw. `docs/local/referenzprogramm_original.md`.

### 9.1 Neuerungen je Version (Windows)

| Version | Wichtigste Neuerungen (relevant für Areole **fett**) |
|---|---|
| **2018** (18) | **Schedule-Ansicht** (Kalenderspalten, Termine per Drag setzen, Bild `schedule_ansicht.png`), Priority-Ansicht (Spalten je Priorität), Conditional Formatting, Hintergrundobjekte (Formen, Swimlanes, Trenner), HTML5-Export + Publish, **SmartFade** (Filter blendet nur ab), Venn/Zwiebel/Swimlane/Matrix-Diagramme |
| **2019** (19) | 40+ neue Themes + **Easy Theme Editor** (flacher, moderner Look), **Icon-Ansicht** (Spalten je Icon, `icon_ansicht_prioritaet_spalten.png`), **Tag-Ansicht = Kanban** (Spalten je Tag, Karten ziehbar, `kanban_ansicht.png`), SmartRules (Regeln ändern Format **und** Daten), Smart Shapes + 12 Objekte, **Match Width**, Import XMind/FreeMind, Map Roll-up; 19.1: F3-Fokus-Tiefe einstellbar |
| **2020** (20) | Co-Editing (Add-on), Snap, Excel Data Mapper, Projektkosten, Gantt in eigenem Fenster, Swimlane per Klick, Topic Container, **verbessertes Drag & Drop**, Bild-Miniaturen, Quick-Add von Icon-/Tag-Gruppen, bessere Beziehungslinien; 20.1: Gruppen blauer, Einzelobjekte grüner Rahmen, **Spaltenzähler** in Tag/Icon/Schedule |
| **21** | **Topic Info Cards** (Info-Karte unter dem Thema, `topic_info_karte_aufgeklappt.jpg`), **Text-Beschleuniger `@` = Ressource, `#` = Tag** beim Tippen, neue Formen (Blockpfeile, Chevrons, Parallelogramme, Trapeze), Line Jumps, Slide Decks, Word-Import/Export neu |
| **22** | natives Co-Editing, System-Status-Overlay (Status-Symbole oben links in der Map, z. B. „gefiltert“), Map Parts per Snap |
| **23** | **Sticky Notes** (gelbe Haftnotizen, grüne Quick-Add-Laschen), Beziehungslinien neu gestaltet, **Highlight Connections** (Beziehungen/Abhängigkeiten eines Themas hervorheben), Flussdiagramm-Text passt sich an, Jira, Feiertags-Import |
| **24** | **Floating Toolbar** beim Linksklick auf ein Thema (`floating_toolbar.png`), **Power-Filter-Seitenbereich** mit Show/Fade/Hide und Häkchenlisten (`power_filter.png`), Autor-Details, Eigenschaften für viele Themen gleichzeitig, Kanban-Tags im Task-Info-Bereich, Countdown |
| **25 / 26** | Planner/To Do, SmartRules „existiert nicht“, aufgefrischtes UI-Theme; 26: SVG als Themenform/Bild/Hintergrund |
| *nicht belegt* | „Smart Fill“ gibt es schon in Referenz 17 (Erweitert-Register); „Snap-Layouts“ als Feature nicht gefunden |

### 9.2 Verhaltens-Unterschiede Referenz 17 ↔ Referenz 2020–2024 (wichtig für „welche Version kopieren?“)

| Thema | Referenz 17 (lokal, Hilfe 2016/17) | Referenz 22–24 (Online-Hilfe) | Empfehlung Areole |
|---|---|---|---|
| Drag-&-Drop-Ziel | Ziel **rot/rosa** umrahmt, rosa Platzhalterbalken (`ref17_thema_umsortieren.png`) | Ziel **doppelt blau** umrahmt, blaue Pille an der Einfügestelle, Geist halbtransparent (`drag_drop_ziel.png`); Hover über Thema → **Menü** „Drop as Subtopic / Sibling Before / After / als Notiz / Link / Beziehung“; **grüne Ausrichtungshilfslinien** (5 px), Raster 10 mm | Prinzip der Referenz 24 in Signalblau; Drop-Menü bei langem Hover übernehmen |
| Verbindungs-Anfasser | rote Endpunkte + **gelbe Rauten** als Bézier-Punkte | **blaue Ankerringe** am Thema + runde blaue Kontrollpunkte an Tangentenlinien (`relationship_anfasser_kontrollpunkt.png`) | Stil der Referenz 24 (sauberer), Verhalten identisch |
| Verbindung erstellen | Werkzeug → 2 Klicks | zusätzlich: Thema auf Thema ziehen → „Insert Relationship“; Kürzel **Strg+Umschalt+R** | beides + Kürzel |
| Formatieren | Mini-Symbolleiste nur bei Rechtsklick | **Floating Toolbar** auch bei Linksklick (abschaltbar) | Areoles „Kontextleiste am Thema“ = Floating Toolbar |
| Fett/Kursiv | dt. Strg+Umschalt+F/K/U | Strg+B/I/U; **Strg+Umschalt+F = Schriftfarbe** (!) | Strg+B/I/U primär; dt. Kürzel der Referenz 17 als Alias **außer** Konflikt Strg+Umschalt+F → Fett (Nutzer der Referenz 17) – in Einstellungen wählbar |
| Default-Optik | Segoe UI, blau/grüne Rahmen, Verläufe optional | flacher, Pillen-Formen, hellblau `~#EAF1F9` + Rand `~#3A7BC8`, dünne blaue Linien mit **hohlem Kreis am Abzweig**; Schrift Referenz 22 Segoe UI 12, Ribbon der Referenz 24 „Source Sans Pro“ | INTSODE-Token statt beider |
| Lange Texte | umbrechen nach bevorzugter Breite | zusätzlich **Kürzen mit „…“ + Hover-Karte** (`thema_text_gekuerzt_karte_hover.png`) | übernehmen (gut fürs Handy) |
| Neue Kürzel | – | **Strg+Umschalt+I** Aufgabeninfo, **F8/Umschalt+F8** Walk-Through, **F9/Umschalt+F9** Folien, Strg+Umschalt+G/U Objekte gruppieren, Umschalt+Ziehen = achsenparallel | übernehmen |
| Ansichten | Map, Gliederung, Verknüpfte Maps, Gantt, Folien | + **Schedule, Icon/Priority, Tag/Kanban** (Ribbon `ribbon_ansicht_ref21.png`), Gantt Pro im eigenen Fenster | Kanban/Schedule als „später“ (passt zu Konzept) |
| Filter | Einblenden/Ausblenden, Power-Filter-Dialog | **Show / Fade / Hide** + Seitenbereich mit Häkchenlisten | Seitenleisten-Filter mit Fade als Default |

### 9.3 Video-Tutorials (YouTube, ohne Kapitelmarken)
Links zu Videos mit Produktnamen im Titel: lokal (siehe oben).
1. Offizielles Einstiegsvideo „Getting Started“ (3:00) – Themen, Unterthemen, freie Themen, Link.
2. Offizielles Kurzvideo „How to create topics and sub-topics“ (1:20) – Tastatur-Techniken.
3. [Tutorial 1: Creating a New Mind Map](https://www.youtube.com/watch?v=Ws83b-eRy8U) (4:09) – erste Map unter Windows.
4. [Tutorial 2: Links and Attachments](https://www.youtube.com/watch?v=AMzylSJ-_qc) (offiziell, 4:22) – Links, Anhänge, Notizen.
5. Offizielles Video zu Flussdiagrammen (Version 2016, 8:58) – Flussdiagramme, Swimlanes, Entscheidungen.
6. [Navigating your Mind Maps](https://www.youtube.com/watch?v=mZoerOqAZ3Q) (Biggerplate, 5:42) – Ein-/Ausklappen, Zoom, Pan.
7. Webinar „Mind Mapping with …“ (2022, 59:34) – kompletter Rundgang.
8. Produktvorstellung Version 21 für Windows (deutsch, 31:54) – Info-Karten, `@`/`#`, Folien.
9. Kurzvorstellung Version 2020 (deutsch, 2:27).
10. Kurz-Tutorial Version 2020 (8 min) und [Gantt & Task Info](https://www.youtube.com/watch?v=4avmDnUMwic).
11. [Relationships](https://www.youtube.com/watch?v=9FUBBMzFZtk) und [Boundaries](https://www.youtube.com/watch?v=_qf4jAHUCAw) (Biggerplate, je ~2 min, Mac – Bedienung wie Windows).
12. Tutorial „Getting Started“ (Biggerplate 2013, alte Oberfläche).

---

## 10. Priorisierte Übernahme-Liste für Areole

### 10.0 Realitätscheck: Was nutzen Görans 50 Packlisten wirklich?
Scan aller `.mmap` in `D:\Allgemein\Packlisten\` (02.11.2026):

| Merkmal | Vorkommen | Dateien |
|---|---|---|
| Zweige | 3 244 | 50/50 |
| **Fortschritt (`TaskPercentage`)** | **2 913** | **50/50** |
| Aufgaben-Elemente (`ap:Task`) | 2 663 | 46 |
| Markierungsliste (IconMarker-Definitionen) | 1 542 | 50 |
| **Eingeklappte Zweige** | 276 | 14 |
| **Priorität** | 250 | 50 |
| Symbole direkt am Zweig (v. a. FlagRed, QuestionMark) | 41 | 10 |
| Tags (TextLabel) | 31 | 1 |
| Freie Anmerkungen | 2 | 2 |
| Bild | 1 | 1 |
| Notizen, Links, Verbindungen, Umrandungen, Anmerkungen, Anhänge, Eigenschaften, Nummerierung | **0** | 0 |

Schrift fast überall **Segoe UI** (661×), selten Verdana. → Der Prüfstein braucht vor allem: Baum, Fortschritt,
Priorität, Ein-/Ausklappen, Flaggen/Fragezeichen – und **verlustfreien Round-Trip für alles andere**.

### 10.1 Kern (MVP – ohne das ist es kein Ersatz für die Referenz)
1. **Datenmodell + `.mmap`-Round-Trip** inkl. Markierungsliste, Design (`StyleGroup`), unbekannter Elemente (siehe CLAUDE.md).
2. **Map-Layout radial (links+rechts, automatisch verteilt)** und **rechts ausgerichtet**; Auto-Layout mit Abständen pro Ebene;
   Linienstil „Abgerundete Winkelform“ als Default, Linienfarbe = Rand des Kindes.
3. **Elemente**: Hauptthema, Hauptzweig, Unterzweig, freie Anmerkung (anzeigen + verschieben), mehrzeiliger Text, Breite.
4. **Einfügen/Bearbeiten per Tastatur** exakt wie die Referenz: Enter, Umschalt+Enter, Einfg/Strg+Enter/Tab, Strg+Umschalt+Einfg,
   F2, Leertaste/Umschalt+Leertaste, Tippen ersetzt, Esc, Entf, Strg+Umschalt+Entf, Alt+Strg+↑/↓, Pfeil-Navigation, Strg+Z/Y.
5. **Schnell-Hinzufügen-„+“ am Auswahlrahmen** (4 Richtungen, am Hauptthema links/rechts) – wichtig für Touch/Handy.
6. **Ein-/Ausklappen** mit Kreis-Knopf auf der Linie, **Zähler** im eingeklappten Zustand, Alt+Umschalt+0…9/./, Strg+D,
   Zustand speichern (`ap:Collapsed`).
7. **Markierungen**: Priorität 1–9, **Fortschritt 0/25/50/75/100 mit Klick-Durchschalten**, Flaggen, Pfeile, Smileys,
   Einzelsymbole (alle 71 Stock-Icons als eigene Vektoren), Toggle-Logik, exklusive Gruppen, Markierungsliste der Datei
   respektieren (Namen wie „Ja/Vielleicht/Risiko“).
8. **Drag & Drop** mit Ziel-Hervorhebung + Einfüge-Strich, Strg = kopieren, Umschalt = frei; Mehrfachauswahl (Strg-Klick,
   Gummiband, Umschalt+Pfeile).
9. **Zoom/Pan/Fit** (Strg+Rad, Strg+0, Strg+F5, Pinch), Fokus (F3), Zweig allein (F4).
10. **Gliederungsansicht** (Baumliste mit Symbol-Spalte, gleiche Tastenkürzel, D&D links/rechts-Hälfte).
11. **Kontextmenü am Zweig/Hintergrund** mit der Struktur der Referenz (siehe 2.6) – auf Mobil als Bottom-Sheet.
12. **Undo/Redo** über alle Operationen (Referenz: 3–100 Stufen).

### 10.2 Wichtig (zweite Welle)
1. Notizen (Rich-Text-Editor, Notiz-Symbol, F11/Strg+T, XHTML-kompatibel).
2. Links (Datei/URL/Zweig), Anhänge anzeigen/öffnen (Round-Trip `bin/`), Bilder am Zweig.
3. Tags/Text-Markierungen inkl. Gruppen, Ressourcen.
4. Aufgabeninfo (Start/Fällig/Dauer/Ressourcen/Meilenstein) mit Kasten unter dem Zweig und Popup-Kalender.
5. **Map-Index** (Markierungen/Elemente) als Seitenleisten-Tab mit Zählern + Klick → Zweig; Legende einfügen.
6. **Filter**: Einblenden/Ausblenden der Auswahl, Schnellfilter am Symbol, **Power-Filter** (Markierungen, Text, Aufgabeninfo),
   Filterindikator, „Filter ignorieren“, Filter in Datei speichern.
7. Verbindungen (Bézier mit 2 Kontrollpunkten, Anschlusspunkte, Beschriftung, Teilverbindung) und Umrandungen
   (gruppierend + Klammer) – zuerst **anzeigen**, dann editieren.
8. Anmerkungen (Callouts) an Zweig/Verbindung/Umrandung.
9. Formatieren (Form, Füllung, Linie, Schrift, Format übertragen, Formatierung löschen) + Map-Designs lesen/anwenden.
10. Baum- und Organigramm-Layout, Zeitachse.
11. Suchen/Ersetzen (Strg+F/H) mit „Alles suchen“ = alles auswählen.
12. Export: PNG/SVG/PDF der Map, Markdown/OPML/Text-Gliederung, CSV; Drucken mit Skalierung; Import OPML/Markdown/Text-Einrückung.
13. Mehrere Maps als Tabs, Tab-Kontextmenü, zuletzt verwendet, Vorlagen („Neu von vorhandener Map“).

### 10.3 Später
Gantt-Ansicht, Schedule/Kanban (Kap. 9), Folien/Walk-Through-Präsentation, Analyseansicht, Brainstorming-Modus,
Zweigeigenschaften/Formeln/Smart Fill, Nummerierung, Zweig aufteilen, Map Parts, Zweigstile-Bereich, verknüpfte Maps,
Flussdiagramm/Konzept-Map/Schwimmbahnen, Fenster teilen, Kommentare/Überarbeitung, Word/PowerPoint-Export,
Rechtschreibprüfung, Erinnerungen.

**Nicht nachbauen** (nur Daten erhalten): Hersteller-Cloud (Dateien, Aufgaben), SharePoint, Outlook-/Excel-/Project-Linker,
Datenbank-Linker, Zapier, Makros, Stiftmodus/Freihand, Viewer-Flash-Export.

## 11. Was Areole besser machen kann

1. **Befehlspalette statt Ribbon-Suche** (Strg+K ist in der Referenz „Link“! → Areole-Palette besser auf **Strg+Umschalt+P** oder
   **Strg+K nur wenn kein Zweig im Editiermodus**; Konflikt bewusst entscheiden, Kürzel der Referenz haben Vorrang).
2. **Kein Farbverlaufs-/Glas-Look**: flache INTSODE-Flächen, klare Hierarchie über Größe/Gewicht statt über Kasten-Farben;
   die Referenz braucht 5 Rahmenfarben für 5 Objekttypen – Areole kann mit Signalblau + Grautönen auskommen.
3. **Touch zuerst**: Die „+“-Rauten der Referenz verschwinden unter 50 % Zoom und sind klein – Areole: größere, kontextabhängige
   Ziele, Long-Press = Kontext-Sheet, Wischen auf Zweig = Fortschritt setzen (Abhak-Modus).
4. **Abhak-Modus/Fortschrittsring**: Die Referenz zeigt Fortschritt nur als Icon am einzelnen Zweig; Areole aggregiert pro Ast
   (Ring) – Daten bleiben `TaskPercentage`.
5. **Drag & Drop-Vorschau ehrlicher**: Die Referenz entscheidet die Ablage „automatisch“ und landet oft falsch (Hilfe gibt das zu) –
   Areole zeigt Ghost-Ast an der Zielposition mit Live-Re-Layout und Snap-Zonen (davor/danach/Kind).
6. **Filter sichtbar machen**: Die Referenz speichert Filter unbemerkt in der Datei („Map ist gefiltert“ links unten leicht übersehen) –
   Areole zeigt eine deutliche Filterleiste mit Chips und „Alle zeigen“.
7. **Undo ohne Lücken**: „Zweig aufteilen“ ist in der Referenz nicht rückgängig zu machen – in Areole alles undo-fähig.
8. **Teilverbindungen und Sprünge** komfortabler: Verbindungen als Navigationspfad (Tab springt zum anderen Ende).
9. **Performance großer Maps**: virtualisiertes Rendering, flüssiger Zoom (die Referenz rendert per GDI, ruckelt bei >2 000 Zweigen).
10. **Vergleichen von Maps** (eigene Idee 4) – gibt es in der Referenz nicht.
11. **Dunkelmodus** aus Token (die Referenz hat nur UI-Farbschemata, die Map bleibt hell oder hat ein festes dunkles Design).
12. **Barrierefreiheit**: Fokusring, Screenreader-Labels („Unterzweig 3 von 5, 50 % fertig“), die Referenz ist hier schwach.
13. **Markdown-/Text-Import** per Einfügen (eingerückte Liste → Ast) besser als die RTF-Heuristik der Referenz.
14. **Sofort speichern + Versionen** statt AutoRecovery-Dialog.

## 12. Bildverzeichnis

Alle Bilder liegen in `docs/referenz/bilder/` und wurden einzeln angesehen. Nur als **interne Referenz** – Urheberrecht
beim Hersteller; nicht in die App übernehmen, nicht veröffentlichen.

### 12.1 Aus der lokalen Installation der Referenz 17 (Präfix `ref17_`, Hilfe-CHM bzw. aus Bibliotheksdateien gerendert)

| Datei | Inhalt |
|---|---|
| ref17_fenster_beschriftet.png | Gesamtfenster Referenz 2016/17 mit Beschriftung (Datei, QAT, Menüband, Aufgabenbereich Map-Index, Tabs, Statusleiste); Default-Hauptthema grau, Segoe UI 14 |
| ref17_mapansicht.png | Map „Projekt-Dashboard“ (Verlaufs-Look, Raster, Umrandung, Verbindung, Prioritäten/Status, 4 Tabs, Statusleiste 90 %) |
| ref17_mehrere_maps_tabs.png | Ansicht „Verknüpfte Maps“ (Tab „M: Projekt-Dashboard*“) |
| ref17_gliederungsansicht.png | Gliederungsansicht mit Spalten Symbole/Zweige/Notizen/Links/Anhänge |
| ref17_gantt_ansicht.png | Map + Gantt unten (Aufgabenliste, Balken, Wochenenden grau, Abhängigkeiten); Aufgabeninfo-Kästen orange |
| ref17_folienansicht.png | Folien-Bereich links, Folie 4 „Budget-Überblick“, „Map anzeigen“ |
| ref17_praesentation.png | Walk-Through-Präsentation mit Steuerleiste unten |
| ref17_zeitachse.png | Zeitachsen-Layout (Monate als Zweige an horizontaler Achse) |
| ref17_flussdiagramm_typen.png | Flussdiagrammformen (Start-Kapsel, Sechseck, Entscheidung mit Ja/Nein, Daten, Dokument) |
| ref17_flussdiagramm_verbinden.png | zwei Flussdiagramm-Zweige orange hervorgehoben beim Verbinden |
| ref17_neues_thema_start.png / ref17_drag_drop.png | Flussdiagramm: grüne Quick-Add-Rauten; Ziehen mit grauer Vorschau |
| ref17_brainstorming.png | Brainstorming-Modus mit Aufgabenbereich (3 Stufen, Ideenkarten) |
| ref17_analyseansicht.png | Analysefenster (2-Achsen-Diagramm) |
| ref17_ribbon_start_neu.png … ref17_ribbon_hilfe.png | Menüband Referenz 17: Start, Einfügen, Aufgabe, Entwurf, Erweitert, Überprüfen, Ansicht, Hilfe |
| ref17_ribbon_start.png, _einfuegen, _entwurf, _ansicht, _ueberpruefen | Vorgänger-Menüband (Referenz 15/2016 v1, Corbel 14) zum Vergleich |
| ref17_schnellzugriff.png | QAT: Neu, Öffnen, Speichern, Schnelldruck, Rückgängig, Wiederholen, Hilfe |
| ref17_datei_neu.png | Backstage Datei → Neu (Neue leere Map, Neu von vorhandener Map, Online-Galerie) |
| ref17_vorlagen_vorschau.png | Vorlagen-Dialog mit Vorschau „Projektstatus“ |
| ref17_thema_schnell_hinzufuegen.png | **Auswahlrahmen mit 4 „+“-Rauten** (blau) |
| ref17_umrandung_schnell_hinzufuegen.png / ref17_anmerkung_schnell_hinzufuegen.png | ausgewählte Umrandung bzw. Anmerkung mit einer „+“-Raute |
| ref17_thema_knoepfe.png | Ribbon-Knöpfe Neuer Zweig / Neuer Unterzweig |
| ref17_thema_breite_aendern.png | Breite am Rahmen ziehen (Doppelpfeil) |
| ref17_thema_ausgewaehlt.png / ref17_zentralthema_start.png / ref17_map_wachstum.png | alter Auswahlrahmen (Referenz 15) mit Griffleiste |
| ref17_einklappen_minus.png, ref17_ausgeklappt.png | „–“-Knopf auf der Linie |
| ref17_eingeklappt_zaehler.png | eingeklappt: Kapsel mit Zahl „2“ |
| ref17_einklappen_animation.png | Endbild der Klapp-Animation |
| ref17_thema_umsortieren.png, ref17_drag_drop_animation.png | **Drag & Drop**: Ziel rot umrahmt, rosa Platzhalter |
| ref17_auswahlrechteck.png | Gummiband-Auswahl |
| ref17_verbindung.jpg, ref17_verbindung_linie.png | Verbindung (gepunktet, orange/rosa) zwischen Zweigen |
| ref17_verbindung_anfasser.png | **Anfasser**: roter Endpunkt, gelbe Raute |
| ref17_verbindung_beschriftung.png | Beschriftungsfeld zwischen gelben Rauten |
| ref17_verbindung_hover.png | Teilverbindung mit Tooltip „Zugehörig: Zweig 2“ |
| ref17_umrandungen_typen.png | gruppierende vs. zusammenfassende Umrandung |
| ref17_thementypen.png | Haupt-, Unter-, Anmerkungs-, freie Zweige farbig |
| ref17_hauptzweig_ziehpunkt.png | Ziehpunkt eines Hauptzweigs |
| ref17_notizen.png | Notiz-Symbol rechts am Zweig |
| ref17_markierungen.jpg | Flagge + Daumen + Tag „XXX: YYY“ |
| ref17_aufgabeninfo_am_thema.jpg / ref17_aufgabeninfo_ziehen.png | Aufgabeninfo-Kasten (Datum, Werktage, Ressource) |
| ref17_minisymbolleiste.png / ref17_minisymbolleiste_thema.png | Mini-Symbolleiste (neu, Segoe UI 12 / alt, Verdana 9) |
| ref17_filterindikator.png | „Map ist gefiltert“ |
| ref17_statusleiste_zoom.jpg | Zoom-Regler 80 % |
| ref17_mini_ansicht.png | Mini-Ansicht mit Sichtrechteck |
| ref17_html5_export_werbung.png | Werbegrafik HTML5-Export (kaum Info) |
| ref17_standard_map_vorschau.png | **Default-Map** (Preview aus `Standard-Map.mmat`) |
| ref17_leere_vorlagen_galerie.png | alle leeren Vorlagen (Baum, Flussdiagramm, Konzept, Organigramm, Radial, Rechts, Standard, Zeitachse) |
| ref17_map_designs_galerie.png | alle 20 Map-Designs |
| ref17_stock_icons_galerie.png | alle 71 Stock-Icons mit Namen |

### 12.2 Aus dem Web (Referenz 2019–2024, Quellen lokal, siehe Abschnitt 9)

| Datei | Inhalt |
|---|---|
| oberflaeche_beschriftet_ref24.png | Fenster der Referenz 24 beschriftet; Default-Hauptthema hellblau mit blauem Rand; Map-Index mit Kanban-Tags |
| map_ansicht_projekt_dashboard.png / map_tabs_statusleiste_zoom.png | klassische Map; Ausschnitt Tabs (`*`, Lösen, ×) + Statusleiste |
| outline_ansicht.png | Gliederung Referenz 24 |
| schedule_ansicht.png | **Schedule-Ansicht** (Wochenspalten, „UNSCHEDULED“) + Map mit Datumskästen, Quick-Add-Rahmen |
| icon_ansicht_prioritaet_spalten.png | Icon-/Priority-Ansicht |
| kanban_ansicht.png | **Tag-Ansicht als Kanban** (To Do/Doing/Done mit Zählern) |
| gantt_ansicht.png | Gantt Pro Referenz 24 |
| zeitleiste_layout.png, organigramm_layout.png, orgchart_layout_abhaengigkeiten.png, concept_map.png | Layouts Zeitleiste, Organigramm, Abhängigkeiten, Concept Map |
| mindmap_projekt_taskinfo_farbig.png | moderne Map mit farbigen Pillen-Ästen und Info-Karten |
| themen_typen_farbig.png | Thementypen Referenz 24 |
| topic_plus_knopf_einfuegen.png | Quick-Add-Rahmen Referenz 24 (Rahmen ~#3D9BFF) |
| boundary_umrandung_quickadd.png / boundary_umrandung_ausgewaehlt.png / callout.png | Umrandung bzw. Callout ausgewählt |
| collapse_knopf_unterthemen_zaehler.png | „–“ und Zähler-Pille „2“ |
| drag_drop_ziel.png | **Drag & Drop Referenz 24**: Ziel doppelt blau, blaue Einfüge-Pille, Geist |
| auswahl_rahmen_gummiband.png | Gummiband Referenz 24 |
| relationship_anfasser_kontrollpunkt.png, relationship_ankerpunkt_ziehen.png, relationship_anfasser_ref22.png, relationship_umformen_animation.gif | Verbindungs-Anfasser Referenz 22/24 (blaue Anker, Kontrollpunkte), Animation |
| floating_toolbar.png / kontextmenue_thema_floating_toolbar.png / mini_toolbar_segoe_ui_ref22.png | Floating Toolbar Referenz 24, Kontextmenü (en), Mini-Toolbar Referenz 22 |
| thema_text_gekuerzt_karte_hover.png | gekürzter Text + Hover-Karte |
| topic_info_karte_aufgeklappt.jpg, map_rollup_taskinfo_detail.jpg, icons_prioritaet_fortschritt_tags.jpg | Info-Karten, Roll-up, Prioritäten/Fortschritt/Tag-Fähnchen |
| power_filter.png | Power-Filter-Seitenbereich Referenz 24 (Show/Fade/Hide) |
| brainstorm_taskbereich.png, sticky_note_quickadd.png | Brainstorm-Bereich; Sticky Note mit grünem Rahmen |
| praesentation_folien.png, walk_through_ansicht.png, linked_maps_ansicht.png, analyse_ansicht_swot.png | Folien, Walk-Through, verknüpfte Maps, Analyse |
| flowchart_typen.png, flowchart_quickadd_ziehen.png, swimlane_smart_shape.png, smart_shapes.jpg | Flussdiagramm, Swimlane, Smart Shapes |
| ribbon_start_ref21.png, ribbon_einfuegen_ref21.png, ribbon_entwurf_ref21_map_themes.png, ribbon_ansicht_ref21.png, ribbon_erweitert_ref21.png, ribbon_ueberpruefen_ref21.png, ribbon_aufgabe_ref24.png, ribbon_format_ref24.png | Menübänder Referenz 21/24 (englisch) – u. a. Layout- und Theme-Galerie, Ansichten Schedule/Icon/Tag |
| notiz_symbol_am_thema.png | Notiz-Symbol Referenz 21 |
