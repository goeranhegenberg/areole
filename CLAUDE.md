# Areole Mindmap — Konzept & Projekt-Memory

> Areole = beim Kaktus das Polster, aus dem Stacheln, Triebe und Blüten wachsen.
> In Areole ist jedes Thema so ein Polster: ein Punkt, aus dem Gedanken austreiben.
> Familie: Kaktingo · Stachel (Whiteboard) · **Areole (Mindmaps)**.

## 1. Inhalt — was und warum

**Ziel:** Eine eigene Mindmap-App, die **`.mmap`-Dateien verlustfrei öffnet und
schreibt** und beim Funktionsumfang an das Referenzprogramm (Version 17) herankommt — ohne Lizenz, auf Windows,
Linux, Android (und Web/macOS/iOS mit gleichem Code).

**Ausgangspunkt (echter Bestand):** `D:\Allgemein\Packlisten\` mit ~50 `.mmap`-Packlisten
(2015–2026). Das ist der Prüfstein: Jede Datei muss öffnen, unverändert speichern
(semantisch identisch) und nach dem Bearbeiten wieder im Referenzprogramm öffnen.
**Welches Programm die Referenz ist (Name, Hersteller, COM, Pfade), steht nur in der lokalen,
nicht versionierten `CLAUDE.local.md`** – im Repo heißt es überall „Referenzprogramm“/„Referenz“.

**Vision:** Das Referenzprogramm ist ein Büro-Werkzeug am Schreibtisch. Areole soll dasselbe können,
aber auch dort funktionieren, wo die Packliste gebraucht wird: am Handy beim Packen.

### Eigene Ideen (bewusst über die Referenz hinaus)
1. **Abhak-Modus („Packen")** — eine Map wird zur Checkliste: Tippen auf ein Thema setzt den
   Fortschrittsmarker des Formats (TaskPercentage 0 → 100). Fortschritt pro Ast als Ring
   am Thema. Bleibt 100 % kompatibel, weil es nur echte Marker des Formats nutzt.
2. **Neue Reise aus alter Reise** — „Als Vorlage für neue Map": kopiert die Map, setzt alle
   Haken zurück, fragt nach Jahr/Name (Dateikonvention `JJJJ_Name.mmap`).
3. **Areole wächst** — neue Themen „treiben" sichtbar aus (kurze Wachstums-Animation aus
   dem Elternpolster), statt einfach aufzupoppen. Dezent, abschaltbar.
4. **Vergleichen** — zwei Maps nebeneinander, Unterschiede markiert (was hatte ich 2024
   dabei, was 2025 nicht?).

### Bewusste Grenzen (Challenge an „alles, was die Referenz hat")
- Hersteller-Cloud/SharePoint/Teams-Koautorenschaft, Add-ins (z. B. PTM-Addin) und
  Office-Automation (Outlook-Sync) **nicht** nachbauen — deren XML-Daten werden aber
  **erhalten** (Round-Trip), nicht gelöscht.
- Gantt/Schedule/Kanban/Dashboards kommen **nach** dem Kern (Map, Outline, Marker, Aufgaben).
- Sync zwischen Geräten löst der Dateiablage-Weg (GoodSync/Drive), nicht Areole.

## 2. Design — App-Rahmen im INTSODE-Stil, Map im Look der Referenz

Das Referenzprogramm wirkt wie Office 2010 (Ribbon, Blau-Grau-Verläufe). Der **App-Rahmen** von Areole
(Leisten, Seitenleiste, Dialoge) wird ruhig und klar im INTSODE-Stil. Die **Map selbst** sieht
standardmäßig aus wie im Referenzprogramm 17 (Nutzerwunsch 2026-11-02): Design „Klassisch (Datei)",
jedes Thema bekommt das Standardformat seiner Ebene aus der `ap:StyleGroup` (gleiche Ebene =
gleiches Aussehen), Segoe UI, abgerundete Winkellinien, 1-px-Ränder (`lib/canvas/classic_paint.dart`).
Die INTSODE-Map-Designs (INTSODE, Tinte, Kaktus) sind nur noch wählbar.

- **Farben (INTSODE):** Signalblau `#009FE3` (Akzent, Auswahl, Fokus), Tinte `#101820`
  (Text), Body `#2E3338`, Muted `#6B7378`, Linie `#E3E7EA`, Fläche `#F1F4F6`,
  Hinweis-Orange `#FF7600` (nur Warnungen/Überfällig), Hellblau-Fläche `#E2F4FD`.
  Dunkelmodus aus denselben Token abgeleitet (Tinte als Fläche, Signalblau bleibt).
- **Schrift:** Inter (gebündelt, `assets/fonts`), Zahlen tabellarisch.
- **Map-Fläche:** wie die Referenz 17 (siehe oben); Dateifarben und am Thema gesetzte Werte
  liegen über dem Ebenen-Standard. Neue Maps bekommen ebenfalls das klassische Design.
- **Bedienung statt Ribbon:** schmale **Befehlsleiste** oben (Datei · Einfügen · Format ·
  Aufgaben · Ansicht · Export), **Kontextleiste** am ausgewählten Zweig (schwebend, erscheint nach
  kurzer Ruhepause, weicht anderen Zweigen aus, abschaltbar unter Ansicht → „Kontextleiste am
  Zweig“; nicht am Handy), **rechte Seitenleiste**
  (Eigenschaften: Notiz, Marker, Aufgabe, Link, Anhänge, Tags, Format) ein-/ausklappbar,
  **Befehlspalette** `Strg+Umschalt+P` für alles (Strg+K ist in der Referenz „Link einfügen“). Alle Tastenkürzel der Referenz gelten
  (Enter = Nebenzweig, Einfg/Tab = Unterzweig, F2 = bearbeiten, Strg+Umschalt+Einfg = übergeordneter Zweig, Strg+Umschalt+Enter = Anmerkung/Callout; Fett/Kursiv/Unterstrichen = Strg+B/I/U wie Referenz 24, zusätzlich Strg+Umschalt+F/K/U wie die deutsche Referenz 17 …) – bewusste Ausnahmen nur laut
  `docs/referenz/referenzprogramm.md` §6.2, geprüft von `test/input/shortcuts_reference_test.dart`
  (liest alle Tabellen von §6 gegen die Registry). Vollständige Referenz: `docs/referenz/referenzprogramm.md`.
- **Mobil:** gleiche Map, Befehlsleiste wird zur unteren Leiste, Seitenleiste zum Bottom-Sheet.

## 3. Aufbau — Architektur

```
lib/
  model/      reines Dart: MindMap, Topic, Marker, Task, Relationship, Boundary … (keine Flutter-Imports)
  format/     codec/ (MapFormat, Registry, Erkennung, Verlustliste), areole/ (eigenes Format),
              mmap/ (ZIP+XML, verlustfrei), opml/, markdown/, text/, Plätze xmind/ … (§9)
  layout/     Layout-Engine: Map (radial L/R), rechts, links, Baum, Organigramm, Zeitleiste;
              „frei" = Flussdiagramm/Konzept-Map der Referenz (freie Anmerkungen mit Offset, siehe §5 Gestaltung)
  canvas/     Zeichnen + Interaktion (Pan/Zoom, Auswahl, Drag&Drop, Inline-Editor)
  document/   Dokument-Controller: Befehle, Undo/Redo, Auswahl, Dirty, Speichern, Lock
  design/     INTSODE-Theme, Token, Icons (Stock-Icons des Formats als eigene Vektoren)
  features/   Shell, Seitenleiste, Outline-Ansicht, Filter, Suche, Export, Abhak-Modus …
  main.dart
```

### Verlustfreiheit (wichtigste Architekturregel)
- `.mmap` = ZIP: `Document.xml`, `Preview.png`, `xsd/*.xsd`, optional `bin/<GUID>.bin` (Bilder/Anhänge).
- Jedes Modell-Objekt hält ein opakes `source` (das ursprüngliche `XmlElement`).
  Der Writer **klont** die Quelle und **patcht nur bekannte Felder**; alles Unbekannte
  (`cor:Custom`, Add-in-Daten, Stile, Druckoptionen …) bleibt byte-nah erhalten.
- ZIP Byte für Byte (`mmap_zip.dart`, eigener Leser/Schreiber): unveränderte Einträge
  werden roh übernommen (lokaler Kopf, Daten, Inhaltsverzeichnis), geänderte mit den
  Kopffeldern des Originals neu komprimiert. **Der lokale Kopf von `Document.xml` trägt ein
  Zusatzfeld `MJHI`** (1068 Byte: Kennung, Anzahl, je Namensraum 265 Byte = Länge, URI auf
  255 Byte, Versionen; Referenz 17.1: Delta/Core 1.0.0.17, Primitive 4.0.0.17, Internal 0).
  Fehlt es, lehnt die Referenz manche Dateien ab („Unable to create document", nachgewiesen
  an einer echten Datei) bzw. liest Standardwerte anders. Neue Maps bekommen es
  (`documentHeaderInfo()`), Dateien ohne Feld bleiben ohne. ZIP64/verschlüsselt → Standard-Leser.
- Unbekannte ZIP-Einträge werden unverändert übernommen. `Preview.png` wird beim Speichern
  neu gerendert.
- Neue Themen bekommen formatkonforme Elemente (`OId` = Base64-GUID, `Dirty`, `Gen`).
- Speichern atomar (temp + rename) und vorher Sicherung
  `<appdata>/backups/<name>.<zeit>.<ordner>.mmap` (`<ordner>` = FNV-Kennung des Ordners,
  höchstens 20 je Datei). Wurde die Datei seit dem Öffnen außerhalb geändert, fragt Strg+S
  „Überschreiben · Als Kopie speichern (`Name (Kopie).mmap`) · Abbrechen"
  (`MapFileHooks.onResolveSaveConflict`, `MapFileService.changedSinceOpen`).
- Verbindungen: Endpunkte dürfen alles mit OId sein (Zweig, Umrandung, Zusammenfassung,
  Beschriftung einer Verbindung, Zweig in unbekanntem Container). Nur Verbindungen zu Objekten,
  die es in der Ausgabe nicht mehr gibt, fallen weg (mehrstufig). Unbekannte Kinder von
  `ap:Relationships`/`ap:OneTopic` bleiben.
- `LastModificator`: gelesene Dateien behalten den eingetragenen Namen (die Referenz schreibt den
  Anzeigenamen, z. B. „Göran Hegenberg", nicht den Anmeldenamen). Neue Maps: Autor des
  Ursprungsformats, sonst Anmeldename.
- `Preview.png` beim Speichern mit den echten Bildern der Zweige (`renderPreviewPng`).
- Lock des Referenzprogramms `~$<datei>.~$lock` (XML, `LockOwner UserName`) wird erkannt → Hinweis
  „in einem anderen Programm geöffnet?" (alte, verwaiste Locks existieren — nur warnen, nie blockieren).
  Areole schreibt beim Öffnen einen eigenen Lock im selben Format.

### lib/format — Datei-Schicht
- **Einstieg UI:** alle Formate über die Registry (§9, `MapFormats.instance`); für .mmap
  zusätzlich `MmapFile.open(path)` → `.map`, `.lockInfo`/`.lockedByOther`,
  `.save(map, previewPng:)`, `.saveAs(...)`, `.changedOnDisk()`, `.close()`;
  `MmapFile.create(path, map)` für neue Dateien. Neue Map: `MmapTemplate.newMap()`.
  Konvertieren: `importFile`/`exportFile`/`readMapBytes` in `formats.dart` (Format am Inhalt).
  Bilder/Anhänge nur über den Medienspeicher: `map.ensureMedia().add(bytes)` bzw.
  `ContentStore.addBin` → `binId` ins Modell, lesen mit `map.media?.read(id)` (§9).
  IDs neuer Themen/Beziehungen immer mit `newMmapId()` erzeugen (sonst vergibt der Writer
  bei jedem Speichern neue OIds). Nach `save` übernimmt das Modell die geschriebenen Quellen.
- **Writer-Prinzip:** Quelle kopieren, Felder per Vergleich *Modell ↔ aus der Quelle gelesen*
  patchen (`mmap_reader` liefert dafür `readTopicFields`). Unverändert ⇒ XML bleibt gleich.
  Neue Elemente immer per `insertOrdered` in XSD-Sequenz-Reihenfolge (`mmap_xml.dart`).
  `cor:Custom`-Zusatzdaten nur über die Helfer dort (`corCustom`, `customAttr`, `setCustomAttr`,
  `newCorCustom`, `nextCustomIndex`).
- **Format-Kennungen nur zentral** (Open Source, keine Herstellernamen im Repo): Namensräume
  (`apNs`, `corNs`, `lockNs`, `numberingUri` …), URN-Präfix `kUrn` (`'${kUrn}FlagRed'`), XSD-Namen
  (`xsdApplicationFile` …), Bibliothekspfad `refLibraryPath`, MIME-Typ, Autor-Filter stehen nur in
  `lib/format/mmap/format_ids.dart` (aus Teilen zusammengesetzt, `mmap_xml.dart` exportiert sie);
  PowerShell-Gegenstück `tool/lib/ref_ids.ps1` (`$RefProgId`, `Get-RefProcess`, `$RefNsAp`,
  `$RefUrn`, `Expand-RefIds` für C#-Quelltext), Android `manifestPlaceholders["mmapMimeType"]`
  in `android/app/build.gradle.kts`. Byte für Byte gleich wie vorher (SHA-256-Test). Wächter
  `test/branding/no_vendor_names_test.dart` prüft alle Dateien aus `git ls-files` (ohne
  Binärdateien) und alle Dateinamen; im Text heißt das Programm „Referenzprogramm“/„Referenz“,
  das Design „klassisch“ (`isClassic`, `classicDesignFor`, Kennung `'classic'`).
- **Format-Eigenheiten (aus Fixtures + 154 Vorlagen der Referenz gelernt):**
  - ZIP-Eintragskommentare (`mmarch://Preview.png`, Namespace-URI bei `xsd/*`) und
    Archiv-Kommentar = Version der Referenz (`17.2.208`); DOS-Zeiten in UTC. Verzeichniseinträge `xsd/`, `bin/`.
  - Zahlen mit Punkt am Ende (`30.`), Farben ARGB-Hex (`ffedf6f0`), Datum ohne Zone.
  - Icons am Thema: `ap:IconsGroup/ap:Icons/ap:Icon xsi:type="ap:StockIcon" IconType=…`
    (`ap:IconMarkers` im `MarkersSetGroup` sind nur die Legende). IconType ist ein XSD-Enum
    (`stock_icons.dart`), andere URNs macht der Writer nicht.
  - `FloatingTopics` am Zentralthema = freie Themen, an anderen Themen = Callouts;
    Beziehungs-Beschriftung = `FloatingTopics` in `ap:Relationship`.
  - Layout steht nicht als Feld drin, sondern in `ap:SubTopicsShape`
    (Growth Vertical = Organigramm, Alignment Bottom = Baum, Line = Zeitleiste).
  - Notizen: `NotesGroup/NotesXhtmlData` mit `<html xmlns="http://www.w3.org/1999/xhtml">`,
    `PreviewPlainText` trennt Zeilen mit wörtlichem `<br>`.
  - `Statistics` zählt bei Map-Parts anders → Writer korrigiert nur um die Differenz.
  - `.mmat` (Root `ap:MapTemplate`) und `.mmmp` (`ap:MapPart`) liest der Reader auch.
  - Fast alle Packlisten-Themen tragen `ap:Task TaskPercentage="0"` (Abhak-Modus passt).
  - Lock `~$<datei>.mmap.~$lock`: UTF-8-XML, CRLF nach Deklaration, Datei versteckt.
  - **`Preview.png` muss ein echtes PNG ≥ 16×16 px sein** (die Referenz nutzt ≤ 320×220, Palette) -
    bei 1×1 px hängt das Referenzprogramm beim Öffnen. Der Writer wirft sonst `ArgumentError`.
- **Referenz-Abnahme:** `tool/ref_check.ps1` (unsichtbar per COM
  `$RefProgId` aus `tool/lib/ref_ids.ps1`, `AllDocuments.Open(path, '', $false)`, XSD-Validierung per .NET).
  Nur starten, wenn das Referenzprogramm nicht offen ist (Skript prüft das). COM-Eigenheiten:
  jeder Aufruf kostet ~50 ms → `Document.Xml` (ganzes Modell in einem Aufruf) bevorzugen;
  `Topic.CalloutTopics` wirft „Feature not implemented" (→ `UnfilteredCalloutTopics`);
  PowerShell kann `__ComObject` nicht an typisierte Interop-Parameter geben (in C# casten);
  Pfade für `Documents.Open` als `[string]` übergeben (ein `Join-Path`-PSObject geht als
  IDispatch raus → das Referenzprogramm hängt). Ergebnis 2026-11-02: 53/53 Dateien (alle Packlisten
  nach Round-Trip, bearbeitete Packliste, neue Map mit allen Feldern, Map ohne Vorlage)
  öffnen in Referenz 17.1.178, Themen/Texte/Icons/Haken/Tags/Notizen/Links/Bilder/
  Anhänge/Callouts/Beziehungen/Umrandungen stimmen; 0 XSD-Fehler.
  - **Formeln** (aus 6 Vorlagen/Map-Teilen der Referenz 17 gelernt, per COM bestätigt):
    `ap:TopicFormulas/ap:Formula FormulaText="[Ziel]=SUM(Children[Wert])" FormulaVersion="2"`
    am Zweig (XSD-Platz nach `HyperlinkGroup`/`Formulas`); die Ziel-Eigenschaft trägt
    `IsFormulaTarget="true" ReadOnly="true"` und den zuletzt berechneten `Number`. Schlüsselwörter
    in der Datei englisch (SUM/AVERAGE/COUNT/MIN/MAX; Self, Parent, Branch, Children,
    Descendants, Siblings, Ancestors, CentralTopic, MapTopics, Callouts, Floating), Punkt als
    Dezimaltrenner. Das Referenzprogramm rechnet beim Öffnen neu (veraltete Summe wird korrigiert).
  - **Map-Teil** `.mmmp`: Wurzel `ap:MapPart` mit nur `OneTopic`, `Relationships`,
    `DocumentGroup` (XSD; StyleGroup/MarkersSetGroup sind dort ungültig).
  - **Ansichtsdaten** (`mmap_views.dart`, Modell `MindMap.views` = `MapViews` in
    `model/map_views.dart`; per COM aus Referenz 17.1 gewonnen, Fixtures
    `test/fixtures/ansichten_ref17/*_ref17.mmap` hat die Referenz selbst geschrieben):
    Ein-/Ausblenden = `ap:DocumentGroup/ap:VisibilityStyle` (weicht ein Wert ab, schreibt die
    Referenz **alle 24 Attribute**, sonst kein Element; Zuordnung `visibilityAttributes`, z. B.
    Tags = `HideTextLabelMarkers`, Folien-Symbole = `HideSheetIcons`, Beschriftungen =
    `HideBookmarkIcons`, freie Anmerkungen = `HideLabelFloatingTopics`; `ShowMiniView` bleibt nur
    erhalten). Gespeicherte Abfragen = `ap:Map/ap:FiltersGroup/ap:NamedTopicFilterGroup`
    (`UniqueIndex` = `ap:Id Guid`, `GroupName`, `MarkerCriteriaGroup`, `TaskCriteriaGroup` mit
    `TaskTimeCriteria` (`StartDateCriteria=…ThisWeek`, `Duration`+`DurationUnit`+
    `DurationComparisonCriteria`, `PastDueCriteria` …), `MatchCriteria TopicPropertyCriteria` =
    Bitmaske Links 1, Notizen 2, Anhänge 4, Lesezeichen 8, Beschriftungen 16, Erinnerungen 32).
    „Filter ignorieren" = `ap:FilterSettings IgnoreFilters` als letztes Kind des Zweigs.
    Folien = `ap:NamedViewGroup/ap:NamedView` (**erster Eintrag = unsichtbare Grundansicht**,
    dann die Folien in Reihenfolge; `ViewName`, `ViewIndex`, `PrintBoxOffsetX/Y/Scale`) + je Folie
    `ap:MapViewGroup ViewIndex=n` mit `VisibleRoot/ObjectReference OIdRef` (fehlt = Hauptthema);
    gelöschte Folien nehmen ihre `MapViewGroup` und die `TopicViewGroup ViewIndex=n` der Zweige
    mit. Analyseansichten (Add-in der Referenz) = `cor:Custom` am Hauptthema
    (`analyticViewDataUri<i>`: `analyticsname/type/settings/x/y/area/icon/level`, Ende
    `@@notfound@@`), am Zweig (`analyticTopicDataUri<i>`: `analyticscoord="x;y"` 0…100,
    `analyticsstatus` inuse/used/notused) und `analyticUri tabindex` an `ap:Map`; Kennungen in
    `format_ids.dart`. Die Teilung des Fensters speichert die Referenz praktisch nicht
    (Sitzungszustand). `Statistics NumberOfWords` zählt der Writer bei geänderten Texten neu
    (Wörter = Leerraum-getrennte Teile aller Zweigtexte, wie die Referenz).
    Referenz-Runde 2026-11-19 (`areole_runde_ref17.mmap`): Areole-Datei mit allen Ansichtsdaten in
    Referenz 17.1 per COM geöffnet (Folien, Ansichtsfilter 265, Analyse korrekt gelesen), gespeichert,
    0 XSD-Fehler, alles erhalten; die Referenz ergänzt nur eine `MapViewGroup` für die Grundansicht.
  - **Eingabe-Elemente** (per COM erzeugte Vergleichsdatei, `lib/format/mmap/mmap_input.dart`):
    mehrere Links = erster in `ap:Hyperlink`, weitere in `ap:HyperlinkGroup/ap:IndexedHyperlink`
    (`Index` ab 0, `HyperlinkId`, sonst wie `ap:Hyperlink`); Beschriftung (Label) =
    `ap:Bookmark Name` (NCName, Leerzeichen/Ziffern/Sonderzeichen → `_`) (Kommentare: siehe
    „Zusammenfassungen, Kommentare …“). **Erinnerungen** speichert die
    Referenz nicht in der Datei (Erinnerungsdienst des Rechners, Schlüssel Map-GUID + OId);
    Areole schreibt sie als `cor:Custom Uri="http://schemas.intsode.com/Areole/Reminder/2026"`
    (`cst0:Subject/DueDate/Reminder/Recurrence/SnoozeTime/Dismissed`), die Referenz führt sie mit
    (COM-Runde `tool/ref_check_eingabe.ps1`).

### Tests
- `test/fixtures/packlisten/` = Kopien der echten Packlisten (Originale nie anfassen!) –
  **privat, gitignored, nur lokal**. Tests, die sie brauchen, haben `skip: packlistenSkip`
  (`test/format/format_test_utils.dart`; `testWidgets`: `skip: packlistenSkip != null`), in
  einem frischen Klon werden sie übersprungen. Lade-Code in `main()` nur über `late final`.
- `test/fixtures/beispiele/*.mmap` = erzeugte Beispiel-Maps mit erfundenen Inhalten (im Repo):
  Feldtest, Sommerfest, Radtour-Packliste, Projektplan, Sonderfälle (`beispiel_maps.dart`,
  neu schreiben mit `flutter test test/format/beispiel_maps_test.dart
  --dart-define=BEISPIELE_SCHREIBEN=true`). Nie echte Daten ins Repo.
- `test/fixtures/referenz17/*.mmap` = per COM in Referenz 17 erzeugte Map mit fast allen
  Funktionen (erfundene Inhalte, im Repo): `synthetisch` (Umrandung mit Zusammenfassung,
  Verbindungen dorthin, Add-in-Daten, Tabelle, Formel …), `synthetisch_zusaetze` (Anmerkung,
  freies Thema, Beschriftung, Verbindung zur Beschriftung; von der Referenz gespeichert),
  `synthetisch_unbekannt` (Elemente neuerer Versionen – öffnet Referenz 17 nicht). Tests:
  `test/format/mmap_verlust_test.dart` (ZIP Byte für Byte, Zusatzfeld, Verbindungen,
  Unbekanntes), `test/features/files/save_conflict_test.dart`.
- Verlust-Prüfung 2026-11-19 (alle 298 .mmap/.mmat/.mmmp auf C:/D:/P:, Referenz per COM):
  Rundlauf ohne Änderung inhaltlich identisch, ZIP-Köpfe identisch, 2. Speichern stabil;
  168 Paare in der Referenz geöffnet = gleiches Modell. Prüfwerkzeuge (Python/PowerShell, nur
  lokal) beschreibt `docs/abnahme_2026-11-02.md` (Nachtrag).
- Round-Trip-Test: alle Fixtures lesen → schreiben → wieder lesen → Modell gleich **und**
  XML kanonisch gleich (bis auf bewusst geänderte Felder).
- Golden/Screenshot-Tests für Layout und Rendering; Widget-Tests für Bedienung.
- Vor „fertig": `flutter analyze` + `flutter test` grün, Screenshots angesehen.

## 4. Stand

- 2026-11-02: Projekt angelegt (Flutter 3.47.2), Konzept, Fixtures. Aufbau in Wellen mit
  parallelen Agenten (siehe `docs/plan.md`).
- 2026-11-02: Datei-Schicht `lib/format` (mmap lesen/schreiben verlustfrei, MmapFile,
  OPML/Markdown/Text) inkl. Round-Trip aller Packlisten und Referenz-Abnahme.
- 2026-11-02 (Welle 0, `feat/canvas`): Oberflächen-Fundament – Design-System, Layout-Engine,
  Map-Fläche, Dokument-Controller, Shell. Datei-I/O hängt noch an `MapFileHooks` (Format-Schicht).
- 2026-11-02 (Welle 1, `feat/struktur`): Struktur & Format – Verbindungen (Werkzeug, Anfasser,
  Formen, Pfeile, Beschriftung), Umrandungen (11 Formen), Anmerkungen/freie Anmerkungen
  verschieben, Hauptzweige frei positionieren, Register „Format", Pinsel, Map-Designs,
  Nummerierung (`numberingUri` des Formats), Sortieren. Siehe §5 „Struktur & Format".
- 2026-11-02 (Welle 1, `feat/export`): Export (PNG/SVG/PDF/Word/HTML/Markdown/OPML/Text/CSV) mit
  Vorschau-Dialog, Drucken mit Seitenansicht, Markdown-Import, Vorlagen-Galerie (eigene Areole-
  und Referenz-Vorlagen), Neue Reise aus alter Reise, Map-Vergleich.
- 2026-11-02 (Welle 1, `feat/inhalte`): Inhalte am Zweig – Notiz (Rich-Text, Notizenfenster
  Strg+T), Link-Dialog (Strg+K), Anhänge, Bild (Anfasser, Lage), Tags, Eigenschaften,
  Zeichenformat pro Wort. Referenz-Abnahme per COM: `tool/ref_check_inhalte.ps1`.
- 2026-11-02 (Welle 1, `feat/ansichten`): Gliederung, Filter (als `ap:Visibility` gespeichert),
  Suchen & Ersetzen, Fokus/Drill-down, Präsentation, Rechtschreibung (Windows-API). Siehe §5
  „Ansichten".
- 2026-11-02 (Welle 2, `feat/mobil`): Android (App-ID `com.intsode.areole`, SAF-Dateien,
  „Öffnen mit"/Teilen, Release-Signatur) und mobile Bedienung (Langdruck-Menü, Tastatur,
  Zurück-Taste, Querformat, Packlisten starten als Checkliste). Siehe §7 „Android".
- 2026-11-02 (Welle 2, `feat/planung`): Planungsansichten Gantt (Map oben/Gantt unten),
  Zeitplan, Kanban, Aufgabenliste mit Ressourcen-Auslastung; Aufgaben-Abhängigkeiten
  verlustfrei wie die Referenz 17. Siehe §5 „Planung".
- 2026-11-02 (Welle 2, `feat/extras`): Extras der Referenz – Map-Berechnungen (Formeln/AutoCalc
  im .mmap-Format, Eigenschaften-Tabelle am Zweig), Brainstorming-Modus, Map-Teile-
  Bibliothek (.mmmp), Index- und Verknüpfte-Maps-Ansicht, lange Texte kürzen + Hover-Karte,
  Zweig-Vorschläge aus früheren Maps. Siehe §5 „Extras der Referenz".
- 2026-11-02 (`feat/abnahme`): adversariale Abnahme der ganzen App – 50 Packlisten in der
  Shell, Bedien-Durchläufe, Referenz-Gesamtabnahme (alle Funktionen, 49/49 Werte, beide
  Richtungen). 12 Befunde behoben (u. a. Datenverlust beim Speichern, Termine in der Referenz,
  Einpassen mit schwebenden Leisten, Seitenleiste, Dateischriften), offen siehe
  `docs/abnahme_2026-11-02.md`.
- 2026-11-04 (`feat/optik`): Map-Darstellung wie die Referenz 17 als Standard (StyleGroup je
  Ebene, Formen/Linien/Symbole/Einklapp-Kreis wie die Referenz), Vergleichswerkzeug
  `tool/optik_vergleich.py` + `test/shots/optik_vergleich_test.dart`. Freie Anmerkungen
  hängen wie in der Referenz mit der linken unteren Ecke am Offset.
- 2026-11-04 (`feat/optik`): Export = Fläche – gemeinsamer `MapItemPainter` für Map-Fläche,
  PNG/`Preview.png` und Vektorszene (SVG/PDF/Vorschau) inkl. Tags, Aufgabeninfo, Rich-Text,
  Symbolen, Bildern; PDF bettet die Systemschriften der Zweige ein (Segoe UI); Tags/Aufgabeninfo/
  Umrandung/Verbindungs-Beschriftung im Look der Referenz (Vergleich `build/shots/export_vergleich/`).
- 2026-11-04 (`feat/mapdetails`): Map-Details wie die Referenz 17 – Abhängigkeits-Symbol, Callout-
  Ziehen pixelgenau, frei positionierte Hauptzweige verdrängen Nachbarn, Referenz-Maße per COM.
  Siehe §5 „Map-Details".
- 2026-11-04 (`feat/zoomtext`): Zweige im klassischen Design gezoomt mit der Referenz abgeglichen –
  Laufweite, ungerundete Maße, Symbol-/Textlage, Link/Notiz/Anhang neben der Form, eigene Symbole,
  Aufgabeninfo-Schreibweise, Termin-Hinweise, Platzhalter „Hauptthema“. Siehe §5 „Zweige im
  klassischen Design“.
- 2026-11-04 (`feat/zoomlinien`): Linien zwischen den Zweigen bei 400 % wie die Referenz –
  automatische Verbindungen (Kontrollpunkte ab Endpunkt), Umrandungen mit gerader Außenkante,
  Anmerkung unter dem Zweig, Kapsel eingeklappter Zweige, Strichstärken mit Zoom, freie Anmerkung
  weicht aus, Export-Reihenfolge. Siehe §5 „Linien zwischen den Zweigen".
- 2026-11-04 (`feat/website`): Website https://areole.intsode.com (Projektseite, Web-App unter
  `/app/`, Downloads Windows-ZIP + signierte APK), Web-Datei-Schicht über Bytes
  (`lib/features/web`, `lib/format/browser_files.dart`), Installer aus dem entpackten ZIP.
  Siehe §8 „Website & Web-App".
- 2026-11-04 (`feat/mobilschliff`): Feinschliff am echten Telefon – Sheets/Dialoge über den
  Systemleisten, gruppierte Befehls-Sheets, lesbare Startansicht, Einpassen füllt die Fläche,
  Selawik statt Segoe UI, dichteabhängige Haarlinien. Siehe §7 „Feinschliff am Handy".
- 2026-11-04 (`feat/installer`): Windows-Installer `Areole-Setup-<v>.exe` (Inno Setup 6.7
  portabel, pro Benutzer, übernimmt die Skript-Installation), VC++-Laufzeit app-lokal in Installer
  und ZIP, Website mit Installer als Haupt-Download und ZIP „portabel", `-KeepLiveApp`. Siehe §6.
- 2026-11-04 (`feat/playstore`): Google-Play-Vorbereitung – Datenschutzerklärung `/datenschutz/` + `/privacy/`
  (Entwurf), Impressum-Link korrigiert, `deploy_website.ps1 -SiteOnly`, „Über Areole“ mit Lizenzen, Monochrom-Icon,
  Sicherungsregeln, Version 1.0.1+2, AAB, Store-Unterlagen `docs/store/`. Siehe §7 „Google Play".
- 2026-11-04 (`feat/formatbasis`): Grundpaket für fremde Dateiformate (Schnittstelle `MapFormat`,
  Registry, Erkennung am Inhalt, Verlustliste, Medienspeicher, Test-Bausatz) und eigenes Format
  `.areole` (Spezifikation `docs/format/`). Strg+S ins Originalformat mit Verlust-Dialog, neue Maps
  als .areole, Windows-Zuordnung mit Dateisymbol, Drag & Drop. Siehe §9.
- 2026-11-04 (`feat/neutral`): Open-Source-Vorbereitung – keine Hersteller-/Produktnamen mehr im
  Repo (Kennungen zentral in `format_ids.dart`/`ref_ids.ps1`, Bezeichner/Dateien neutral:
  `classic_paint.dart`, `tool/ref_*.ps1`, `docs/referenz/referenzprogramm.md`), Packlisten aus dem
  Repo (lokal weiter), erzeugte Beispiel-Maps, verschärfter Wächtertest. Konkretes Wissen über das
  Referenzprogramm steht in `CLAUDE.local.md` (nie ins Repo).
- 2026-11-04 (`feat/linux`): Linux/Ubuntu – GTK-Runner mit Einzelinstanz, Titel, Vollbild, Fenstergröße;
  `.deb`, `tar.gz` und Snap (core24, gnome) per Docker auf dem Build-Server, `flutter test` unter Linux,
  Starttest auf frischem Ubuntu mit Screenshots, Snap-Store-Unterlagen `docs/store/snap_store.md`, Linux-Karte
  der Website (`deploy_website.ps1 -LinuxOnly`). Siehe §10 „Linux".

- 2026-11-04 (`feat/ki`): KI & MCP – „Markdown für KI" (Export/Kopieren/Import), eingebauter
  MCP-Server (Streamable HTTP, 127.0.0.1, Token, standardmäßig aus) auf den offenen Maps,
  Konsolenprogramm `areole-mcp.exe` (stdio, Dateien) bzw. `areole.exe --mcp`. Siehe §9 „KI & MCP".
- 2026-11-04 (`feat/fmt-*`): Format-Pakete XMind, FreeMind/Freeplane, Mermaid/PlantUML (+ OPML/Markdown),
  SimpleMind, JSON Canvas. Siehe §11.
- 2026-11-19 (Welle 3, `feat/planung2`): Planung wie Referenz 17 – Map-Kalender (Werktage,
  Arbeitsstunden, Feiertage + deutsche Feiertage je Bundesland, Termine folgen dem Kalender),
  „Aufgabeninfo bis hierhin aufrollen" (berechnet, schreibgeschützt), Ressourcen verwalten
  (Verfügbarkeit, Belastung, Auslastung, überausgelastete Wochen im Gantt), Gantt drucken/
  PDF/PNG/SVG/kopieren, Gantt oben/unten/links/rechts. Siehe §5 „Planung".
- 2026-11-19 (`feat/eingabe`): Eingabe wie die Referenz 17 – Zweig aufteilen, Datum/Uhrzeit,
  Beschriftung, Zweig-Erinnerungen (Meldung, solange die Map offen ist), mehrere Links
  je Zweig, Einfügen-Sonderformen, Notizenfenster per F11, Auswahl-/Map-Verlauf, Füll-/Schriftfarbe,
  Kontextleiste am Zweig, Map-Tabs mit Kontextmenü und Umsortieren; Tastenkürzel mit den
  Tastaturtabellen der Referenz abgeglichen (Kollisionen wie die Referenz). Siehe §5 „Eingabe“.
- 2026-11-04 (`feat/integration`, **Release 1.1.0+3**): Format-Pakete in der App – Nachbardateien
  (Freeplane-Bilder in `<map>_dateien/`, „Speichern unter" kopiert mit), Canvas-Vault, Hinweis-Banner beim
  Öffnen (`MapFormat.openNotes`), Text-Extras-Schalter im Format-Dialog, Android-Zurück fragt vor Verlust,
  Linux-MIME für `.areole` + neue Formate, Website-Formate + Spezifikation `/format/`, Store-Texte,
  `CHANGELOG.md`. Siehe §11 „App-Anbindung".
- 2026-11-19 (`feat/struktur2`): Unsichtbares der Referenz sichtbar – Zusammenfassungen an Klammern
  (lesen, zeichnen, Einfügen → Zusammenfassung, schreiben), Verbindungen zu Umrandungen/Zusammenfassungen/
  Beschriftungen, eigene Symbole (`ico/`, Markierungsliste, „Eigenes Symbol …"), Kommentare (Register
  „Kommentare", Strg+F11), neue Reise aus SAF-Maps per „Speichern unter", Rechtschreibung unter Linux
  (Hunspell) und im Web (Browser). Siehe §5 „Zusammenfassungen, Kommentare, eigene Symbole".
- 2026-11-19 (`feat/office`, Welle 3): Office- und Projekt-Schnittstellen ohne Office – PowerPoint- und
  Excel-Export, Project-XML/MPX lesen und schreiben, Word-Import, Bild als JPEG/BMP/GIF und EMF, Pack & Go,
  HTML-Vorlage „Interaktive Map". Siehe §5 „Office, Project, Pack & Go".
- 2026-11-19 (Welle 3, `feat/gestaltung`): Gestaltung wie die Referenz 17 – berechneter Fortschritt auch
  klassisch + „Aufgabeninfo bis hierhin aufrollen", Smart Fill (bedingte Füllfarbe), Design-Editor je Ebene,
  eigene Map-Designs als `.mmas` (lesen/schreiben/zuweisen, auch die installierten der Referenz), Map-
  Hintergrund (Farbe, Bild, Kacheln, Wasserzeichen), Legende einfügen, freie Bilder, eigene lizenzfreie
  Bilder-Sammlung + Ordner-Browser, Flussdiagramm-Formen, freies Layout (Flussdiagramm/Konzept-Map).
  Siehe §5 „Gestaltung".
- 2026-11-19 (Welle 3, `feat/ansichten2`): Lücken bei Ansicht, Filter, Auswahl wie Referenz 17 –
  Power-Filter mit Aufgabeninfo/weiteren Eigenschaften, gespeicherte Abfragen, „Filter ignorieren",
  Alles suchen, Power-/Spezialauswahl, Ein-/Ausblenden von Elementklassen, Map-Statistik,
  Fenster teilen, Mini-Ansicht, Folienansicht, Analyseansicht. Siehe §5 „Ansichten 2".
- 2026-11-19 (`fix/erledigt_gruen`): Aufgaben-Hervorhebung wie die Referenz 17 – erledigt grün,
  überfällig rosa, gefährdet gelb, abgeleitet beim Zeichnen (eigene Füllfarbe kommt zurück), Schalter
  und Farben im Map-Kalender, neue Maps mit Hervorhebung. Siehe §5 „Zweige im klassischen Design".

## 5. Oberfläche — Architektur der UI-Schichten

Datenfluss: `MapDocument` (Modell + Befehle) → `MapCanvasController` (berechnet bei jeder
`revision` das `MapLayout`) → `MapPainter` (zeichnet) / `MapCanvas` (Bedienung) → Befehle
gehen zurück an `MapDocument`. Die Shell (`Workspace`) hält mehrere `OpenMap`s (Dokument + Fläche).

### `lib/design/`
- `tokens.dart`: Farben (`AreoleColors`), Abstände, Radien, Schatten, Bewegung, `kAreoleFont`.
  Komponenten nutzen nie freie Hex-Werte.
- `areole_theme.dart`: `buildAreoleTheme(Brightness)` + `AreolePalette` (ThemeExtension,
  `context.palette`). Dateifarben im Dunkelmodus: `adaptFill`/`adaptText` (gleicher Farbton,
  dunkle Helligkeit) – Dateifarben haben Vorrang, blenden aber nicht.
- `icons/stock_icons.dart`: eigene Vektor-Icons je Format-URN (`StockIcons.paint`,
  `StockIconView`, `catalog`, `quickKeys` für Strg+1…9). Unbekannte URNs → Initialen-Polster.
  Abgedeckt: alle 24 URNs der Fixtures (Flaggen ×7, Frage, Ausrufezeichen, Daumen, Smileys,
  Richterhammer, Notfall, Dollar, Kalender, Pfeile ×4, Notiz, Handy).
- `icons/task_markers.dart`: Priorität 1–9 (Polster mit Ziffer, Blau-Rampe), Fortschritt als
  Areolen-Ring (0 % Ring mit Punkt, 25/50/75 % Bogen, 100 % grünes Polster mit Haken),
  Indikatoren Notiz/Link/Anhang.
- `brand_mark.dart`: Bildmarke (Polster mit Stacheln). Schrift Inter liegt in `assets/fonts`
  (OFL, `OFL-Inter.txt`).
- `dialog_frame.dart`: `AreoleDialogFrame` (groß/kompakt), `SplitDialogBody`, `isCompact`.
- `areole_menu.dart`: **Kontextmenüs nur über `showAreoleMenu(context, at:, items:)`**
  (`AreoleMenuItem`: Symbol, Text, Kürzel, Trennlinie, `trailing`-Knöpfe, `.custom` für eigenen
  Inhalt) – Desktop-Popup im Areole-Rahmen, am Handy dieselben Einträge als Bottom-Sheet.
- `color_swatches.dart`: alle Farbpaletten (Format-Register, Gestaltung, Kontextmenü-
  Schnellfarben) und `ColorSwatches` (runde Felder, optional „keine Farbe").

### `lib/layout/` (reine Berechnung)
- `LayoutEngine(measurer:, config:).layout(map) → MapLayout` (Rechtecke `TopicBox`,
  `Connector`, `RelationshipGeometry`, `BoundaryGeometry`, `TimelineAxis`, `CalloutPointer`).
- Textmessung nur über `TextMeasurer` (Standard `PainterTextMeasurer`, gecacht). Inhalt pro
  Thema wird mit Signatur gecacht → Relayout von 2 000 Themen ≈ 3–5 ms (Test < 16 ms).
- Anordnungen: Map (Hauptäste im Uhrzeigersinn rechts→links; das Vorzeichen von `offsetX`
  gibt die Seite vor – auch wenn alle auf einer Seite stehen –, Zweige ohne Offset füllen die
  leichtere Seite auf, ganz ohne Offsets Ausgleich nach Teilbaumhöhe **ohne Anmerkungen**),
  rechts, links, Baum rechts/links,
  Organigramm ab/auf (Blatt-Gruppen kompakt als Liste), Zeitleiste (Achse, Themen abwechselnd
  oben/unten). `TopicLayout.inherit` erbt die Anordnung des Elternthemas.
- Einheiten: Offsets im Format sind mm, `LayoutConfig.mmToPx = 96/25.4`. Floating Topics
  und Callouts mit Offset relativ zur Mitte des Zentralthemas bzw. Besitzers. Ohne Offset:
  Floating unter die Map, Callouts an die erste freie Stelle neben dem Thema.
- Form: Unterthemen ohne Füllung = Linien-Form (Text auf Astlinie, Standard der Referenz);
  mit Dateifüllung oder im Organigramm/Zeitleiste = abgerundete Box.
- `navigation.dart`: räumliche Pfeiltasten (zum Eltern/mittleren Kind wie die Referenz).

### `lib/canvas/`
- `MapCanvas` (Widget) + `MapCanvasController` (Layout, `CanvasViewport`, Hover, Drag-Vorschau,
  Rahmen-Auswahl, Austreiben-Animation) + `MapPainter` (CustomPainter, Culling aufs Sichtfenster).
- Bedienung nach `docs/referenz/referenzprogramm.md` §5 (Optik INTSODE):
  Klick/Strg/Umschalt-Auswahl, Rahmen-Auswahl mit Umschalt/Strg-Ziehen, Pan per Ziehen auf
  leerer Fläche **oder am Hauptthema**, Mitteltaste, Leertaste halten, Zwei-Finger;
  Strg+Mausrad/Pinch-Zoom; Doppelklick = bearbeiten (auf leerer Fläche = freie Anmerkung).
- **„+"-Knöpfe am Auswahlrahmen** (`quick_add.dart`, ab 50 % Zoom, nur bei Einzelauswahl):
  davor/danach in Stapelrichtung der Geschwister, außen = Unterzweig (hinter dem
  Einklapp-Knopf), innen = übergeordneter Zweig; am Hauptthema links/rechts = Hauptzweig.
- **Einklapp-Knopf** immer sichtbar (dezent „−" auf der Linie, kräftiger bei Hover/Auswahl),
  eingeklappt = Kapsel „+n" mit Zahl der direkten Unterzweige; Umschalt+Klick = ganzer
  Zweigbaum. Am Hauptthema kein Knopf.
- **Klick auf ein Marker-Symbol** schaltet in der Gruppe weiter (`MapDocument.cycleMarker`):
  Fortschritt 0→25→…→100→0, Priorität 1→…→9→1, Flaggen/Pfeile/Smileys der Reihe nach.
- **Drag & Drop:** Rand → davor/danach (Einfügebalken), Mitte → Unterzweig (gestrichelter
  Zielrahmen + Linie zum Zeiger), frei → freie Anmerkung; beim Loslassen Strg = kopieren,
  Umschalt = als freie Anmerkung lösen; Esc bricht ab. Touch: Langdruck + Ziehen.
- Tippen ersetzt den Text, F2 = alles markiert, Leertaste (kurz) = Cursor ans Ende,
  Umschalt+Leertaste = an den Anfang. Inline-Editor sitzt exakt über dem Thementext; Tippen
  geht live ins Modell (Zweig wächst mit), Undo-Schritt erst beim Übernehmen. Enter übernimmt,
  Umschalt/Strg+Enter = Zeilenumbruch, Esc verwirft, Tab = übernehmen + Unterzweig.
- Bilder: `MapCanvas.imageResolver` (liefert `ui.Image` je Thema, z. B. aus `bin/<id>.bin`);
  ohne Resolver Platzhalter.

### `lib/document/`
- `MapDocument` (ChangeNotifier): Map, Pfad, Titel, Auswahl (`primaryId` = Fokus), Dirty,
  `revision`, Undo/Redo per Snapshot (`MindMap.deepCopy`, max. 200; `Topic.shallowCopy`/
  `MindMap.shallowCopy` sind die einzige Feldliste, auf der `deepCopy` und die Ansichts-Projektion
  aufbauen – neue Felder dort eintragen), abgeleitete Werte über `MapDocument.derivations`
  (Normalisierer beim Öffnen und nach jeder Änderung im selben Undo-Schritt, z. B.
  `updateTaskRollups`), alle Befehle (Einfügen,
  Löschen, Verschieben, Ein-/Ausklappen, Ebenen, Marker, Layout, Umrandung, Beziehung,
  Zwischenablage als Tab-Gliederung + intern mit allen Eigenschaften).
  Dirty zählt echte Änderungen: `save()` merkt sich den Stand beim Start, was währenddessen
  dazukommt, bleibt ungespeichert. **Editoren außerhalb der Fläche** (Notiz mit 700 ms
  Verzögerung, Felder der Seitenleiste) melden sich mit `addPendingEditor(flush)` an;
  `flushPendingEdits()` läuft vor Speichern, Schließen und Beenden (sonst ging eine eben
  getippte Notiz bei Strg+S/Strg+W verloren).
  Index (`findById`, `parentOf`, `calloutOwnerOf`) wird nach jeder Änderung neu gebaut;
  `calloutOwnerOf` sucht nur bei Themen, die der Index nicht kennt (mitten in `mutate`), die Map ab.
- `revision_memo.dart`: `RevisionMemo<T>` merkt einen abgeleiteten Wert bis zur nächsten Änderung
  (Revision + Map-Objekt, Undo tauscht die Map; optionaler Zusatzschlüssel wie der Kalender) –
  für alles, was Neuaufbauten je Bild abfragen (Filterzahlen, Gantt-Überlastung).
- `map_file_hooks.dart`: **Anschluss für `lib/format`** – `MapFileHooks.onOpenRequested` /
  `onSaveRequested` beim Start setzen; ohne Hook meldet die Shell das verständlich.
- `sample_maps.dart`: Beispiel „Winter Schweden" (alle Elementtypen) + `generated(n)`.

### `lib/features/shell/` — erweitern ohne Umbau
- **Befehle:** `workspace.commands.register(AreoleCommand(id:, label:, menu:, shortcuts:,
  isEnabled:, isChecked:, group:, order:, inContextMenu:, run:))`. Für `isEnabled` die Getter von
  `CommandContext` nutzen: `hasDoc`, `hasSelection`, `hasPrimary`, `hasNonRootSelection`,
  `hasNonRootPrimary` (z. B. `isEnabled: (c) => c.hasSelection`). Menüleiste, Handy-Leiste,
  Kontextmenü, Palette (Strg+Umschalt+P) und Tastatur lesen nur die Registry. `scope: canvas`
  (Standard) = Kürzel nur mit Fokus auf der Map; `global` = überall (Strg+S, Strg+Umschalt+P …).
  Strg+K ist bewusst frei für „Link einfügen" (Welle 1).
- UI-Begriffe wie die deutsche Referenz: Hauptthema, Hauptzweig, Unterzweig, Nebenzweig,
  übergeordneter Zweig, Anmerkung, freie Anmerkung, Verbindung, Umrandung, Markierungen.
- **Seitenleisten-Register:** `workspace.panels.register(SidebarPanel(id: SidebarPanels.notes,
  label:, icon:, order:, builder: (context, ctx) => …))` ersetzt den Platzhalter gleicher ID
  (`notes`, `markers`, `task`, `link`, `format`). Register erscheinen wie die
  Aufgabenbereiche der Referenz als **Symbolleiste** (Name im Tooltip, beliebig viele), darunter der Titel
  (`SidebarPanel.title`, sonst `label`) mit Schließen-Knopf. Auf dem Handy erscheint derselbe
  Inhalt im Bottom-Sheet.
- Registrierung zentral in `createWorkspace()` (`lib/main.dart`): neue Features als
  `registerXyz(ws)` dort ergänzen.
- `core_commands.dart` enthält alle Grundbefehle und `layoutLabels` sowie
  `visibleDocumentOrder`/`stepDocumentOrder` (Zweige in Dokumentreihenfolge).
- Gemeinsame Helfer statt eigener Kopien: Datum/Uhrzeit `formatDateTime` (`input/input_actions.dart`),
  Bilddatei wählen `pickImageFile` (`content/pick_image.dart`), freier Dateiname
  `ContentStore.freeFile`, PNG aus `PictureRecorder` `recordingToPng` (`lib/render/picture_png.dart`),
  Ressourcen `mapResources`/`renameResource`/`assignResourceToSelection` (`planning/resource_*`).
- Fensteraufbau: Befehlsleiste oben, Map-Fläche + Seitenleiste, darunter die Map-Tabs
  (wie die Arbeitsmappen-Register der Referenz; Doppelklick auf freie Leiste = neue Map), Statusleiste.
- **Ebenen über der Fläche:** `workspace.canvasOverlays.add((context, ctx, tab, mobile) => …)`
  (`canvas_overlays.dart`), z. B. Kopfzeile/Liste des Abhak-Modus. `workspace.refresh()` baut
  die Shell neu, wenn sich ein Feature-Zustand ändert, den Menüs/Leiste anzeigen.
- **Schwebende Leisten über der Map in `CanvasObstacle(controller: tab.canvas, child: …)`
  hüllen** (`lib/canvas/canvas_obstacle.dart`): Einpassen (`fitToView`/`initialView`,
  `fitPadding`) hält ihren Platz frei. Eine eingepasste Ansicht (`isFitted`) bleibt
  eingepasst, wenn Leisten kommen/gehen, die Fläche ihre Größe ändert (Seitenleiste) oder
  eine Projektion das Layout ändert (`maintainFit` nach jedem Bild). Bereits verdrahtet:
  View-Overlays, Banner, Zoom-Leiste, „+" am Handy, Abhak-Kopfzeile.
  `MapCanvasController.requestFocus()` gibt den Tastaturfokus an die Map zurück.

### Markierungen, Aufgaben, Abhak-Modus (`features/markers|tasks|packing`)
- **Markierungsliste** = `MindMap.markerList` (`model/marker_list.dart`, Datei: `ap:MarkersSetGroup`,
  gelesen/geschrieben von `format/mmap/mmap_markers.dart`; unverändert ⇒ XML unberührt, sonst
  Einträge per OId kopiert und gepatcht). `null` = Datei ohne Liste → UI zeigt `MarkerList.standard()`;
  Änderungen nur über `editMarkerList`/Helfer in `marker_actions.dart` (legt die Liste an, ein Undo-Schritt).
  Kaputte Umlaute alter .mmap-Dateien (`R�ckstellen`) zeigt `markerDisplayName` repariert an.
- Gruppen-Regel: exklusive Gruppe ⇒ ein Symbol je Zweig (`toggleIconExclusive`, auch Strg+1…9);
  Klick am Zweig schaltet laut Liste weiter (`MapDocument.nextIconInGroup`), Rechtsklick aufs Symbol
  ⇒ `CanvasHooks.onMarkerMenu` (`marker_menu.dart`) mit „Schnellfilter" (Zweige mit dieser Markierung
  anzeigen/ausblenden, angebunden über `MarkerQuickFilter.instance` aus `register_views.dart`).
- Symbol-Bibliothek: alle 71 `pri:IconType` als eigene Vektoren (`stock_icons.dart` +
  `stock_icon_shapes*.dart`, `StockIcons.catalog`/`libraryGroups`).
- **Klassisches Design:** Tags, Aufgabeninfo und Eigenschaften hängen als Kästen **unter** der
  Form (`TopicContent.shapeSize` = Form, `TopicBox.shapeRect`; Linien, Knöpfe, Anker an der Form).
  Tags = ein weißer Kasten mit Etikett-Symbol, je Tag eine Zeile, Name in der Farbe der
  Markierungsliste hinterlegt (`MindMap.tagColors`, gelesen aus `TextLabelMarker`); Aufgabeninfo
  im gleichen Kasten (Rand = Linienfarbe des Zweigs, Maße `LayoutEngine.mmBox*`, gemessen an
  Referenz 17). Priorität steht vor dem Fortschritt. Umrandung ohne Dateifarben wie Referenz
  (#FBFCFE/#3170AF), Verbindungs-Beschriftung im Anmerkungs-Format der Datei.
- **Aufgabeninfo-Karte** am Zweig: `layout/task_card.dart` (Zeilen, Maße) → `TopicContent.taskCardRect`,
  gezeichnet von `canvas/task_card_painter.dart`; überfällig = Hinweis-Orange.
- **Rollup** (`model/task_rollup.dart`): Elternzweige zeigen den Durchschnitt der Unterzweige als
  gestrichelten Ring (`MapCanvasController.displayedProgress`, Schalter `view.rollup`, auch im
  klassischen Design); in die Datei per „Fortschritt berechnen" (`task.computeProgress`) oder
  dauerhaft per „Aufgabeninfo bis hierhin aufrollen" (`TaskInfo.rollup`, siehe §5 „Zweige im
  klassischen Design").
- **Abhak-Modus** (`PackingMode.of(tab)`): setzt an der Fläche `tapInterceptor`, `extraHitSlop`,
  `topicDecorator` und für „nur Offenes" `viewFilter` (Kopie der Map ohne Erledigtes – Dokument bleibt).
  Tipp auf Oberzweig = ganzer Zweig; Hauptthema nie. Handy startet mit der Checkliste.
  Referenz-Gegenprobe: `tool/ref_markers_check.ps1` (nur Temp-Kopien, nur wenn die Referenz nicht läuft).

### Export, Drucken, Vorlagen, Vergleich (`lib/features/{export,templates,compare}`, `lib/render/vector`)
- **Ein Code-Pfad für Fläche und Export:** `MapItemPainter` (`lib/canvas/map_item_painter.dart`)
  zeichnet alle Map-Elemente (Umrandung, Zeitachse, Linie, Anmerkungszeiger, Form, Inhalt mit
  Markern/Symbolen/Bild/Nummer/Rich-Text/Tags/Indikatoren/Aufgabeninfo/Eigenschaften, Knopf) auf
  einen beliebigen `Canvas`. `MapPainter` (Fläche, PNG, `Preview.png`) nutzt ihn direkt und legt
  nur Bedienung darum (Auswahl, Hover, „+", Drag, Hover-Karte); `SceneBuilder` ruft ihn auf einem
  `RecordingCanvas` auf. **Neue Optik nur im `MapItemPainter` (bzw. `classic_paint.dart`,
  `structure_paint.dart`, Kartenmalern) – nie getrennt im Export.** Text immer über
  `paintText(canvas, tp, offset)` (`recording_canvas.dart`) statt `tp.paint`: auf dem
  `RecordingCanvas` wird daraus `VText` je Zeile und Formatlauf (Schrift, Stärke, Kursiv, Farbe,
  Unter-/Durchstrich bleiben), Bilder über `RecordingCanvas.recordImage`.
  Layout für Exporte: `layoutMap(map)` (`scene_builder.dart`, Formen/Linien des Map-Designs wie
  `MapCanvasController.layout`). Parität prüft `test/render/export_parity_test.dart`
  (Fläche vs. Szene pixelgenau, Toleranz Subpixel-Glyphen).
- **Vektorszene** (`lib/render/vector/`): `SceneBuilder(palette:, background:).build(layout, map)`
  → `VectorScene` (lesbare Pfade `VPath` + echte Textzeilen `VText` mit Grundlinie und
  Schriftfamilie + Bilder). Eingeklappt bleibt eingeklappt, „−"-Knöpfe entfallen. `RecordingCanvas`
  implementiert `ui.Canvas` (Pfade abgetastet und vereinfacht, `saveLayer` = `save`, Schatten als
  zwei weiche Flächen). Ausgaben: `SvgWriter` (Text mit `textLength`, Schrift als Inline-Stil),
  `PdfSceneWidget`/`paintScene` (Paket `pdf`, y-Achse gespiegelt), `VectorScenePainter`
  (Vorschauen, dekodiert Bilder selbst über `SceneImages`).
- **PDF-Schriften** (`PdfFontSet`, `pdf_scene.dart`): Inter gebündelt; jede Familie der Szene
  (Segoe UI aus .mmap-Dateien, Schriftart pro Wort …) holt `SystemFontFinder`
  (`system_fonts*.dart`: Schriftordner von Windows/Nutzer, Linux, macOS, Android einmal
  durchsucht, Name-ID 16/1, Stärke/Lage aus `OS/2`; nur TrueType mit `glyf`, kein .ttc, kein
  Einbettungsverbot; Web = keine) und bettet sie als Teilmenge mit ToUnicode ein.
  `PdfExport.build` ruft `fonts.prepare([scene])` (paint ist synchron). Je Zeichen Fallback:
  Familie → Inter → `fallbackFamilies` (Segoe UI Symbol, Arial, DejaVu/Noto …).
- **`MapExporter(map).export(ExportFormat, ExportOptions)`** liefert die Bytes aller Formate:
  PNG (`renderMapPng` aus `lib/render/map_image.dart`; durchsichtig über die Vektorszene, max.
  40 MPixel), SVG, PDF (`PdfExport`: Map eingepasst oder auf n×m Seiten gekachelt, optional
  Gliederung mit Notizen, Kopf-/Fußzeile, Seitenzahlen), DOCX (`DocxExport`, OOXML ohne Office,
  Überschrift 1–9, ☐/☑ für Haken, Markierungen als Text, Notizen), HTML (eine Datei,
  `<details>`-Gliederung + Map als SVG), Markdown/OPML/Text (Fassade `formats.dart`), CSV
  (Aufgaben, UTF-8-BOM, Semikolon).
- **Farbmodus** (`lib/render/vector/print_colors.dart`, `PrintSettings.colorMode`, Abschnitt „Farben" in Druckdialog,
  PDF-, Bild- und SVG-Optionen; nur Sitzung): Farbig · Graustufen (jede Farbe als Grauton) · **Schwarzweiß (hoher
  Kontrast)** für Lesbarkeit auf S/W-Druckern: Schrift und Linien schwarz, Flächen weiß bis sehr hellgrau (auch das
  dunkle Hauptthema), Bilder grau. `SceneBuilder(colorMode:)` rechnet die fertige Szene um (`applyPrintColors`);
  Symbole markiert der Maler per `paintGlyph` (`RecordingCanvas.mark` → `SceneMarks.glyphs`), sie werden hart
  schwarz/weiß (weiße Ziffer im schwarzen Prioritätskreis bleibt). Farbcodes ohne Form (Flaggen, Markierer:
  `StockIcons.colorCodeOf`) zeichnet `StockIcons.monochrome` mit Mustern (`stock_icon_mono.dart`: schwarz voll, rot
  „/", orange „\", gelb Punkte, grün senkrecht, blau waagerecht, lila kariert), Aufgaben-Hervorhebungen werden
  Rahmen (überfällig kräftig, gefährdet gestrichelt, erledigt hellgrau). Kommt beides in der Map vor, hängt eine
  Legende unter der Map. Pixelbilder in Grau/SW: `rasterizeScene` (`scene_raster.dart`) statt der Map-Fläche.
  Test `test/export/print_colors_test.dart` (`SHOTS=true` → `build/shots/druck_farbmodus_*.png`).
- **Seiteneinrichtung** `PrintSettings.forMap(map)` liest `ap:PrintingOptions` der Datei
  (Ausrichtung, Ränder, Seiten waagerecht/senkrecht, Kopf-/Fußzeile mit `&{MAP_NAME}` …) als
  Vorbelegung – nur lesen, nicht zurückschreiben.
- Dialoge: `ExportDialog` (Formatliste · Vorschau · Optionen), `PrintDialog` (Strg+P / Strg+F2,
  System-Druck über Paket `printing`, „Als PDF"), gemeinsamer Rahmen `AreoleDialogFrame`
  (`lib/design/dialog_frame.dart`; Desktop schwebend, < 640 px Vollbild; `fitContent: true` =
  kompakter Dialog, so hoch wie der Inhalt, auch am Handy schwebend – Eingabe-Dialoge, F1;
  `SplitDialogBody` = zwei Spalten mit Trennlinie, am Handy untereinander). Namensabfragen
  immer über `showTextPrompt` (`markers/panel_kit.dart`). Tests ersetzen Speichern/Drucken über
  `debugBytesSaver` / `debugPdfPrinter`.
- **Vorlagen:** `BuiltinTemplates` (Packliste, Projekt, Brainstorming, Wochenplan, Entscheidung,
  Meeting; auf `MmapTemplate.newMap`), `mapFromTemplateBytes` macht aus `.mmat`
  (`ap:MapTemplate`) eine echte `ap:Map` mit neuer OId, `UserTemplateStore` =
  `<AppSupport>/Vorlagen/*.mmap`. Galerie (`template_gallery.dart`) zeigt auch die installierten
  Vorlagen der Referenz 17 mit ihrer `Preview.png`.
- **Neue Reise aus alter Reise** (`template_logic.dart`): `TripName.parse('2025_X')`,
  `suggestNextTrip`, `newTripFromBytes` (alle Fortschritte → 0, Jahr im Hauptthema ersetzt),
  `writeNewTrip` überschreibt nie. Datei landet im Ordner der alten Reise.
- **Vergleich** (`map_diff.dart`): Abgleich über normalisierten Text-Pfad, dann eindeutiger Text
  an anderer Stelle (= verschoben, Unterzweige ziehen mit), dann gleiche OId am gleichen
  Elternthema (= umbenannt). Haken werden standardmäßig ignoriert. `CompareView` zeigt Liste +
  beide Maps mit farbigen Rahmen (neu grün, entfernt rot, geändert blau, verschoben lila).
- Import (Datei → Importieren): OPML, Text, **Markdown** (`markdown_import.dart`, versteht den
  eigenen Export inkl. Checkboxen), **Word (.docx)**, **Project-XML/MPX** und `.mmat` als neue,
  ungespeicherte Map (Word/Project auch über Datei → Öffnen, sie stehen in der Format-Registry).

### Office, Project, Pack & Go (`feat/office`, 2026-11-19)
Alles reines Dart ohne Office (läuft auf Windows, Linux, Android, Web). Erreichbar über Menü Export
(je Formatgruppe ein Befehl, weitere Dateitypen in der Befehlspalette) und den Export-Dialog, in dem
**eine Kachel je Formatgruppe** steht (`ExportFamily`): „Bild" wählt PNG/JPEG/BMP/GIF/EMF, „Microsoft
Project" XML/MPX als Dateityp-Option (`formatTypeChoice`). Optionen in `office_options.dart`, Vorschauen
in `office_preview.dart` (Folien-Kacheln über `PptxWriter.plan`, Tabellen über `RowsPreview`, Dateiliste
für Pack & Go). `ExportDialog`/`showExportDialog` haben dafür `mapPath`.
- **OOXML-Bausteine** `lib/format/office/ooxml.dart` (Paket bauen, `[Content_Types].xml` zuerst, Kern-
  Eigenschaften, Maskieren mit `ooxmlEscape` – auch Word- und HTML-Export, Bildtyp an der Signatur).
  Bildgröße aus dem Dateikopf: `imagePixelSize` in `model/map_media.dart` (auch SimpleMind, Hintergrund).
- **PowerPoint** (`format/office/pptx_writer.dart` + `features/export/pptx_export.dart`): wie der Referenz-
  Export – Titelfolie, Folie „Übersicht" mit der ganzen Map (PNG über `MapExporter.pngRenderer`), je Zweig
  bis zur Folientiefe (1–3) eine Folie, Unterzweige als Aufzählung (Tiefe 1–3), ☐/☑ für Fortschritt,
  Markierungen als Text, Bild am Zweig bzw. optional Zweig-Grafik (`PptxExport.branchMap`) rechts daneben,
  Notizen als Sprechernotizen (Endzweige ohne Unterzweige: Notiz bzw. Aufgabeninfo auf der Folie), Link
  am Titel, Foliennummern, Fußzeile. 16:9, Segoe UI (wie die Map), INTSODE-Akzent. Zu lange Listen:
  erst kleiner (bis 66 %), dann zweispaltig, dann Folgefolien „(1/2)". Platzhalter erben nichts
  Unerwartetes: jeder Absatz trägt eigene Aufzählungs-/Schriftangaben.
- **Excel** (`format/office/xlsx_writer.dart` + `features/export/xlsx_export.dart`): Spalten wie
  „Nach Excel exportieren" der Referenz – „Ebene 1…n", Priorität, Fortschritt (Prozent-Zahl), Start/Fällig
  (Excel-Datum), Dauer/Aufwand (Tage, Zahl), Ressourcen, Meilenstein (Wahrheitswert), Zweigeigenschaften
  typisiert (Zahl/Währung/Datum/Ja-Nein), dazu Symbole/Tags/Notiz. Layouts Gliederung (Zeilen-
  gruppierung), Tabelle, Pivot; fixierte Kopfzeile, AutoFilter, Spaltenbreiten.
- **Project** (`lib/format/project/`): Zwischenmodell `ProjectData`, `projectFromMap`/`mapFromProject`
  (Optionen wie die Referenz: nur Aufgaben, fertige überspringen, Hauptthema einbeziehen – ein einziger
  Sammelvorgang mit dem Projekttitel wird beim Lesen wieder das Hauptthema). `Mspdi` (Project-XML,
  Schema-Reihenfolge, Standardkalender, UID 0, Termine als „Anfang nicht früher als") und `Mpx` (MPX 4.0,
  Windows-1252, Notizen mit 0x7F, Vorgänger `3SS+2d`). Abhängigkeiten ↔ `Relationship.dependency`,
  Priorität 1…9 ↔ 900…100 (500 = Project-Standard ⇒ keine Priorität, steht auf der Verlustliste),
  Dauer in Arbeitsminuten (Tag = 8 h). Als `MapFormat` `mspdi`/`mpx` registriert (Öffnen/Speichern
  unter, Rundlauf-Verluste per Probe; freie Zweige werden Hauptzweige). Fixtures aus MPXJ
  (`test/fixtures/{mspdi,mpx}/`), Gegenprobe `tool/project_check.ps1` (lädt MPXJ nach `%TEMP%`, liest
  `build/project_test/*` – alle Felder kommen an).
- **Word-Import** (`format/office/docx_reader.dart`, `DocxFormat` nur lesbar): Überschriften (an
  `w:outlineLvl`, auch geerbt, oder „heading n"/„Überschrift n"; deutsche Style-IDs `berschrift1`) werden
  Zweige, „Titel" am Anfang das Hauptthema, Fließtext/Listen (`numPr`, auch über die Formatvorlage)/
  Tabellen (`a | b`) die Notiz des letzten Zweigs. Eigener Word-Export kommt zurück (Nummern, ☐/☑,
  „(ohne Text)", „Link: …"). Fixture aus Word: `test/fixtures/docx/reiseplanung_word.docx`.
- **Bild** (`lib/render/raster_encode.dart`, Paket `image`): JPEG/BMP/GIF aus dem PNG, ohne Transparenz
  auf den Hintergrund gelegt. **EMF** (`render/vector/emf_writer.dart`): Vektorszene als GDI-Pfade
  (Bézier), echte Texte mit Zeichenabständen aus Flutter-Messung, Bilder als DIB, 1/10 px Auflösung.
- **Pack & Go** (`features/export/pack_and_go.dart`): ZIP mit der Map im eigenen Format der Datei (sonst
  .areole), allen verknüpften lokalen Dateien unter `Verknüpfte Dateien/` (Links der eingepackten Map
  relativ umgeschrieben, Namen eindeutig, fehlende bleiben und stehen in „Lies mich.txt"), Kommentar,
  optional Kennwort (AES, 7-Zip/WinZip). Dateien lesen über `local_files_io.dart` (Web: Stub).
- **HTML „Interaktive Map"** (`features/export/html_interactive.dart`, Vorlage im HTML-Export neben
  „Gliederung"): eine Datei; Map als SVG in Gruppen je Zweig/Linie/Verbindung/Umrandung
  (`SceneBuilder.onItems`, `SvgWriter.elements`), aufgeklappt gelayoutet, eingeklappter Zustand der
  Datei im Browser. Einklappen lässt Geschwister entlang ihrer Stapelrichtung zusammenrücken (Bänder je
  Teilbaum, Blockmitte bleibt), Linien werden zwischen Eltern- und Kind-Verschiebung gebogen,
  Verbindungen geschert, Umrandungen nur bei unveränderter Ausdehnung. Ziehen, Mausrad/Zwei-Finger-Zoom,
  Info-Karte (Notiz, Aufgabeninfo, Link), „Alle auf/zu", „Einpassen".
- Tests: `test/export/office_export_test.dart`, `office_more_test.dart`, `office_dialog_test.dart`
  (Screenshots `--dart-define=SHOTS=true` → `build/shots/office_*.png`), `test/formats/project/`.
  Gegenprobe mit Office: `tool/office_check.ps1` (PowerPoint/Excel unsichtbar per COM, nur Temp-Kopien,
  Folien als PNG, Excel als PDF, EMF über System.Drawing) → `build/office_check/`.
- Bewusst nicht: `.mpp` (Binärformat von Project), Excel-Import, WMF, PowerPoint-Vorlagen (.potx) wählen.
### `lib/features/content/` + `lib/features/inspector/` — Inhalte am Zweig
- Einstieg `registerContentFeature(ws)` (`content_commands.dart`): Befehle unter Einfügen →
  „Zweigelemente" (Notizen Strg+T, Link … Strg+K, Dateien anhängen Strg+Umschalt+H, Anhänge
  verwalten Strg+Umschalt+T, Bild aus Datei/Zwischenablage, Tags, Zweigeigenschaften), Register
  `notes`, `link` (Link · Anhänge · Bild) und `tags` (Tags · Eigenschaften), und je Tab die
  Flächen-Anschlüsse `MapCanvasController.onIndicatorTap` (Klick Notiz → Notizenfenster,
  Link → öffnen/zum Zweig springen, Anhang → öffnen) und `indicatorPreview` (Hover-Karte).
- Änderungen nur über `ContentActions` (je ein Undo-Schritt via `MapDocument.mutate`, wirkt auf
  alle ausgewählten Zweige). Bins: `ContentStore.addBin` (legt bei neuen Maps das
  Template-Paket des Formats an), Bilder zeichnet der Bin-Cache der Datei-Schicht.
- **Notizen** (`notes/`): `note_codec.dart` liest das (Qt-)XHTML der Referenz in Text + Formate +
  Absatzinfos und schreibt es zurück; Unbekanntes wird zum geschützten Platzhalter: je Objekt
  EIN Zeichen aus dem Unicode-Privatbereich (Blöcke wie Tabellen U+F000…, Inline-Objekte wie
  Bilder im Absatz – so fügt die Referenz sie ein – U+E000…), im Editor als Kästchen
  („▦ Tabelle", „▦ Bild") gezeichnet, beim Speichern wieder das Original-XML. Platzhaltertext
  landet nie als Text in der Datei; unbekannte Zeichen des Bereichs werden nie geschrieben,
  solche aus dem Original bleiben (`&#x…;`).
  Listen tragen ihr Zeichen im Text („• ", „1. "; Enter setzt fort, nummeriert automatisch).
  Editor speichert verzögert (700 ms) und nur nach echter Bearbeitung.
- **Links**: `LinkTarget` – Zweig in dieser Map =
  `#xpointer(/descendant-or-self::ap:Topic[@OId='…'])` (so schreibt es die Referenz 17),
  Dateien relativ zum Map-Ordner oder absolut, `mailto:` mit Betreff.
- **Zeichenformat pro Wort** (`ap:FontRange`, `To` inklusiv!): Logik in
  `lib/document/styled_text.dart`, Span-Bau für Messen/Zeichnen/Editor in
  `lib/layout/rich_text.dart`, Inline-Editor + Mini-Symbolleiste in
  `lib/canvas/inline_rich_editor.dart` (Strg+B/I/U, Strg+Umschalt+F/K/U/S, Strg+Leertaste).
  Schriftarten: jede Familie aus der Datei (Zweig, FontRange) bzw. des Designs (Klassisch =
  Segoe UI, „Aus der Datei" = StyleGroup) wird per Name als Systemschrift gezeichnet, Inter ist
  Fallback und INTSODE-Schrift (`TopicTextStyle.family`, `renderFamily`); Messen und Zeichnen
  nutzen denselben Stil. `kRenderableFamilies` = Auswahl im Editor. Tests laden Segoe UI,
  Georgia, Verdana aus `C:\Windows\Fonts`. „#Tag" am Textende wird beim Übernehmen zum Tag.
- **Bild**: Größe in mm (`ImageSize`), Lage `Topic.imagePosition`
  (`TopicTextAndImagePosition`, Standard Bild links), Anfasser unten rechts am gewählten Zweig.

### Tastenkürzel (Quelle: `docs/referenz/referenzprogramm.md` §6)
| Kürzel | Aktion |
|---|---|
| Enter / Umschalt+Enter | Nebenzweig danach / davor (am Hauptthema: Hauptzweig) |
| Einfg, Tab, Strg+Enter | Unterzweig |
| Strg+Umschalt+Einfg | Übergeordneter Zweig |
| Strg+Umschalt+Enter | Anmerkung (Callout; nicht am Hauptthema) |
| Entf / Strg+Umschalt+Entf | Löschen / nur Zweig löschen, Unterzweige behalten |
| F2, Tippen, Leertaste, Umschalt+Leertaste | Text bearbeiten (markiert / ersetzen / Ende / Anfang) |
| Pfeile, Umschalt+Pfeile, Pos1/Ende, Strg+Pos1 | Navigation (vom Hauptthema ←/→ zum obersten Hauptzweig), Auswahl erweitern, oberster/unterster Nebenzweig, Hauptthema |
| Umschalt+Pos1/Ende, Strg+Rück | Nebenzweige oberhalb/unterhalb dazu, übergeordneten Zweig wählen |
| Strg+Alt+↑/↓/Pos1/Ende, Strg+Alt+B | Zweig verschieben, Map ausgleichen |
| Strg+Z, Alt+Rück / Strg+Y | Rückgängig / Wiederholen |
| Strg+X/C/V (Umschalt+Entf, Strg+Einfg, Umschalt+Einfg) | Ausschneiden/Kopieren/Einfügen (ohne Auswahl → freie Anmerkung) |
| Strg+A / Strg+Umschalt+A | Alles / alle Nebenzweige auswählen |
| Strg+1…9, Strg+Alt+0 | Symbol umschalten, alle Symbole entfernen |
| Strg+Umschalt+1…9, Strg+Umschalt+0 | Priorität, entfernen |
| Strg+Alt+P / Strg+Alt+Umschalt+P | Fortschritt vor / zurück |
| Alt+0…4, Strg+Alt+K | Fortschritt 0/25/50/75/100 %, Abhaken (Areole-Ergänzung) |
| Alt+Umschalt+1…9 / . (auch A) / 0 / , , Strg+D | Ebenen / alle / Zweig reduzieren / ganzen Zweig reduzieren, nächste Ebene |
| F3 / Alt+F3 / Strg+F3 | Zweig fokussieren / Objekt zentrieren / Map reduzieren |
| Strg+B/I/U (Strg+Umschalt+F/K/U), Strg+Umschalt+S, Strg+Leertaste | Fett/Kursiv/Unterstrichen, Durchgestrichen, Formatierung löschen |
| Strg+Umschalt+B | Umrandung |
| Strg+= / Strg+− / Strg+0 / Strg+F5 | Zoom / 100 % / Map anpassen |
| Strg+N/O/S, F12, Strg+W, Strg+Tab / Strg+F6, Alt+← / Alt+→ | Datei-Befehle, Map wechseln, vorige/nächste angezeigte Map |
| Strg+P / Strg+F2 | Drucken / Seitenansicht (beides der Druckdialog mit Vorschau) |
| Strg+Umschalt+E, Strg+Alt+N, Strg+Alt+G | Exportieren …, Neu aus Vorlage …, Gantt (Areole-Ergänzungen) |
| Strg+T, F11 / Strg+K, Strg+Umschalt+Y, Strg+J | Notizen / Notizenfenster ein-aus / Link, weiterer Link, Link öffnen |
| Alt+Strg+Enter / Alt+Strg+Einfg, im Text Alt+Umschalt+↓ / → | Zweig aufteilen in Zweige / Unterzweige, am Cursor |
| Strg+Umschalt+D / Alt+Strg+D, Strg+Umschalt+F5, Strg+F11 | Datum+Uhrzeit / Dialog, Beschriftung, Neuer Kommentar (Register „Kommentare“) |
| Strg+Umschalt+V, Alt+Strg+V, Alt+Strg+Umschalt+V, Alt+Strg+C | Als Anmerkung / als nächsten Zweig / innerhalb einfügen, Als Link kopieren |
| Strg+Umschalt+C / G, Strg+Umschalt+Leertaste | Füll- / Schriftfarbe, Format übertragen |
| Rück / Umschalt+Rück, Umschalt+F3, Strg+Ende | Auswahlverlauf zurück/vor, Unterzweige auswählen, letzter Zweig |
| Umschalt+F10, F1, Strg+Umschalt+N, F8 / Umschalt+F9 | Kontextmenü, Tastenkürzel, Map-Teile, Präsentation |
| Strg+Umschalt+H / Strg+Umschalt+T | Dateien anhängen / Anhänge verwalten |
| Strg+Umschalt+P | Befehlspalette (Strg+K bleibt für „Link einfügen") |
| Strg+Umschalt+F1 | Seitenleiste (Aufgabenbereiche) |

Bewusste Abweichungen (vollständig in `referenzprogramm.md` §6.2): Tab = Unterzweig (Konzept §2);
„nächster Zweig in Dokumentreihenfolge" gibt es als Palettenbefehl, Umschalt+Tab = vorheriger
Zweig. Kein Menüband (F10/Alt/Strg+F1), keine Cloud (Alt+Q), keine verknüpften Map-Teile (F5).

### Eingabe (`lib/features/input`, 2026-11-19)
- Einstieg `registerInputFeature(ws)` (`input_feature.dart`), IDs in `input_ids.dart`, Logik ohne
  UI in `input_actions.dart` (je ein Undo-Schritt), Dialoge in `input_dialogs.dart`.
- **Zweig aufteilen** wie die Referenz: erstes Wort bleibt, weitere Wörter werden Zweige danach
  bzw. Unterzweige (Hauptthema/freie Anmerkung: immer Unterzweige); im Inline-Editor teilt
  Alt+Umschalt+↓/→ am Cursor. Anders als die Referenz rückgängig machbar.
- **Datum & Uhrzeit**: Strg+Umschalt+D = `19.11.2026 15:42` (ersetzt Platzhaltertext, sonst vorne,
  Zeichenformate rücken nach; im Editor an der Cursorposition), Alt+Strg+D = Dialog mit 8 Formaten.
- **Beschriftung** (Label) `Topic.label`, **Erinnerung** `Topic.reminder` (`model/topic_extras.dart`: Betreff, Termin, Vorlauf bis 2 Wochen,
  Serie, Schlummern, verworfen). `ReminderWatcher.of(ws)` meldet fällige Erinnerungen offener Maps
  (Timer nur, solange eine aktive Erinnerung offen ist, höchstens 1 min; Tests:
  `ReminderWatcher.timersEnabled = false` und `check()` direkt).
- **Mehrere Links**: `Topic.moreLinks` (+ `allLinks`), Strg+Umschalt+Y fügt hinzu, Symbol
  `TopicIndicator.links` mit Auswahlliste; `InputActions.removeLink/moveLinkUp`.
- Kommentare (Strg+F11) gehören dem Feature „Überprüfen“ (`lib/features/review`); das
  .areole-Format trägt sie zusätzlich (`comments`).
- Symbole am Zweig (Layout + `classic_markers.dart`/`task_markers.dart`):
  Erinnerung (Wecker), Beschriftung (gelbes Etikett wie die Referenz), mehrere Links (Kette ▾);
  Klick/Hover über `InputIndicators` (aus `content_commands.dart` delegiert).
- **Einfügen-Sonderformen**: `MapDocument.clipboardTopics()` liefert die Themen wie Strg+V;
  „Inhalte einfügen …“-Dialog mit allen Zielen der Referenz.
- Editor-Kürzel von Features: `MapCanvas.editorShortcuts` (`EditorShortcut`, `EditorHookContext`).
- **Kontextleiste** (`context_bar.dart`): Canvas-Overlay, Knöpfe = Registry-Befehle, Platz ohne
  Überdeckung anderer Zweige (sonst kleinste), nie über dem gewählten Zweig/Leisten;
  `ContextBarSettings.enabled` (SharedPreferences `areole.contextBar`); `contextBarAnchor()` = Punkt
  unter der Auswahl für Menüs (Farben). Umschalt+F10 nutzt `Workspace.showContextMenuAtSelection`.
- **Map-Tabs** (`tab_strip.dart`): Rechtsklick-Menü (Speichern, Speichern unter, Drucken,
  Schließen, Alle anderen schließen, Pfad kopieren, Im Explorer anzeigen, Filter entfernen),
  Ziehen = `Workspace.moveTab` mit signalblauem Einfügestrich.
- Auswahlverlauf je Dokument und Map-Verlauf (Expando, in `input_feature.dart`).
- Referenz-Abnahme: `tool/ref_check_eingabe.ps1` (COM: 3 Links, TopicLabel, ReviewComments
  (Kommentar über `CommentActions`),
  aufgeteilter Zweig, Erinnerung bleibt, Kopie der Referenz zurück in Areole).

### Struktur & Format (`lib/features/structure`, `lib/features/format`)
- **Modell (additiv):** `Relationship` mit `lineShape`, `startArrow`/`endArrow`, `dash`,
  `lineWidth`, `control1`/`control2` (mm relativ zur Themenmitte = Format
  `ap:Connection CX/CY`), `autoRoute` (`ap:AutoRoute`; `manualRoute` = Handform gilt).
  `Boundary.shape/dash/lineWidth`. `Topic.offsetPinned` (`ap:Offset OffsetPriority="0"` =
  frei positionierter Hauptzweig; ohne Pin ist der Offset nur Seitenhinweis), `numbering`
  (`cor:Custom Uri=…/Mm5Numbering/2003`, Attribute `cst0:Depth/Numbering="1*1*…"/Separators/
  Level1Text…/Repeat`), `branchLine` (`SubTopicsConnectionStyle`), `width` (`TopicLayout Width`),
  `childSpacing`/`siblingSpacing` (`DistanceFromParent`/`DistanceBetweenSiblings`).
  `MindMap.style` (`MapStyle` = gelesener Teil der `ap:StyleGroup`) und `designId`
  (`cor:Custom` an `ap:Map`, Uri `http://schemas.intsode.com/Areole/MapDesign/2026`).
  Lesen/Patchen: `lib/format/mmap/mmap_structure.dart` (vom Reader/Writer aufgerufen).
- **Map-Designs** (`lib/canvas/map_design.dart`, Editor/.mmas siehe „Gestaltung"): „Klassisch (Datei)" (`classicDesignId` = `'classic'`,
  Standard: Ebenen-Standards aus der StyleGroup, fehlende Werte aus Standard.mmas der Referenz),
  daneben INTSODE, Tinte, Kaktus und „Klassisch – Standard" (setzt die StyleGroup zurück).
  Auflösung: Areole-`designId` in der Datei gewinnt, sonst (auch alte Kennungen „datei"/
  „Klassisch", alte Produkt-Kennung, unbekannte) klassisch. Zuweisen schreibt `designId` **und** die
  StyleGroup (die Referenz zeigt dasselbe Design). `LayoutStyle` (Formen je Ebene,
  Verbindungs-/Umrandungsform) geht an die Engine, Farben je Ebene an `resolveLook(design:)`.
- **Fläche:** `MapCanvasController.structure` (`StructureState`): Auswahl von Verbindung/
  Umrandung (statt Zweig-Auswahl), Werkzeug „Verbindung einfügen", Anfasser (Endpunkte = Ring,
  Kontrollpunkte = Raute, Ziehpunkt des Hauptzweigs = Dreieck oben innen; Alt+Ziehen am
  Hauptzweig ebenso), Vorschau beim Ziehen, ein Undo-Schritt pro Geste, Beschriftung inline
  (Doppelklick). Anmerkungen lassen sich nur verschieben (bleiben am Zweig), freie
  Anmerkungen ebenso; auf einen Zweig gezogen werden freie Anmerkungen zum Unterzweig.
  Statische Hooks für Features: `StructureState.objectMenu/topicClickHook/escapeHook`.
- **Befehle** (`registerStructureFeature(ws)` in `createWorkspace`): Strg+Umschalt+R
  Verbindung (zwei gewählte Zweige → direkt, sonst Werkzeug), Strg+Umschalt+B Umrandung (alle
  gewählten), Strg+Alt+Leertaste Hauptzweigpositionen zurücksetzen, Alt+Eingabe Register
  „Format", Strg+Umschalt+: / ; Schrift größer/kleiner, Strg+Leertaste Formatierung löschen
  (inkl. Linienform/Breite/Abstände), „Layout …"/„Format übertragen"/„Position zurücksetzen"
  im Kontextmenü, Nummerierung und Sortieren im Format-Menü, Entf löscht ausgewählte
  Verbindung/Umrandung. Rechtsklick auf Verbindung/Umrandung = Kontextmenü wie in der Referenz.

### Gestaltung (`lib/features/gestaltung`, `feat/gestaltung`, 2026-11-19)
Eingehängt über `registerGestaltungFeature(ws)`; alle Formate per COM an Referenz 17 gemessen
(Gegenprobe `tool/ref_check_gestaltung.ps1 -Dir <ordner>` mit Maps aus
`flutter test test/gestaltung/ref_maps_test.dart --dart-define=GESTALTUNG_OUT=<ordner>`).
- **Smart Fill** (Einfügen → Zweigdaten, `model/smart_fill.dart`, Dialog `smart_fill_dialog.dart`): bis zu 3
  Bedingungen über eine Zahl-Eigenschaft → Füllfarbe, die **letzte** erfüllte gewinnt, überschreibt die
  manuelle Füllfarbe (`effectiveFill`, genutzt von `topic_look`/`topic_style`). Datei:
  `ap:ConditionalRules/ap:ConditionalRule FormulaText="[Gewicht]>1" FormulaVersion="2"
  TargetTopicFillColor=…` (letztes Kind des Themas). Die Referenz wertet nur Zahlen aus (`== != > >= < <=`,
  Punkt); Text-/Ja-Nein-Vergleiche färben dort nicht – unverständlicher Formeltext bleibt erhalten
  (`SmartFillRule.raw`). Kopieren/Einfügen wie die Referenz. **Nicht verwechseln** mit den
  „Zweig-Vorschlägen" (`library/branch_suggestions.dart`).
- **Map-Hintergrund** (Format → Map-Design, `background_dialog.dart`): `MindMap.backgroundColor`
  (`ap:BackgroundFill`) und `MindMap.backgroundImage` (`ap:StyleGroup/ap:BackgroundImageData
  ImageTileOption Transparency` + `bin/`, `format/mmap/mmap_background.dart`). Zeichnen
  `canvas/background_paint.dart` (Fläche, PNG, Vektor-Export): Mittig = Originalgröße auf der Mitte des
  Hauptthemas, Strecken = auf die Map, Kacheln/gespiegelt ab der Mitte des Hauptthemas (Vektor-Export
  ohne Spiegeln), Wasserzeichen = fest unten rechts in der Ansicht (die Referenz exportiert es an der rechten
  unteren Ecke, teils abgeschnitten; Areole zeigt es ganz). `VImage` kann jetzt `opacity`/`fit`.
- **Map-Designs**: Design-Editor (`design_editor.dart`, Format → „Map-Design bearbeiten …") schreibt
  Form, Füll-/Linien-/Schriftfarbe, Schrift, Größe, Fett, Linienform je Ebene sowie Verbindungen/
  Umrandungen in `MindMap.style` (StyleGroup); ein Areole-Design wird dabei ins Datei-Design übernommen.
  „Als Standarddesign für diese Map speichern" (Format des Zweigs wird Standard seiner Ebene, wie der
  Knopf „Map-Design ▾" der Referenz) / „Zweigstile der Ebene zurücksetzen" (`designLevelOf`).
  **`.mmas`** (`format/mmap/mmas_format.dart`): ZIP mit `ap:Style` → `ap:StyleGroup` (+ `DocumentGroup`,
  `Preview.png`, `bin/` fürs Hintergrundbild). Zuweisen ersetzt wie die Referenz die **ganze** StyleGroup
  (`MindMap.styleOverride`, der Writer setzt sie vor dem Patchen ein). Eigene Designs in
  `<AppSupport>/Map-Designs`, Galerie zeigt auch die installierten Designs der Referenz (nur lesen).
- **Legende** (Einfügen → Markierungen, `legend.dart`): Zweig „Legende" mit Gruppen der Markierungsliste und
  je benannter Markierung einem Zweig, der sie trägt; als freie Anmerkung, Unterzweig oder Anmerkung, wahlweise
  nur verwendete Markierungen. Momentaufnahme wie die Referenz.
- **Bilder** (`image_collection.dart`, `free_images.dart`): eigene lizenzfreie Sammlung (Motive aus den
  gebündelten Material Icons, Apache-2.0, als PNG gerendert; erzeugte Hintergründe Punktraster, Karo,
  Linien, Blaupause, Sand, Himmel) + Ordner-Browser (`SharedPreferences gestaltung.imageFolder`). Die
  Clipart-Bibliothek der Referenz wird bewusst **nicht** übernommen. **Freies Bild** = freie Anmerkung mit
  `ap:OneImage`, leerem Text, `LabelFloatingTopicShape=None` und durchsichtiger Füllung (so erzeugt die
  Referenz es per COM, ohne Rahmen).
- **Formen** (`layout/flow_shapes.dart`): `TopicShape` + Achteck, Kreis (jetzt eigene Form statt Oval),
  Raute, Daten, Datenbank, vordefinierter Vorgang, Dokument; Text bleibt per `flowShapeInsets` in der
  Form. Freie Anmerkungen/Anmerkungen lesen und schreiben ihre Form in `LabelFloatingTopicShape` bzw.
  `CalloutFloatingTopicShape` (Sprechblasen ↔ Formen).
- **Freies Layout** = Flussdiagramm/Konzept-Map der Referenz: Hauptthema mit
  `SubTopicsAlignment=Flow` (`MapStyle.flowchart`), Formen als freie Anmerkungen mit Offset, Verbindungen.
  Das leere Hauptthema ist unsichtbar (`TopicBox.hidden`), Vorlagen füllen dort keinen Standardtext ein.
  Eigene Vorlagen „Flussdiagramm" und „Konzept-Map". Ein eigenes `TopicLayout.free` gibt es nicht
  (die Referenz kennt keins). Nicht gebaut: Schwimmbahnen-Bearbeitung, „+" in alle vier Richtungen.
- Tests `test/gestaltung/*` (SHOTS=true → `build/shots/gestaltung_*.png`).

### Map-Details wie die Referenz 17 (`feat/mapdetails`, 2026-11-04)
Alle Maße per COM gemessen: `tool/ref_geometry.ps1 -File <map> [-Depth n]` gibt die
Rechtecke aller Zweige aus dem Referenzprogramm aus (`GetBoundingRect` = oben, links, Breite, Höhe in mm ab
Mitte Hauptthema; Temp-Kopie, nur wenn die Referenz nicht läuft). Bildvergleich: `tool/ref_render.ps1`
→ `build/ref_render/`, `flutter test test/shots/optik_vergleich_test.dart --dart-define=SHOTS=true
[--dart-define=EXTRA=<ordner mit .mmap>]` → `build/shots/areole_ref/`, `python tool/optik_vergleich.py
[name]` (Montage) bzw. `--crop <name> x,y,w,h` (Ausschnitt ab Mitte Hauptthema, 200 %).
- **Hauptzweige:** Form beginnt `mainPinInsetMm` (7,3 mm) hinter max(|CX|, halbe Breite des
  Hauptthemas + 4 mm) – CX = ±30 der Packlisten rückt sie also ab. **Frei positioniert**
  (`offsetPinned`): Offset = Punkt 7,3 mm vor der inneren Formkante auf der **Unterkante**;
  die übrigen Hauptzweige derselben Seite weichen aus und behalten ihre Reihenfolge (davor →
  darüber, danach → darunter, `_avoidPinned`). Ziehpunkt-Drag schreibt die exakte Umkehrung.
- **Freie Anmerkungen** bleiben, wo sie stehen, und verdrängen keine Zweige (die Referenz lädt
  und verschiebt per `SetOffset` ohne Ausweichen). Offset = linke untere Ecke. Doppelklick/Ablegen
  setzen sie mittig auf den Zeiger.
- **Höhen (Darstellung der Referenz):** Form senkrecht Rand + 0,5 mm; Symbolzeile = 16 px + 1 mm;
  Linie: Text + Ränder + 0,4 px. **Automatische Breite:** Text bis ≈ 1,3 × Design-Breite einzeilig,
  länger bricht bei der Breite um; eine am Zweig gesetzte Breite gilt fest. Anmerkungen halten im
  Teilbaum nur den Geschwisterabstand (kein Extra-Rand).
- **Anmerkung ziehen** (`drag_drop.dart` `_moveFree`): der Platzbedarf verschiebt den Besitzer
  mit; Nachführung per Sekanten-Verfahren je Achse, landet ≤ 0,25 px unter dem Zeiger (Test ≤ 2 px).
  Zeiger-Spitze (Referenz): Richtung Mitte des Besitzers, endet an dessen Rand.
- **Aufgaben-Abhängigkeiten auf der Map:** Verbindung wie in der Referenz (orange gepunktet, Pfeil)
  mit **Abhängigkeits-Symbol** an der Kurvenmitte (`canvas/dependency_icon.dart`, zwei Gantt-Balken +
  roter Pfeil je Typ EA/AA/EE/AE, Lage `dependencyIconRect` in `structure_geometry.dart`). Klick aufs
  Symbol wählt (hat Vorrang vor Linien), Rechts-/Doppelklick = Menü „Abhängigkeit" (Typ ändern,
  entfernen; Eintrag über `relationshipMenuExtras` aus `planning_feature.dart`), Entf löscht samt
  Symbol-Thema. Keine Text-Beschriftung (die Beschriftung ist in der Datei das Symbol-Thema).
- Verbindungen liegen **unter** den Zweigen (Anfasser darüber); klassisches Design ohne
  Startpunkt-Kreis. Auswahl-„+" im klassischen Design als Rauten. Aufgaben-Hervorhebung (grün/gelb/rosa)
  siehe „Zweige im klassischen Design“.
- **Offen:** Umgebrochene lange Texte: die Referenz macht die Form mit der Zeilenzahl breiter
  (Textfeld 52–68 mm statt Design-Breite 60,7 mm, Regel unbekannt) und bricht schon ab ≈ 1,25 ×
  Breite um; Text der Referenz wirkt kräftiger (Kantenglättung/Gamma, nicht nachgebaut).

### Zweige im klassischen Design wie die Referenz (`feat/zoomtext`, 2026-11-04)
Gemessen mit gezoomten Ausschnitten (400 %): `flutter test test/shots/zoom_text_test.dart
--dart-define=SHOTS=true [--dart-define=ZOOM_SRC=<Ordner mit KOPIEN>] [--dart-define=TAG=nachher]`
schreibt Test-Maps (`build/shots/zoom_text/maps/`: alles am Zweig, Termine, Kalibrierung, Umbruch,
Hauptthema ohne Text) und rendert sie bei 200/400 % samt `.geo.txt` (Rechtecke in mm wie
`GetBoundingRect`) nach `build/shots/zoom_text/areole_<TAG>/`; die Referenz-Renders gehören nach
`build/shots/zoom_text/ref/` (COM-Export wie das Render-Skript unter `tool/`, plus Geometrie).
`python tool/zoom_vergleich.py <map> 4 <out.png> --tags vorher,nachher "Zweigtext" …` stellt je
Zweig Referenz | Areole nebeneinander (ausgerichtet an der Mitte des Hauptthemas, Füllfarbe aus
`#rootfill`), `--uebersicht` montiert Bögen untereinander.
- **Laufweite:** die Referenz setzt Segoe UI ≈ 2,6 % weiter (Glyphen gleich breit, nur größere
  Abstände – kein Kerning-, Hinting- oder DPI-Effekt; GDI+ ohne „typographic“). Klassisch daher
  `TopicTextStyle.letterSpacing = Schriftgröße × LayoutEngine.refLetterSpacing` (0,0125), auch in
  Zeichenformaten (skaliert mit der Größe) und den Kästen; die Vektorszene trägt sie in
  `VText.letterSpacing` (PDF/SVG über die Breite).
- **Maße:** Texthöhe auf ganze px aufgerundet (wie die Referenz), Breiten und Formgröße **nicht**
  gerundet (vorher bis 1 px Drift je Zweig). Innenränder je Ebene `refTextInset`, Symbolzeile
  `refIconInset`/`refIconGap`/`refIconAdvance` (Hauptzweig: größerer Abstand zum Text), Text und
  Symbolzelle (16 px + 1 mm) unten bündig, feste Zeilenumbrüche `refLineBreakInset`, Bild mit
  `refImage*`. Kästen (Tags, Aufgabeninfo): 8 pt, überdecken die Form um 2 px.
- **Link · Notiz · Anhang** stehen rechts **neben** der Form (20-px-Raster, 6 px Abstand) –
  `TopicBox.lineRect` (Form + Symbole) ist der Ansatz für Linien und Einklapp-Knopf. Eigene
  Vektor-Symbole in `lib/design/icons/classic_markers.dart` (Blatt mit Stift, Büroklammer, Web-Link
  als Erdkugel, Zweig-Link, Mail), dazu Kalender/Person der Aufgabeninfo.
- **Fortschritt/Priorität:** dünner Ring mit hellem Saum, Tortenstücke #4197FF, Haken #2EB100,
  Prioritäten 1 rot #E10000, 2 hellblau #00A6FF, 3 grün. **Berechneter Fortschritt** (Ansicht →
  „Berechneten Fortschritt anzeigen", Standard an, `LayoutEngine.showRollup`) gilt in **allen**
  Designs: Oberzweige zeigen den Durchschnitt der Unterzweige mit gestricheltem Kranz statt Ring
  (`TaskRollup.displayed`); aus = eigener Wert wie die Referenz. **Aufgerollte Zweige** der Referenz
  („Aufgabeninfo bis hierhin aufrollen", Befehl `task.rollupHere`; Datei und Berechnung siehe
  §5 „Planung" → Aufrollen) zeigen immer den berechneten Wert als gewöhnliches Symbol plus
  Aufroll-Symbol (Uhr mit grünem Pfeil); `_RollupWatcher` (tasks_feature) ruft nach jeder Änderung
  `applyTaskRollups`.
- **Aufgabeninfo-Text** wie die Referenz: `02.03 - 06.03 : 5 Werktag(e)`, fehlende Termine `___`,
  kein Jahr, Ressourcen mit `; ` (`taskCardLines(classic: true)`).
- **Aufgaben-Hervorhebung** (`fix/erledigt_gruen`, 2026-11-19; `lib/model/task_highlight.dart`, Regeln
  per COM mit 17.1.178 gemessen): abgeschlossen (100 %) grün #ABE595, überfällig (Fälligkeitstag vor
  heute) rosa #FFCCCC + Kalender mit rotem Dreieck, gefährdet (Start und Fällig gesetzt, e = Werktage
  echt zwischen Start und heute > 0, Fortschritt ≤ e / Werktage(Start…Fällig)) hellgelb #FFFFB9 +
  gelbes Dreieck. Heute fällig ohne Start: nichts. Gilt für alle Zweige, wenn `HighlightRollupOnly="0"`
  am Hauptthema (`MindMap.taskHighlights`), sonst/fehlend nur für aufgerollte Zweige samt Unterzweigen.
  Farben/Abschalten je Zustand: `PtmHas…FillColor` ("1" an, sonst aus, fehlt: an mit Standardfarbe) und
  `Ptm…FillColor` dezimal 0x00BBGGRR (`MindMap.taskHighlightColors`). **Die Referenz schreibt die Farbe
  als echte `FillColor` in den Zweig** (beim Öffnen und bei jeder Aufgabenänderung, ohne „geändert",
  überschreibt dabei eigene Füllfarben, setzt sie danach auf automatisch zurück und räumt Füllfarben,
  die einer Hervorhebungsfarbe gleichen, an Zweigen ohne passenden Zustand weg). Areole leitet die
  Farbe beim Zeichnen ab (`TopicStyleResolver.resolve(highlight:)`, `highlightedFill`: Smart Fill >
  Hervorhebung > eigene Farbe), schreibt sie nicht in die Datei und zeigt alte Hervorhebungsfarben
  ohne Zustand automatisch – Anzeige = was die Referenz nach dem Öffnen zeigt (Görans England-Packliste:
  103/103 Zweige gleich). Neue Maps wie die Referenz mit `HighlightRollupOnly="0"`. Schalter:
  Aufgaben → „Aufgaben hervorheben" (`task.highlight`) und Map-Kalender → Aufgabenanzeige (Farben,
  „Nur aufgerollte Zweige hervorheben", „Gespeicherte Hervorhebungsfarben entfernen"). Gegenprobe:
  `tool/ref_highlight_check.ps1`, Fixture `test/planning/fixtures/hervorhebung_ref17.mmap`.
- **Hauptthema ohne `ap:Text`** (`Topic.textMissing`): Platzhalter „Hauptthema“ in Grau #494949;
  leerer Text ist klassisch 0,8 em breit.

### Linien zwischen den Zweigen wie die Referenz (`feat/zoomlinien`, 2026-11-04)
Gemessen an 400-%-Exporten der Referenz und per COM (`Relationship.GetControlPoints`,
`GetBoundingRect`, `GetOffset`). Werkzeuge: `test/shots/zoom_linien_test.dart` (Test-Maps
`Linien_Test`/`Anmerkung_Test`/`Verbindung_Test`/`Manuell_Test`/`Frei_Test` in einen Temp-Ordner
erzeugen `ZL_MAKE=<ordner>`, Maps bei 200/400 % rendern `ZL_SRC=<ordner> [ZL_TAG=nachher]`,
Geometrie in mm ausgeben `ZL_GEO=<datei>`), Referenz-Renders mit dem Render-Skript in `tool/`
(`-Zoom 2|4` → `build/ref_zoom/<zoom>/`), Ausschnitte `python tool/zoom_vergleich_linien.py --zoom 4
--tags vorher,nachher --align <name> x,y,w,h …` (px bei 100 % ab Mitte Hauptthema) →
`build/shots/zoom_linien/`, `--montage` stapelt Vergleiche. Nur im Referenz-Design:
- **Strichstärke:** Haarlinie = max(1 Bildpunkt, 0,5 Map-px) – bei 200 % 1 px, bei 400 % 2 px
  (`kRefMinLineWidth`); Kapselrand bleibt 1 Bildpunkt (`MapItemPainter.devicePixel`).
- **Zweiglinien:** Linienstück bis zum Sammelstrich 26,5 px (7 mm), Bogenradius 18,9 px (5 mm);
  Gerade/Kurve/Bogen fächern erst am Ende des Linienstücks auf, Gerade endet mit 5,5 px waagerecht.
  Teilbaum-Abstand 7 mm nur zwischen zwei Teilbäumen mit Unterzweigen (Teilbaum neben Blatt: 3,4 mm).
- **Umrandung:** konvexe Hülle aus Zweig (+10,5 px; Hauptzweige zur Innenseite zusätzlich
  `mainPinInsetMm`) und allen Unterzweigen, jeweils nach außen bis zur äußersten Kante verlängert
  → gerade Außenkante; Ecken 12 px, Linie 1,5 px, ohne Dateifarben Linienfarbe des Zweigs, Fläche
  2,5 % davon, Rechteck mit spitzen Ecken. Im Stapel belegt sie oben/unten je 5 mm extra.
- **Verbindungen (automatisch):** `LayoutEngine.refAutoControls` – gleiche Seite: x = 25 mm nach
  außen (ab 30 mm Höhenunterschied 0,4 × Abstand, max. 45), y ±6 mm aufeinander zu (unter 20 mm
  fest +3/−3); gegenüber in derselben Hälfte: Bogen nach außen max(13, 0,1 × Δx), x ±6;
  sonst max(13, 0,1 × Δx) und 10 mm zum anderen Zweig. **Kontrollpunkte (auch aus der Datei)
  gelten ab dem Endpunkt** (Richtung von der Themenmitte): der Scheitel der Kurve erreicht
  Endpunkt + Kontrollpunkt, die Bézier-Punkte liegen 4/3 so weit draußen
  (`RelationshipGeometry.ref`, Anfasser `h1/h2`, `endRelative`). Endpunkte an der Form (nicht an
  Aufgabeninfo/Tags), Anfang ohne Abstand, Pfeilspitze 1,5 px davor. Abhängigkeits-Symbol 10,5 px
  außerhalb der Kurvenmitte, die Linie setzt darum aus; das Symbol hat beim Klicken Vorrang vor den
  Kontrollpunkt-Anfassern.
- **Anmerkung ohne Offset:** mittig unter dem Besitzer, 2 mm Abstand (mehrere: Areole stapelt sie,
  die Referenz legt sie übereinander). Zeiger: Fuß bei 30–38,5 % der zugewandten Kante, Spitze
  senkrecht darüber auf der Kante des Besitzers; wird nach den Zweigen gezeichnet und überdeckt
  den Rand der Anmerkung (`MapItemPainter.pointerAfterTopics`).
- **Eingeklappt:** Kapsel 20,75 × 11 px, 21,25 px hinter der Form, Linienstück dorthin, schwarze
  Zahl; gehört zum Platz des Zweigs (`TopicBox.refPill*`, `toggleCenter` = Kapselmitte).
- **Freie Anmerkung** mit Offset weicht frei positionierten Hauptzweigen senkrecht aus (4 mm
  Abstand, Seite nach Lage der Mitte; `_avoidPinnedMain`).
- **Export** (`SceneBuilder`) in derselben Reihenfolge wie die Fläche: Umrandung → Linien →
  Zeiger (Areole-Designs) → Verbindungen → Zweige → Zeiger (Referenz-Design).
- **Offen (gemessen, nicht umgesetzt):** Die Referenz hält frei positionierte Hauptzweige
  mindestens „halbe Breite des Hauptthemas + 4 mm" vom Hauptthema entfernt (CX = 5 → Form bei
  29,4 mm) und lässt die übrigen Hauptzweige an ihrem Platz, als stünde der frei positionierte noch
  im Stapel (Areole rückt sie zusammen); Hauptzweige ohne Offset legt die Referenz alle nach
  rechts; ein einzelner linker Hauptzweig mit CY = 0 sitzt dort nicht mittig. Auswahlrahmen,
  Hover und Anfasser nicht mit der Referenz verglichen (kein Bildschirmbild der Referenz).

### Zusammenfassungen, Kommentare, eigene Symbole (`feat/struktur2`, 2026-11-19)
Vergleichsdateien per COM aus Referenz 17.1 (`test/fixtures/struktur2/struktur_ref17.mmap`,
`klammern_ref17.mmap`), Format in `lib/format/mmap/mmap_annotations.dart`, Abnahme hin und zurück:
`flutter test test/review/review_dump_test.dart --dart-define=STRUKTUR2_DUMP=<ordner>` → in der Referenz
öffnen/neu speichern (0 XSD-Fehler, nicht „geändert") → `--dart-define=STRUKTUR2_BACK=<ordner>` liest
die `*.mmresaved.mmap` wieder. Bildvergleich: `test/shots/struktur2_shots_test.dart` →
`build/shots/struktur2/` (Referenzbilder mit `tool/ref_render.ps1` aus denselben Fixtures).
- **Zusammenfassung** = `ap:Boundary/ap:OneSummaryTopic/ap:Topic` (eigener Unterbaum) an einer
  Klammer-Umrandung. Modell `Boundary.summary` (+ `Boundary.id` = OId, Ziel von Verbindungen);
  `MindMap.trees`/`allTopics`/`findById`/`MapDocument.findById` schließen Zusammenfassungen ein;
  alle Themen samt Anmerkungen mit Eltern und Lage liefert `MindMap.visitTopics`
  (`MindMap.summaryOwner`, `MapDocument.isSummary`). Layout (`_reserveSummary`): Format wie eine
  Anmerkung (Familie Callout: Füllung `#F4F3EB`, Linie `#C4A224`, Unterzweige als Linie 9 pt),
  hinter der Klammerspitze, 7 px über deren Mitte, gehört zur Hülle des Zweigs; kurze Linie von der
  Spitze. Klammern bei 400 % vermessen (`summaryBracket`/`summaryBracketTip`): 7 px neben dem
  Teilbaum, ±2 px hoch; `SummaryElbow` = eckig mit Stiel, `SummaryShearedElbow` = Winkel,
  `SummaryArc` = geschweift, `SummaryCurve` = einfacher Bogen. Einfügen → „Zusammenfassung"
  (`insert.summary`, legt sonst eine geschweifte Klammer an); Enter an der Zusammenfassung =
  Unterzweig; Löschen des Zweigs nimmt Umrandung, Zusammenfassung und deren Verbindungen mit.
- **Verbindungsenden** dürfen Umrandungen (Hülle bzw. Klammer) und Beschriftungen sein
  (`Relationship.labelId` = OId des Beschriftungs-Zweigs, Kasten um die Kurvenmitte); das Layout
  rechnet Umrandungen vor den Verbindungen und Verbindungen an Beschriftungen zuletzt.
- **Kommentare** (`ap:Comments/ap:Comment Text DateTime AuthorName AuthorEmail`, Referenz:
  Register „Überprüfen") – `Topic.comments`, keine Fäden: „Antworten" legt „@Name: …" an.
  Feature `lib/features/review/`: Register „Kommentare" (Lesen, Schreiben, Antworten, Ändern,
  Löschen, vorher/weiter), Befehle Neuer Kommentar (Strg+F11), Kommentare entfernen,
  Vorheriger/Nächster Kommentar; Name `CommentAuthor` (SharedPreferences, Standard Anmeldename).
  Auf der Map Sprechblase rechts neben der Form (`TopicIndicator.comment`, Klick öffnet das Register).
  **Nicht gebaut:** „Überarbeitung starten/beenden" (Änderungen nachverfolgen, `ap:ReviewGroup`,
  Präfixe/Farben je Prüfer) – die Daten bleiben erhalten.
- **Eigene Symbole**: in `Topic.icons` bzw. der Markierungsliste als `custom:<IconSignature>`
  (`customIconKey`), Bilddaten in `MindMap.customIcons`. Datei wie die Referenz: `ap:Icon
  xsi:type="ap:CustomIcon"` + `ap:CustomIconImageData Index` mit `mmarch://ico/<CRC32>-0000-…​.ico`
  (Signatur = CRC-32 der Bytes little endian + 12 Nullbytes, Eintrag = die Bilddaten), Legende
  `ap:CustomIconMarker` (`OneCustomIcon`, `CustomIconImageData` ohne Index). Gezeichnet über
  `CustomIcons` (`lib/design/icons/custom_icons.dart`, dekodiert asynchron, `revision` lässt neu
  zeichnen; `StockIcons.paint` leitet `custom:` dorthin, Vektor-Export übernimmt die Bytes).
  Einfügen → „Eigenes Symbol …" bzw. Knopf im Register Markierungen: Bild (≤ 32 px, sonst
  verkleinert) → Gruppe „Eigene Symbole" (mehrere je Zweig) und an die Auswahl.
- **Zweig-Rahmen** (`Topic.Frame` per COM) zeichnet die Referenz 17 nur in der Sitzung – er wird
  nicht in die .mmap geschrieben (XSD 17 kennt ihn nicht) und daher nicht nachgebaut.

### Ansichten (`lib/features/views`, `outline`, `filter`, `search`, `present`)
- **Ansichts-Registry** `ws.views` (`view_registry.dart`): `register(DocumentView)` für
  Dokumentansichten (eingebaut: Map; Gliederung = `outline`; `DocumentView.withMap` statt
  `builder` = Ansicht bekommt die fertige Map-Fläche, z. B. Gantt unter der Map), `registerOverlay(ViewOverlay)`
  für schwebende Leisten oben (Slots `topStart`/`topCenter`/`topEnd`, mit `listenable`),
  `registerStatusItem`. Die Shell ruft nur `ws.views.buildBody(…)` / `buildStatusItems(…)`.
  Jede Map merkt sich ihre Ansicht (`activate(tab, id)`).
- **Hooks an der Fläche** (`MapCanvasController`): `projection` (Map, die gelayoutet wird),
  `opacityOf` (Abblenden), `overlays` (Treffer-Markierungen), `invalidateLayout()`.
  `MapViewState.of(tab)` setzt sie: Filter + „Zweig allein einblenden" über
  `projectMap()` (Stellvertreter-Themen mit gleicher ID, Werte geteilt – Befehle gehen per ID
  an das echte Thema), Drill-down-Stapel mit Brotkrumen.
- **Filter = Filterzustand des Formats**: `Topic.hidden`/`Topic.faded` ⇔
  `ap:TopicViewGroup/ap:Visibility Hidden/Faded` (Reader/Writer, verlustfrei; 8 Packlisten
  wurden in der Referenz gefiltert gespeichert). Ausgeblendet = samt Unterzweigen. Kriterien
  (`TopicFilter`: Symbole, Tags, Priorität, Fortschritt, Fälligkeit, Ressourcen, Text;
  innerhalb Gruppe ODER, zwischen Gruppen UND/ODER) sind Sitzungszustand
  (`FilterController.of(tab)`); Anwenden/Entfernen = ein Undo-Schritt. Modi wie Referenz 24:
  Nur Treffer (Weg bleibt) · Abblenden · Treffer ausblenden. Filterleiste oben + Register
  „Filter" + Statusleisten-Hinweis.
- **Suche** (`MapSearchController.of(tab)`): Zweigtext/Notizen (nur Textknoten)/Tags,
  Groß/Klein, ganze Wörter; Treffer nach dem Tippen nur vorgemerkt, Enter/F3 springt (klappt
  auf, verlässt Drill-down). Ersetzen einzeln/alle = je ein Undo-Schritt.
- **Präsentation** (`startPresentation`): eigene `MapCanvasController`-Instanz ohne Raster,
  alle Zweige aufgeklappt (Projektion, Dokument bleibt unverändert), Folien = Übersicht +
  Hauptzweige + Unterzweige mit Kindern (bis Tiefe 3), Kamerafahrt van Wijk/Nuij.
  Vollbild: Windows nur das Fenster des eigenen Prozesses (win32), Android/iOS Immersive.
- **Rechtschreibung**: Windows-Spell-Checking-API per FFI (`win32`-Paket, keine Assets),
  Wort falsch nur wenn in keiner aktiven Sprache bekannt; eigenes Wörterbuch in
  SharedPreferences (Windows-Benutzerwörterbuch bleibt unberührt). Inline-Editor der Map über
  `MapCanvas.editorSpellCheck`/`editorContextMenu`, Gliederung direkt. **Linux**: Hunspell der
  Distribution per FFI (`hunspell_backend.dart`: `libhunspell-1.7.so.0`, `/usr/share/hunspell/
  de_DE|en_US|en_GB`, ISO-8859-1 oder UTF-8; ein Wörterbuch wird erst geladen, wenn seine Sprache
  prüft – en-GB also nur ohne en-US), Wortzerlegung + Dopplungen in `WordSpellBackend`
  (keine Zahlen/Adressen/Dateinamen); fehlt Hunspell, keine Prüfung. Geprüft im Ubuntu-24.04-
  Container: `tool/linux/hunspell_check.sh`. **Web**: der Browser prüft das Eingabefeld
  (`browser_spell.dart`: `spellcheck`/`lang` beim Fokus, Kontextmenü des Browsers nur solange ein
  Editor den Fokus hat – dort stehen die Vorschläge). F7 (ganze Map) nur mit eigener Engine.
- Kürzel: Strg+Umschalt+M/O Map/Gliederung, F3 Zweig fokussieren (im Suchfeld: F3/Enter
  nächster, Umschalt+F3/Umschalt+Enter voriger Treffer), F4 Zweig allein/andere einblenden,
  Strg+F/Strg+G Suchen, Strg+H Ersetzen, F7 Rechtschreibung, Strg+Umschalt+L Filter,
  Alt+Strg+Umschalt+A Filter entfernen, Umschalt+F9 bzw. F8 Präsentation (Esc beendet).

### Ansichten 2 (`feat/ansichten2`, Welle 3): Filter, Auswahl, Fenster, Folien, Analyse
Format siehe §3 „Ansichtsdaten". Alles hängt über `registerViewFeatures` (ruft
`registerSelectFeature`, `registerAnalysisFeature`) an der Registry.
- **Power-Filter** (`filter/criteria_editor.dart`, geteilt mit der Power-Auswahl): zusätzlich
  Aufgabeninfo (Start/Ende mit den Datumsfiltern der Referenz 17 inkl. „Datum auswählen …",
  Dauer größer/kleiner/gleich, Meilenstein, Überfällig) und weitere Eigenschaften (Links, Notizen,
  Angehängte Dateien; Einer/Aller). Zeiträume `filter/query_dates.dart` (Woche Mo–So, Werktag 8 h).
  Erstellt/Geändert und „hat Bild" gibt es in Referenz 17 nicht (Zweige haben keine Zeitstempel,
  „Info überarbeiten" betrifft Kommentare/Änderungsverfolgung) – bewusst nicht gebaut.
  Sofort-Filter wie Einblenden ▾ der Referenz (Nicht gestartet, In Bearbeitung, Heute/Morgen/Nächste
  Woche fällig, Meilensteine) in der Palette.
- **Gespeicherte Abfragen** (`filter/saved_queries.dart`): Knopf „Gespeicherte Abfragen ▾" im
  Filter-Register und in der Power-Auswahl (anwenden, „Abfrage speichern …" mit Ersetzen-Frage,
  „… verwalten" = umbenennen/löschen); `TopicFilter.toQuery/loadQuery`; Areole-Extras ohne
  Gegenstück („ohne Priorität/Fortschritt") entfallen beim Speichern, Unbekanntes der Datei
  (Gefährdet, kritischer Pfad, Farb-Markierungen, Überarbeitung) bleibt erhalten.
- **Filter ignorieren** (`toggleIgnoreFilters`, Befehl `filter.ignore` im Kontextmenü): Zweig und
  Weg dorthin bleiben bei Filtern und „Ausgewählte ausblenden" sichtbar, nie abgeblendet.
- **Suchen/Auswählen** (`select/`; Unterzweige = Umschalt+F3 aus `features/input`): „Alles
  suchen" (Knopf in der Suchleiste, `MapSearchController.selectAllHits`, klappt auf), Zweige
  derselben Ebene, Auswahl umkehren, Spezialauswahl (Standardzweige /
  Anmerkungen, ganze Map oder gewählter Zweig), Power-Auswahl (übereinstimmend / nicht). Ausgewählt
  wird nur Sichtbares. Verbindungen/Umrandungen lassen sich nur einzeln wählen (`StructureState`).
- **Ein-/Ausblenden** (`views/element_visibility.dart`): Dialog mit den 18 Klassen der Referenz
  (Zweigelemente/Map-Objekte, „Auf Vorgabe zurücksetzen"), Palettenschalter `view.element.*`,
  Statusleiste „Ein-/Ausblenden ist aktiv". Wirkt über `projectMap(elements:)` nur auf die
  Map-Fläche (nicht Gliederung/Planung, wie die Referenz); Klassen, die Areole nicht zeichnet
  (Gruppennamen für Tags, Revisionsnummer, Hauptzweig-Anschlusspunkte), werden nur gespeichert. Die Projektion kopiert
  jetzt **alle** Darstellungsfelder (vorher fehlten u. a. Nummerierung, frei positionierte
  Hauptzweige, Breite, Design der Map, wenn ein Filter aktiv war).
- **Map-Statistik** (`views/map_statistics.dart`, `view.statistics`): Zweige (Hauptzweige,
  Unterzweige, Anmerkungen, freie Anmerkungen), Wörter, Links, Notizen, Bilder, Anhänge,
  Verbindungen, Umrandungen, Aufgaben.
- **Fenster teilen** (`views/split_view.dart`, `ViewRegistry.bodyWrappers`): übereinander/
  nebeneinander (Handy immer übereinander), Trennbalken ziehbar, zweiter Bereich = eigene
  Map-Fläche (eigener Zoom/Ausschnitt) oder andere Ansicht (Gliederung …). Auswahl ist geteilt
  (Abweichung: die Referenz hat je Bereich eine eigene Auswahl); der Inline-Editor erscheint nur im
  zuletzt angeklickten Bereich (`MapCanvasController.showsEditor`).
- **Mini-Ansicht** (`views/mini_view.dart`, `view.miniView`): schwebendes Fenster unten links mit
  vereinfachter Map (`views/map_thumbnail.dart`) und blauem Sichtrahmen; Klicken/Ziehen
  verschiebt, zuklappbar. Sitzungszustand (`ShowMiniView` der Datei bleibt nur erhalten).
- **Folien** (`present/slides_view.dart`, `slide_actions.dart`): Dokumentansicht „Folien" (links
  Miniaturen, ziehen = Reihenfolge, Rechtsklick = umbenennen/löschen; rechts die Folie als
  Map-Ausschnitt ihres Zweigs), „Folie von Zweig erstellen" (Kontextmenü, Name = Zweigtext wie die
  Referenz), „Folien automatisch erstellen" (Hauptthema + Hauptzweige), „Alle Folien löschen".
  „Präsentation abspielen" zeigt die eigenen Folien, sonst die automatischen
  (`slidesFromMap`). Folien-Symbol an Zweigen mit Folie (Overlay in `MapViewState`). Nicht gebaut:
  eigener Zuklapp-Zustand je Folie, Seitenumrandung lösen/anpassen, Folien drucken.
- **Analyseansicht** (`analysis/`): Dokumentansicht „Analyse" – Register je Ansicht, Neu aus
  Vorlage (Zeitmanagement, Aufwand contra Auswirkung, SWOT, Ideenauswertung, Risiko contra
  Belohnung), Konfigurieren (Typ Quadranten/Bänder/2 Achsen, Achsen, Bereiche, Markierung je
  Bereich), Unsortierte Zweige (+ Auswahl hinzufügen), Kärtchen ziehen, Entf = zurück in die Liste,
  „Markierungen anwenden" (Symbol/Priorität/Fortschritt des Bereichs; Bereichsberechnung wie
  `CalcPriority` des Add-ins, Bänder aus `analyticslevel`). Nicht gebaut: Bandgrenzen ziehen,
  Vorlagen verwalten, Diagramm als Bild kopieren.
- Tests: `test/features/ansichten2_test.dart` (Logik), `ansichten2_widget_test.dart` (Bedienung),
  `test/format/mmap_views_test.dart` (.mmap-Runden mit Referenz-Fixtures); Screenshots
  `flutter test test/shots/ansichten2_shots_test.dart --dart-define=SHOTS=true` →
  `build/shots/ansichten2/`.

### Planung (`lib/features/planning`)
- Einstieg `registerPlanningFeature(ws)`: Ansichten über `ws.views` – `gantt` (Strg+Alt+G,
  `DocumentView.withMap` = geteilte Ansicht mit der Map-Fläche der Shell), `schedule` (Zeitplan),
  `kanban`, `tasks` (Aufgabenliste); Befehle `view.mode.*`, `view.gantt.alone`,
  `task.dependency.{finishToStart,…}` (zwei gewählte Zweige, erster = Vorgänger),
  `task.dependency.remove`. Zustand je Map (Zoom, Teilung, Gruppierung …) in `PlanningState.of(tab)`
  (Sitzung, nicht in der Datei).
- Daten nur aus der projizierten Map (`MapViewState.projected`: Filter/Drill-down gelten),
  Änderungen nur über `plan_actions.dart` (je ein Undo-Schritt, per ID am echten Thema).
  `plan_model.dart` (reines Dart): `taskSpan` (Start+Fällig, sonst Datum ± Dauer in Werktagen,
  Meilenstein = 1 Tag), `ganttRows` (Zweige mit Terminen + Zwischenzweige, Sammelbalken,
  eingeklappt = `Topic.collapsed`, also synchron mit der Map), `kanbanColumns`,
  `scheduleBuckets`, `resourceLoads`. Datum/KW/Werktage: `plan_dates.dart`
  (`PlanningClock.now` für Tests); Tages-Hilfen, OLE-Datum und deutsche Monats-/Wochentagsnamen
  liegen in `model/day_math.dart` (re-exportiert von `plan_dates.dart`).
- **Die Referenz rechnet beim Öffnen Fällig = Start + `DurationMinutes` (Werktage × Arbeitsstunden des Map-Kalenders) neu**
  und plant Abhängigkeiten nach (per COM geprüft). Ohne Dauer wird jede Aufgabe ein
  Ein-Tages-Termin! Deshalb schreibt jede Terminänderung der Planung die Dauer mit,
  Verschieben behält die Werktage (Ende folgt über Wochenenden) und die Uhrzeit der Datei
  (Fällig oft 08:00). Eine geänderte Aufgabe rückt hinter ihre Vorgänger, Nachfolger rücken
  nach hinten nach (Ende→Anfang: nächster Werktag), Zyklen werden abgelehnt.
  Das Register „Aufgabe" (`task_actions.dart`) hält Start/Fällig/Dauer ebenso stimmig
  (`lib/model/task_schedule.dart`), und der Writer schreibt bei jeder geänderten Aufgabe
  mit Start + Fällig die passende Dauer (Abnahme 2026-11-02).
- **Abhängigkeit im Format** (per COM aus Referenz 17.1 gewonnen, Fixture
  `test/planning/fixtures/abhaengigkeiten_ref17.mmap`): `ap:Relationship` mit erstem Kind
  `cor:Custom Uri="http://schemas.iaresearch.com/PTMAddin" cst0:DependencyType="FinishToStart|
  StartToStart|FinishToFinish|StartToFinish"`, ConnectionGroup 0 = Vorgänger, dazu ein leeres
  Symbol-Thema in `ap:FloatingTopics` mit `cor:Custom … DependencyIcon="TRUE"` (kein Label).
  Modell `Relationship.dependency` (`TaskDependency`), gelesen/gepatcht in `mmap_structure.dart`
  (`readTaskDependency`/`patchTaskDependency`). Entfernen löscht die Verbindung samt Symbol.
  Referenz-Gegenprobe: `tool/ref_planning_check.ps1`.
- Gantt-Bedienung: Balken ziehen (Mehrfachauswahl/Sammelbalken ziehen mit), Rand ziehen,
  Kreis am Balkenende auf anderen Balken = Abhängigkeit, Zeile ohne Termin aufziehen
  („Ohne Termin"), Pfeil klicken + Entf, Rechtsklick-Menüs, Umschalt/Strg+Mausrad.
  Zeitplan/Kanban: Karten per Drag & Drop (Handy: lange drücken).
- **Map-Kalender** (`model/map_calendar.dart`, Dialog `planning/calendar_dialog.dart`, Befehl
  Aufgaben → „Map-Kalender …", Link im Register „Aufgabe"): Werktage Mo–So, Arbeitsstunden 1–24,
  Feiertage; „Deutsche Feiertage vorschlagen" je Bundesland (`german_holidays.dart`, Ostern nach
  Gauß, Stand 2026). Datei (per COM gewonnen, Fixture `kalender_ref17.mmap`): am Hauptthema im
  `cor:Custom` der Aufgabenplanung `cst0:Calendar="0111110;46380.000000"` (7 Ziffern Sonntag …
  Samstag, dann je Feiertag OLE-Datum) + `cst0:WorkHours="6"`; ohne Attribute = Standard (Mo–Fr,
  8 h). `map.workCalendar` überall statt fester Mo–Fr/8 h (`task_schedule.dart`, `plan_dates.dart`,
  `PlanSpan.calendar`, Aufgabeninfo-Karte, Register, MCP). **Fällig = Start + Dauer in
  Arbeitsstunden** wie die Referenz: je Werktag `workHours` Stunden, die Uhrzeit von Fällig sind
  die am letzten Tag gearbeiteten Stunden (8 h-Tag → 08:00; 9 h bei 6-h-Tagen → 2. Tag 03:00);
  Start an freiem Tag rückt auf den nächsten Werktag (Vorziehen im Gantt: auf den vorigen).
  „Übernehmen" = `setMapCalendar` (ein Undo-Schritt) + `syncTasksToCalendar` + `rescheduleAll`
  (wie „Aufgaben mit Map-Kalender synchronisieren" der Referenz).
- **Aufrollen** („Aufgabeninfo bis hierhin aufrollen", Befehl `task.rollupHere`, Schalter im Register
  „Aufgabe"): `TaskInfo.rollup` = `cor:Custom Uri="http://schemas.iaresearch.com/JCVGantt"
  cst0:Filtered="FALSE" cst0:AlreadyDefined="TRUE"` am Zweig (ohne `Filtered` kein Aufrollen-Zweig,
  per COM geprüft), alle Zweige darunter `AlreadyDefined="TRUE"`; `TaskInfo.computed` =
  `…ReadOnly="true"` + `DurationUnit`/`EffortUnit` Minute. `applyTaskRollups` (`task_rollup.dart`,
  nach jeder Revision über `_RollupWatcher`) rechnet wie die Referenz: Start/Fällig = früheste/
  späteste Termine (Fällig = Start + Dauer), Dauer = Arbeitsminuten dazwischen, Fortschritt nach
  Dauer gewichtet (nur Unterzweige mit Fortschritt), Aufwand = Summe (ohne Aufwand zählt die Dauer),
  Zwischenzweige ebenso; Unterzweige ohne Start zählen für die Termine nicht (nur für den
  Fortschritt); berechnete Werte sind im Register/Gantt schreibgeschützt; Ausschalten
  löscht sie (Fixture `aufrollen_ref17.mmap`). Status-Füllfarben der Referenz (rot/grün) schreibt
  Areole nicht (die Referenz setzt sie selbst).
- **Ressourcen** (`resource_model.dart`, `resource_actions.dart`, Dialog `resource_dialog.dart`,
  Befehl Aufgaben → „Ressourcen verwalten …", Knopf in der Aufgabenliste): anlegen, umbenennen
  (auf vorhandenen Namen = zusammenführen, Belastungen addieren), duplizieren, entfernen, der
  Auswahl zuweisen, Verfügbarkeit h/Woche (`NamedMarkerDef.availability` ⇔
  `ap:TaskResourceMarker/ap:ResourceAvailability AvailabilityUnit=…Week Availability="20"
  AvailabilityLoad="100"`), Belastung je Aufgabe (`TaskInfo.resourceLoads` ⇔
  `ap:Task ResourcesLoad="100,50"` parallel zu `Resources`). Auslastung wie die Hilfe der Referenz:
  Bedarf = Dauer in der Woche/am Tag × Belastung, Woche / Verfügbarkeit, Tag / Arbeitsstunden;
  „Überausgelastete Wochen anzeigen" färbt Wochen im Gantt. `Resources` liest Semikolon, sonst Komma
  (so schreibt die Referenz per COM).
- **Gantt ausgeben** (`gantt/gantt_export.dart`, Dialog `gantt_print_dialog.dart`): `GanttSheet`
  = Titel + Aufgabenliste + Zeitachse mit den Malern der Ansicht (Text über `paintText`) → PNG,
  SVG (Vektorszene), PDF (Seiten in der Breite eingepasst, Zeilen auf Seiten verteilt, Kopf je
  Seite); Bereich alle/ausgewählte/Zeitraum wie die Referenz. Befehle Datei → „Gantt-Diagramm
  drucken …", Export → „Gantt-Diagramm exportieren …", Ansicht → „Gantt-Diagramm kopieren"
  (PNG in die Zwischenablage, `debugGanttClipboard` für Tests). **Lage** `PlanningState.dock`
  (unten/oben/links/rechts, Befehle `view.gantt.dock.*`, Menü in der Gantt-Leiste), Teiler ziehbar.
- Referenz-Gegenprobe `tool/ref_calendar_check.ps1` (Kalender, Termine, Aufrollen, Verfügbarkeit,
  Belastung; Areole → Referenz → Areole), Erzeuger `test/planning/ref_calendar_export_test.dart`.
- Tests `test/planning/*`, Screenshots `flutter test test/planning/planning_shots_test.dart
  --dart-define=SHOTS=true` → `build/shots/planung_*.png`, neue Teile
  `test/planning/planung2_widgets_test.dart --dart-define=SHOTS=true` → `build/shots/planung2_*.png`.
### Extras der Referenz (`lib/features/{formulas,brainstorm,library,index}`)
- **Berechnungen** (`formulas/`): `Topic.formulas` (Modell, Reader/Writer patchen
  `ap:TopicFormulas` + `IsFormulaTarget`). `FormulaEngine` parst Formeltext des Formats und deutsche
  Eingabe (SUMME, MITTELWERT, ANZAHL, Nachfolger, Untergeordnet …, `;`/`,`, Dezimalkomma),
  wertet mit Zirkelbezug-Erkennung aus (ausgeblendete Zweige zählen nicht, wie in der Referenz);
  `recalculate(map)` schreibt Ergebnisse in die Ziel-Eigenschaften. `FormulaWatcher` je Tab
  rechnet nach jeder Revision neu. Aktionen (`FormulaActions`, je ein Undo-Schritt):
  `setFormula`, `removeFormula`, `applyBranchRollup` (Packliste: jede Ebene
  `[Gewicht]=SUM(Children[Gewicht])`), `setInputValue`. Register „Rechnen" (AutoCalc/Formel,
  Vorschau, „Wert eintragen"), Befehle unter Einfügen → „Zweigdaten".
- **Eigenschaften-Tabelle am Zweig**: `layout/property_card.dart` (Zeilen, deutsche Zahlen),
  `TopicContent.propertyCardRect/propertyNameWidth`, gezeichnet von
  `canvas/property_card_painter.dart` und im Vektor-Export (`scene_builder`); berechnete Werte
  fett mit „ƒ".
- **Lange Texte** (`index/long_text.dart`): `LayoutEngine.maxTextLines` (Standard 4 in der App,
  aus in Exporten) kürzt mit „…" (`TopicContent.displayText`), `fullTextId` = gerade bearbeiteter
  Zweig voll. Hover-Karte als Flächen-Ebene (Handy: gewählter Zweig). Schalter Ansicht →
  „Lange Zweigtexte kürzen".
- **Brainstorming** (`brainstorm/`): `BrainstormMode.of(tab)`; Ideen = freie Anmerkungen mit
  `${kUrn}Lightbulb` in einer Wolke unter der Map, Gruppen = freie Anmerkungen mit Ideen als
  Unterzweigen, 3 Schritte wie die Referenz (Herausforderung → Hauptthema, Ideen, Einsortieren: Gruppen als
  Hauptzweige, Symbole entfernen), Timer, Impulsfragen. Eingabeleiste + ziehbare Ideen-Kärtchen.
- **Ziehen von außen auf die Map** (`brainstorm/canvas_drop.dart`): `CanvasDrop.topics(ids)`
  (nutzt `startDrag/updateDrag/finishDrag` der Fläche) oder `CanvasDrop.insert(fn)`
  (Vorschau über `computeDrop`); Draggables mit `pointerDragAnchorStrategy`.
- **Map-Teile** (`library/`): `MapPartLibrary` liest Map-Teile der Referenz 17 aus
  `%LOCALAPPDATA%\<refLibraryPath>\<Sprache>\Map Parts` (ohne SharePoint/
  Excel/Dateiexplorer) und eigene aus `<AppSupport>/Map-Teile/<Kategorie>`; `insert` kopiert mit
  neuen IDs samt Bins, Umrandungen, Verbindungen; `save` schreibt `.mmmp` (nie überschreiben,
  Vorschau gerendert). Schwebende Galerie (Einfügen → „Map-Teile …"), Klick = Unterzweig, Ziehen
  = an die Stelle; „Als Map-Teil speichern …" im Kontextmenü.
- **Zweig-Vorschläge** (`library/branch_suggestions.dart`, `suggestions_view.dart`): Index
  „Elternname → Unterzweige" über die anderen `.mmap` im Ordner (nur lesen, Isolate, Cache nach
  Änderungszeit); Leiste unter der Map beim einzeln gewählten Zweig, „+ Text"/„Alle" = Undo-
  Schritt. Ansicht → „Zweig-Vorschläge aus früheren Maps".
- **Index** (`index/map_index.dart`, `index_view.dart`): Dokumentansicht „Index" (Zweige A–Z nach
  DIN 5007, Tags, Ressourcen, Markierungen, Elemente; Suche, Buchstabenleiste; Klick springt,
  klappt auf). **Verknüpfte Maps** (`linked_maps*.dart`): Ansicht mit Vorschau-Kacheln (1./2./
  alle Ebenen, fehlende Dateien markiert). Links auf `.mmap` (auch `datei.mmap#xpointer(…)`)
  öffnen per `ContentActions.mapLinkOpener` in Areole; „Zurück zu …" oben links
  (`MapNavigation`).
- Tests `test/extras/*` (+ `extras_shots_test.dart` → `build/shots/extras_*.png`),
  Referenz-Gegenprobe `tool/ref_check_extras.ps1` (Formeln, Ideen, Map-Teil, XSD).

### Tests & Screenshots
- **Abnahme** (`test/acceptance/`): `packlisten_shell_test` (alle Packlisten in der Shell,
  Desktop + Handy, Kollisionen, Einpassen), `user_flow_test` (Bedien-Durchläufe,
  Missgeschicke, 2 000 Zweige), `abnahme_regression_test` (je Befund), `ref_gesamt_test`
  + `tool/ref_check_gesamt.ps1` (Gesamtabnahme per COM). Hilfen:
  `test/support/layout_checks.dart` (`layoutCollisions`), `shot_capture.dart`.
- `flutter test --concurrency=2` (Layout-, Dokument-, Navigations-, Canvas- und Shell-Tests;
  Fonts echt geladen über `test/support/test_fonts.dart`).
- Export: `test/render/export_parity_test.dart` (Fläche = Szene, mit `SHOTS` Bilder
  `build/shots/export_parity_*.png`: Fläche | Szene | Abweichung rot), `test/export/pdf_fonts_test.dart`
  (Segoe UI eingebettet, Umlaute, Fallback), `test/shots/export_shots_test.dart`
  (`--dart-define=SHOTS=true --dart-define=EXPORT_SRC=<Ordner mit KOPIEN>` → PNG/SVG/PDF nach
  `build/shots/export/`, dazu `alles_referenz.mmap` für `tool/ref_render.ps1`;
  Montage Referenz | PNG | PDF: `python tool/export_vergleich.py` → `build/shots/export_vergleich/`).
- Screenshots: `flutter test test/shots --dart-define=SHOTS=true` → `build/shots/*.png`
  (Map/Baum/Organigramm/Zeitleiste + Startseite, hell/dunkel, 1440×900 und 390×844).
- Struktur: `test/structure/*` (Layout, Befehle mit .mmap-Runde, Bedienung),
  `test/format/mmap_structure_test.dart`; Screenshots `test/shots/structure_shots_test.dart`
  (Verbindung, Umrandungen, Anmerkungen, Format-Register, Design-Galerie, alle Designs).

## 6. Installation & Datei-Integration (Windows)

**Installer `Areole-Setup-<v>.exe`** (Inno Setup, Haupt-Download der Website; Recherche
`docs/recherche/windows_installer.md`):
- Bau: `powershell -ExecutionPolicy Bypass -File tool\build_installer.ps1` (`-SkipBuild` =
  vorhandener Release-Build, sonst `flutter build windows` unter der Build-Sperre) →
  `build\installer\Areole-Setup-<v>.exe` (~15 MB, Version/Icon aus pubspec bzw. `app_icon.ico`).
  Skript `tool/installer/areole.iss`; **AppId `{E87AA876-4913-48C1-B65E-DABDC5116CB4}` nie ändern**.
- **Inno Setup 6.7.4 portabel** unter `P:\programs\innosetup` (`ISCC.exe`, keine Registry, kein
  Uninstaller). Neu aufsetzen: `innosetup-6.7.x.exe` von jrsoftware.org (Link zeigt auf GitHub
  `jrsoftware/issrc`), SHA-256 mit dem `digest` des GitHub-Release vergleichen
  (`gh api repos/jrsoftware/issrc/releases/tags/is-6_7_4`), Authenticode „Pyrsys B.V." prüfen, dann
  `innosetup-6.7.x.exe /PORTABLE=1 /CURRENTUSER /VERYSILENT /SUPPRESSMSGBOXES /NOICONS /DIR="P:\programs\innosetup"`.
- Verhalten: pro Benutzer ohne Admin nach `%LOCALAPPDATA%\Programs\Areole`, deutsche Oberfläche,
  Startmenü „Areole Mindmap" mit AUMID `INTSODE.AreoleMindmap`, Desktop-Verknüpfung als Häkchen
  (Standard aus), „Apps & Features" = `HKCU\…\Uninstall\{AppId}_is1`, „Öffnen mit" mit denselben
  Schlüsseln wie das Skript (Standard-App von `.mmap` bleibt). **Laufende Areole:** kein Restart
  Manager (`CloseApplications=no`); Prüfung über den Mutex `Local\IntsodeAreoleMindmap`, Frage
  „Areole jetzt schließen?" – nur bei „Ja" `WM_CLOSE` an `AREOLE_MINDMAP_WINDOW` (Areole fragt
  selbst nach „Speichern?"), 60 s warten, sonst Abbruch mit Hinweis. Still (`/SUPPRESSMSGBOXES`) gilt
  „Nein" → Abbruch (Exit 7, Deinstallation Exit 1), nie ungefragt schließen.
- **Übernahme der Skript-Installation:** gleicher Ordner/Registry, löscht `HKCU\…\Uninstall\Areole`
  und `uninstall_windows.ps1` (kein doppelter Eintrag), Einstellungen/Sicherungen in
  `%APPDATA%\INTSODE\Areole Mindmap` bleiben. Deinstaller fragt, ob die gelöscht werden (Standard
  Nein); `HKCU\Software\INTSODE\Areole` (Fensterposition) wird entfernt. Umgekehrt erkennt
  `install_windows.ps1` den Installer-Eintrag: es aktualisiert nur Dateien + `DisplayVersion`,
  lässt `unins000.*` stehen und legt keinen eigenen Eintrag an; `uninstall_windows.ps1` löscht
  beide Einträge.
- **VC++-Laufzeit** (`msvcp140.dll`, `vcruntime140.dll`, `vcruntime140_1.dll`): `areole.exe` und
  die Plugin-DLLs importieren sie, ein frisches Windows hat sie nicht. Sie liegen app-lokal neben
  `areole.exe` – im Installer, im ZIP und bei `install_windows.ps1` aus dem Repo. Quelle (nicht im
  Git, bei jedem Bau neu): neuester `C:\Program Files\Microsoft Visual Studio\<Jahr>\<Edition>\VC\Redist\MSVC\<ver>\x64\Microsoft.VC14*.CRT\`
  (2026-11: 2022 Community 14.44.35112), Override `$env:AREOLE_VC_DIR`; Logik in
  `tool/installer/vc_runtime.ps1`. `build_installer.ps1` prüft per `dumpbin /dependents` alle
  DLLs: jede Abhängigkeit muss neben `areole.exe` liegen oder zu Windows gehören (VC-DLLs zählen
  nie als System). Einzige Ausnahme: `dartjni.dll` (FFI-Plugin `jni`, nur Android) importiert
  `jvm.dll`, wird unter Windows aber nie geladen. UCRT (`api-ms-win-crt-*`) ist ab Windows 10 da.
- **Signatur:** vorerst unsigniert (SmartScreen „Weitere Informationen → Trotzdem ausführen",
  Smart App Control blockiert). Haken in `areole.iss` (`SignTool`/`SignedUninstaller`, Flag
  `signonce`) auskommentiert vorbereitet, Optionen siehe Recherche §4.
- **Test** (nur umgelenkte Ziele): `tool\installer\test_installer.ps1` bzw.
  `test/tool/inno_installer_test.dart` – baut die **Testfassung** (`/DTestRoot=<tmp>`: eigene AppId
  `{2A558363-…}`, Name „Areole Mindmap (Installer-Test)", Mutex `…InstallerTest`, Registry unter
  `HKCU\Software\AreoleInstallerTestInno`, Startmenü/Desktop/Nutzerdaten unter `<tmp>`), legt
  erst eine Skript-Installation dorthin, dann `/VERYSILENT /CURRENTUSER /DIR=<tmp>`: Übernahme,
  Registry, AUMID, VC-DLLs, laufende Areole (Test-Mutex → Abbruch ohne Schließen), Update mit
  `/TASKS=desktopicon`, stille Deinstallation (Nutzerdaten bleiben), und vergleicht vorher/nachher
  den Stand der echten Installation. Einziger echter Rest während des Laufs: der Test-Eintrag
  unter „Apps & Features" (am Ende entfernt). Den interaktiven Assistenten nie auf Görans
  Bildschirm starten (Fenster drängt sich vor).

**Skript-Installation (Entwickler) / aktualisieren** (ohne Admin, alles HKCU):
`powershell -ExecutionPolicy Bypass -File tool\install_windows.ps1`
(`-SkipBuild` = vorhandenen Release-Build nehmen, `-WhatIf` = Trockenlauf). Das Skript baut unter
der Build-Sperre `P:\tmp\areole-heavy.lock`, beendet eine laufende Areole aus dem Programmordner,
kopiert `build\windows\x64\runner\Release\*` nach `%LOCALAPPDATA%\Programs\Areole`, legt die
Startmenü-Verknüpfung „Areole Mindmap" (AppUserModelID `INTSODE.AreoleMindmap`, gleiche ID setzt
`areole.exe` → Windows-Suche/Taskleiste) und den Eintrag unter „Apps & Features" an und registriert
„Öffnen mit" für `.mmap` und die weiteren Mindmap-Formate (`Classes\Areole.mmap`,
`<endung>\OpenWithProgids` für `.mmap .mmat .opml .md .xmind .mm .smmx .canvas .mmd .puml`,
`Applications\areole.exe`). **Die Standard-App für `.mmap` bleibt das Referenzprogramm**
(Doppelklick unverändert). **`.areole` gehört Areole:** `Classes\.areole` = `Areole.areole`
(Content Type `application/vnd.intsode.areole+zip`, Dateisymbol `areole.exe,1` =
`windows/runner/resources/areole_document.ico` aus `tool/icon/make_document_icon.py`).
Gleiche Listen in `uninstall_windows.ps1`, `tool/installer/areole.iss`, Android-Manifest;
`test/tool/file_types_test.dart` prüft sie gegen die Registry.
**Aus dem Download-ZIP „portabel"** (`Areole-<v>-windows-x64.zip`, gebaut von `tool/deploy_website.ps1`):
Release-Dateien + VC++-Laufzeit + `install_windows.ps1`/`uninstall_windows.ps1` + `Areole installieren.cmd` +
`LIESMICH.txt`. Liegt `areole.exe` neben dem Skript (oder `-SourceDir <ordner>`), baut das Skript
nicht, liest die Version aus `areole.exe`, kopiert die Installationshilfen nicht mit und entfernt
die Internet-Markierung (`Unblock-File`). Test: `installer_test.dart` „Aus dem entpackten ZIP".
Entfernen: „Apps & Features" oder `tool\uninstall_windows.ps1` (`-RemoveUserData` löscht auch
`%APPDATA%\INTSODE\Areole Mindmap` = Einstellungen + Sicherungen). Test mit umgelenkten Zielen:
`test/tool/installer_test.dart`.

**Windows-Runner** (`windows/runner/`): Fensterklasse `AREOLE_MINDMAP_WINDOW`, Single-Instance per
Mutex `Local\IntsodeAreoleMindmap` – ein zweiter Start schickt seine Argumente per `WM_COPYDATA`
an das laufende Fenster und beendet sich (`areole_native.cpp`). Dateien aus dem Explorer aufs
Fenster ziehen: `DragAcceptFiles` + `WM_DROPFILES` → ebenfalls `openFiles` (`flutter_window.cpp`). Kanal `areole/window`
(`lib/features/files/window_bridge.dart`): `setTitle` („<Datei>* – Areole"), `openFiles`.
Fensterposition/-größe/maximiert in `HKCU\Software\INTSODE\Areole\WindowPlacement`.
Metadaten in `Runner.rc` (ProductName „Areole Mindmap", CompanyName INTSODE, Version aus pubspec).

**App-Icon:** `tool/icon/make_icon.py ink` (Pillow) erzeugt `assets/icon/areole_icon_*.png`,
`windows/runner/resources/app_icon.ico` (16–256), Android-Launcher (adaptiv, Hintergrund Tinte),
Web-Favicon/-Icons. Motiv = Areole: Polster (Signalblau) mit strahlenden Stacheln, Knoten an den
Spitzen, auf Tinte; ≤ 24 px vereinfacht (5 dicke Stacheln). `python tool/icon/make_icon.py variants`
zeigt alle Varianten (`build/icon/`).

**Datei-Schicht ↔ UI** (`lib/features/files/`, registriert in `main()`):
- `MapFileService` setzt `MapFileHooks` (Öffnen/Speichern/Schließen/Speichern-unter-Pfad,
  `saveInPlace`, `defaultSaveExtension`), erkennt das Format am Inhalt und hält pro offener
  Datei ein `MmapFile` (.mmap: Lock, Sicherung, atomar) bzw. `FormatFile` (andere schreibbare
  Formate: Sicherung, atomar, `original`-Bytes). Nur lesbare Formate (`.mmat`/`.mmmp`) öffnen als
  neue Map. Ablauf Speichern siehe §9.
- „Speichern unter": erst Format-Dialog (`format_dialogs.dart`), dann nativer Dialog über
  `FilePicker.saveFile` – der schreibt selbst, deshalb bekommt er gleich den echten Inhalt im
  gewählten Format; danach speichert der Dienst noch einmal atomar (mit Lock bei .mmap).
- `Preview.png` beim Speichern: `renderMapPng` (`lib/render/map_image.dart`, ≤ 320×220, gleiche
  Optik wie die Fläche, ohne Auswahl). Für Exporte mit `maxSize`, `pixelRatio`, `dark`.
- Banner über der Fläche (`Workspace.canvasBanners`): fremder Lock (nur Hinweis, ausblendbar),
  „außerhalb geändert" (Prüfung bei `AppLifecycleListener.onResume`) mit „Neu laden"/„Ignorieren".
- Bilder an Zweigen: `BinImageCache` dekodiert `bin/<id>.bin` (beim Öffnen vorab), Resolver über
  `Workspace.imageResolverFor`.
- Beenden/Tab schließen mit Änderungen: „Speichern · Nicht speichern · Abbrechen" (`askUnsaved`);
  beim Beenden werden alle eigenen Locks freigegeben.
- Startseite: „Zuletzt geöffnet" (SharedPreferences) + Ordner-Kachel „Packlisten"
  (`Workspace.quickFolders`, nur wenn `D:\Allgemein\Packlisten` existiert).
- Kommandozeile: `areole.exe "<pfad>.mmap"` öffnet die Datei (`FilesFeature.openPaths`).
- Startansicht: Map immer ganz einpassen; nur auf dem Handy (< 600 px) lesbar ab Hauptthema
  (siehe §7 „Startansicht und Einpassen").
- Offsets geprüft (Vorschau der Referenz vs. eigene Darstellung): Callouts/freie Anmerkungen = mm
  relativ zur Mitte des Besitzers bzw. Zentralthemas – stimmt. `CX=±30, CY=0` an normalen Zweigen
  ist nur die Seitenmarke der Referenz und keine Position. Die Referenz reserviert im Geschwisterstapel
  Platz für Callouts (Geschwister rücken auseinander) – das Layout tut das seit `feat/struktur`
  ebenso (Anmerkungen gehören zur Hülle des Teilbaums, ohne Offset sitzen sie über dem Zweig).
  **Korrektur 2026-11-04 (per COM `GetBoundingRect`/`SetOffset` gemessen):** freie Anmerkungen
  hängen mit der **linken unteren** Ecke am Offset (nicht vertikal mittig), siehe §5 „Map-Details".

## 7. Android (und mobile Bedienung)

**Build:** App-ID/Namespace `com.intsode.areole`, Name „Areole", Launcher-Icon adaptiv aus
`tool/icon/make_icon.py` (Hintergrund Tinte), `minSdk = max(flutter.minSdkVersion, 24)`.
`flutter build apk --release` (Heavy-Lock!) → `build/app/outputs/flutter-apk/app-release.apk`.
- **Signatur:** `android/key.properties` (gitignored, `*.jks` ebenfalls) zeigt auf den Upload-Keystore
  (Alias `upload`; Ablageort, Passwort und Fingerabdruck stehen in der lokalen `CLAUDE.local.md`). Ohne
  `key.properties` signiert Release mit dem Debug-Schlüssel; `-P debugSign=true` erzwingt ihn (Test-APK). In
  einem anderen Checkout `android/key.properties` neu anlegen: `storePassword=…`, `keyPassword=…`,
  `keyAlias=upload`, `storeFile=<Pfad zum Keystore>`.
- `android/gradle.properties`: Gradle-Heap 4 GB (Speicher knapp, mehrere Agenten).
- SDK: `%LOCALAPPDATA%\Android\Sdk` (Flutter-Standard; `P:\programs\sdk` hat keine x86-Images).
  Emulator: AVD `Pixel_8_API_35` (x86_64, Google APIs). Görans Testhandy (Android 16, 1080×2340,
  Dichte 2,5; Gerät und adb-Kennung in `CLAUDE.local.md`) nur, wenn Göran es ausdrücklich freigibt:
  dann `adb install -r` der Release-APK (gleiche Signatur, Daten bleiben), Bedienen per
  `adb shell input`, Screenshots `build/shots/shot.ps1`, Testdateien nur als Kopie in
  `Download/areole_test/` und danach entfernen.

**Google Play** (Unterlagen `docs/store/`, Recherche `docs/recherche/play_store.md`):
- Version: erste Play-Version **1.0.1+2** (versionCode 2; das Website-APK 1.0.0 hat 1); aktuell **1.1.0+3**
  (2026-11-05: AAB gebaut und geprüft, Kopie `C:\Users\goeran\.playwright-mcp\areole-1.1.0-3.aab`, nicht hochgeladen;
  Website/Downloads 1.1.0 live, Snap `build/linux/packages/areole_1.1.0_amd64.snap` gebaut, nicht hochgeladen). Jeder Upload braucht einen
  höheren versionCode → `version:` in pubspec **und** `lib/features/about/app_version.dart` erhöhen (Test prüft Gleichheit).
- `flutter build appbundle --release` (Heavy-Lock!) → `build/app/outputs/bundle/release/app-release.aab`, signiert mit
  dem Upload-Schlüssel. **Play App Signing mit von Google erzeugtem App-Signaturschlüssel** (Entscheidung 2026-11-04).
  Prüfen mit bundletool (JAR nur in `%TEMP%\bundletool`, Java 22 unter `C:\Program Files\Java\jdk-22.0.2`; im PATH
  liegt Java 8): `dump config` → `PAGE_ALIGNMENT_16K`, `dump manifest` → versionCode/targetSdk 36/minSdk 24, keine
  Berechtigung außer `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`; `keytool -printcert -jarfile` → `2F:29:…:E4:98`.
  Universelle APK für den Emulator: `bundletool build-apks --mode=universal --ks=…` (Werte aus `key.properties`).
- Store-Texte `docs/store/listing/{de-DE,en-US}/*.txt` (Limits: `test/store/listing_limits_test.dart`), Formulare
  `docs/store/app_inhalte.md`, Klickfolge `docs/store/play_console_checkliste.md`, Grafiken
  `docs/store/tools/render_graphics.py`, Screenshots aus dem Emulator mit Beispiel-Maps
  (`flutter test test/store/store_maps_test.dart --dart-define=STORE=true`) – Ablauf in `docs/store/play_listing.md`.
  Der Wächtertest für Herstellernamen gilt auch für `docs/store/**` (Inhalt und Dateinamen).
- „Über Areole“ (`lib/features/about/`, Befehl `help.about` im Menü Datei, Gruppe Hilfe): Version, Links
  (`AreoleLinks`: Datenschutz, Impressum, Website), `showLicensePage`; gebündelte Lizenzen ohne pub-Paket registriert
  `registerBundledLicenses` per `LicenseRegistry` (Inter-OFL `assets/fonts/OFL-Inter.txt`, Material-Icons-Lizenz
  `assets/licenses/material_icons_LICENSE.txt` aus `flutter/bin/cache/artifacts/material_fonts/`, beide als Asset in
  pubspec). Neue gebündelte Fremd-Assets dort ergänzen.
- Launcher-Icon hat eine **Monochrom-Ebene** (`ic_launcher_monochrome.png`, Android-13-Designsymbole):
  `python tool/icon/make_icon.py monochrome` schreibt nur sie (+ `ic_launcher.xml`).
- **Android-Sicherung:** `allowBackup` mit `res/xml/data_extraction_rules.xml` (ab 12) bzw. `backup_rules.xml` (bis 11):
  nur `files/Vorlagen` und `files/Map-Teile`. Nicht gesichert: „Zuletzt geöffnet“ (SAF-URIs gelten auf neuem Gerät nicht),
  `files/backups`, `app_flutter/Eingang`, Cache. So in der Datenschutzerklärung beschrieben.
- „Neue Reise aus alter Reise“ mit per SAF geöffneten Maps (seit `feat/struktur2`): die Quelle sind die Bytes der
  offenen Map (`TripSource.isDocumentUri`), die neue Datei legt „Speichern unter“ an (`saveTripElsewhere` →
  `MapFileHooks.onPickSavePath` + `doc.save`), Test `test/mobile/new_trip_saf_test.dart`. Store-Text noch ohne.

**Dateien (Storage Access Framework)** – nativ in `MainActivity.kt`, Kanal `areole/android_files`,
Dart in `lib/features/mobile/` (`android_files.dart`, `android_file_service.dart`):
- „Öffnen …" = `ACTION_OPEN_DOCUMENT` (`*/*`, Endung prüft Dart), Start im Ordner der zuletzt
  geöffneten Datei (`EXTRA_INITIAL_URI`), Berechtigung wird **dauerhaft** übernommen →
  Speichern schreibt in **dieselbe URI** (Modus `wt`, danach Kontrolllesen der Länge).
  „Speichern unter" = `ACTION_CREATE_DOCUMENT` (MIME octet-stream, damit „x.mmap" bleibt).
  Hook dafür: `MapFileHooks.onPickOpenPath` (ohne Hook nutzt die Shell file_picker).
- **Pfad-Konvention:** Shell und `MapDocument` arbeiten mit Strings – SAF-Dateien heißen
  `content://…#/<Anzeigename>` (`SafPath`). Titel, Tabs, `isNative` und „Zuletzt geöffnet"
  funktionieren so ohne SAF-Wissen; `RecentFiles.describeLocation` zeigt den Ort
  („Interner Speicher › Download › Packlisten", „Google Drive" …) statt der URI.
- `AndroidMapFileService extends MapFileService`: SAF-Pfade selbst, lokale Pfade über die Basis.
  **Keine Lock-Dateien auf Android** (SAF kann keine Geschwisterdatei `~$<name>.~$lock` anlegen;
  `MmapFileConfig.writeLock = false`). Atomar geht nicht → vorher Sicherung im App-Speicher
  (`<appSupport>/backups`, max. 20). „Außerhalb geändert" über `COLUMN_LAST_MODIFIED` beim Zurückkehren.
- **„Öffnen mit"/Teilen** (Intent-Filter im Manifest): VIEW für den MIME-Typ des .mmap-Formats (`mmapMimeType`, Platzhalter aus
  `android/app/build.gradle.kts`), für `application/vnd.intsode.areole+zip` und die MIME-Typen von OPML/XMind/Freeplane/Markdown,
  `application/octet-stream`/`application/zip` mit Pfad `*.mmap`, `*.areole`, `*.opml`, `*.xmind`, `*.mm` …; SEND für .mmap,
  .areole, octet-stream. Der Inhalt entscheidet (`fileNameFor` gibt die Endung des erkannten Formats).
  Beschreibbare URIs → direkt bearbeiten; nur lesbare (Mail, Messenger) → Kopie in
  `<appDocuments>/Eingang/` + Hinweis. ZIP mit `Document.xml` ohne Endung → `.mmap`; Fremdes wird
  freundlich abgelehnt. Berechtigungen, die weder offen noch „zuletzt" sind, gibt die App beim Start frei.
- **Automatisch speichern**, wenn die App in den Hintergrund geht (`AppLifecycleListener.onPause`):
  Android beendet Apps ohne Rückfrage, Haken dürfen nicht verloren gehen. Nur Maps mit Datei.

**Mobile Bedienung** (`lib/features/mobile/`, registriert in `main()` per `registerMobileFeature`):
- `useMobileLayout(size)` (`lib/design/areole_menu.dart`, über die Shell weitergereicht): < 600 breit
  **oder** Touch-Plattform und < 480 hoch (Handy quer);
  quer stehen die Menüs als Leiste links, der Abhak-Kopf ist einzeilig, die Startansicht lesbar.
- Packlisten (≥ 5 Zweige, ≥ 50 % mit `TaskPercentage`) öffnen auf dem Handy direkt im Abhak-Modus
  als Checkliste (nur Dateien, nicht Beispiel/neue Map).
- Langdruck (Touch, ohne Ziehen) auf einen Zweig = Kontextmenü; auf dem Handy als Bottom-Sheet
  (`mobile_context_sheet.dart`) mit Schnellaktionen Unterzweig · Nebenzweig · Umbenennen · Abhaken ·
  Löschen. Langdruck + Ziehen verschiebt weiter den Zweig.
- Bildschirmtastatur: untere Leiste blendet aus, die Fläche hält den Zweig im Editor sichtbar
  (`MapCanvas`: Höhe schrumpft → `revealTopic`). „Fertig" auf der Tastatur übernimmt.
- Zurück-Taste (`MobileBackScope` um die Shell): Sheets/Dialoge → Editor übernehmen → Startseite →
  App beenden. Pinch: bleibt ein Finger liegen, verschiebt er nahtlos weiter.
- Tests: `test/mobile/` (Kanal nachgebildet in `fake_saf.dart`, echte Packliste). Screenshots:
  `flutter test test/mobile --dart-define=SHOTS=true` → `build/shots/mobile_*.png`.

## 8. Website & Web-App (areole.intsode.com)

**Live:** https://areole.intsode.com/ (Projektseite) · `/app/` (Flutter-Web) · `/downloads/`
(`Areole-Setup-<v>.exe` = Installer, `Areole-<v>-windows-x64.zip` = „portabel", `areole-<v>.apk`,
`areole_<v>_amd64.deb`, `areole-<v>-linux-x64.tar.gz` – Linux siehe §10, `Areole-<v>-macos.dmg` – macOS siehe §12). Vorerst **noindex** (Meta, `X-Robots-Tag`,
`robots.txt` Disallow), bis Göran die Veröffentlichung freigibt. Quellcode öffentlich (MIT) unter https://github.com/goeranhegenberg/areole
(seit 2026-12-02, Link im Fuß der Seite).
Impressum verlinkt auf https://intsode.com/ueber-uns/ (dort steht das INTSODE-Impressum; /kontakt/ ist nur das
Formular). **Datenschutzerklärung** eigene Seite `/datenschutz/` (englische Kurzfassung `/privacy/`), Vorlagen
`tool/website/site/datenschutz.html`/`privacy.html` + `legal.css`, von `build_site.py` nach `datenschutz/index.html` bzw.
`privacy/index.html` gebaut (Platzhalter nur `{{MARK}}`). Seit 2026-11-04 live als **Entwurf zur Prüfung durch Göran**
(Hinweis `p.draft` oben, nach Freigabe löschen). Dieselbe URL nutzen „Über Areole“ in der App (`AreoleLinks`) und die
Play Console. Ändert sich die Datenverarbeitung (neue Berechtigung, Online-Funktion, Log-Einstellung), Erklärung und
`docs/store/app_inhalte.md` nachziehen.

**Deploy:** `powershell -ExecutionPolicy Bypass -File tool\deploy_website.ps1`
(`-SkipShots/-SkipWeb/-SkipWindows/-SkipAndroid` = vorhandene Builds nehmen, `-SkipUpload` = nur
lokal nach `build/website/`; **`-KeepLiveApp`** = nur Seite + Downloads ersetzen, die Web-App
`/app/` wird weder gebaut noch hochgeladen – der Server kopiert die laufende per `cp -a` in den neuen
Stand; `-WindowsFile` = Haupt-Download der Windows-Karte, Standard `Areole-Setup-{version}.exe`, mit
`'Areole-{version}-windows-x64.zip'` wie früher nur das ZIP. Text/Knopf wählt `build_site.py` nach
Endung (`WIN_TEXT`), `--zip` blendet darunter „Ohne Installation: ZIP (portabel)" ein;
`-PlayUrl <link>` blendet das vorbereitete
Google-Play-Abzeichen in der Android-Karte ein, sonst bleibt es `hidden`; **`-SiteOnly`** = nur die statische Seite
(Startseite, Datenschutz, assets) nach `build/website_site` bauen und tauschen: Dateinamen/Größen/Version der Downloads
liest es vom Server (Windows-Haupt-Download = `-WindowsFile`, also die Setup-.exe, fehlt sie, das ZIP; liegt das ZIP
daneben, bleibt es als „portabel" verlinkt), `/app/` und `/downloads/` übernimmt es per Hardlink unverändert – für
Text-/Rechtsänderungen, ohne Web-App und Downloads anzufassen; Screenshots vorher unter der Sperre erzeugen und
`-SkipShots` geben).
`-SiteOnly` liest auch `.deb`/`tar.gz` vom Server für die Linux-Karte. **`-LinuxOnly`** = nur `.deb` + `tar.gz` aus `build/linux/packages` (von `tool/linux/build_linux.ps1`) nach
`/downloads/` legen (nichts wird gelöscht, vorher/nachher geprüft, `tool/website/deploy_linux.ps1`), danach wie
`-SiteOnly`; **`-SnapUrl <link>`** blendet das Snap-Store-Abzeichen der Linux-Karte ein (sonst `hidden`). Die
Linux-Karte (`<!-- linux-karte -->` in der Vorlage, Werte aus `tool/website/linux_card.py`) bleibt ohne `.deb`
ausgeblendet; ein voller Deploy nimmt die Linux-Pakete aus `build/linux/packages` mit.
**Auftritt:** Areole ist eine eigenständige, offene Mindmap-App (Mindmaps, Pack-/Checklisten, Aufgaben/Gantt/Kanban,
Export, kostenlos/ohne Konto). Dateiformate sind ein Punkt unter vielen; Formate-Sektion „Öffnen & speichern" (alle 11 Formate als Chips plus Liste
mit ehrlichen Einschränkungen je Format) / „Exportieren" / „Offen: .areole" (Link auf `/format/`). Ändert sich, was ein
Format kann, die Liste in `tool/website/site/index.html` nachziehen. **`/format/`** = Spezifikation `.areole`: Vorlage
`tool/website/site/format.html`, Inhalt aus `docs/format/areole_format.md`, umgewandelt von `build_site.py`
(`markdown_to_html`, ohne Fremdpaket), Schema unter `/format/areole.schema.json` und `/format/areole-1.schema.json`
(Name der `$id`); kommt mit jedem Deploy-Pfad mit (`-SiteOnly` prüft `format/index.html`), Spezifikation geändert →
`deploy_website.ps1 -SiteOnly`. Ablauf: Screenshots (`test/shots/website_shots_test.dart`, erfundene
Maps „Sommerfest 2027"/„Radtour Ostsee" – nie echte Packlisten) → `flutter build web --release
--base-href /app/ --no-web-resources-cdn` → `flutter build windows` → Installer
(`build_installer.ps1 -SkipBuild`) + ZIP (beide mit VC++-Laufzeit) → APK (prüft per `apksigner`, dass nicht
der Debug-Schlüssel signiert) → `tool/website/build_site.py` (Vorlage `tool/website/site/index.html`
mit `{{VERSION}}` …, WebP aus den Screenshots per Pillow, Inter als TTF selbst gehostet, Bildmarke
als SVG) → `tar` + `scp` → auf dem Server neu entpacken und `/var/www/areole` atomar tauschen.
Schwere Läufe unter `P:\tmp\areole-heavy.lock`. Seite/ZIP-Texte und `tool/installer/*` werden auf
Herstellernamen geprüft (Abbruch); die Installations-Skripte sind selbst neutral formuliert
(Wächter `test/branding/no_vendor_names_test.dart`).

**Server** (Hetzner, Zugang in `CLAUDE.local.md`; Skripte lesen ihn aus `$env:AREOLE_SERVER` bzw. `-Server`,
Host-nginx, statisch wie haus.intsode.com): Vhost =
`tool/website/nginx/areole.intsode.com.conf` (Repo-Fassung **ohne** certbot-Teil; auf dem Server
hat certbot TLS + Weiterleitung ergänzt – die Datei dort nicht blind überschreiben, Sicherung
`/root/areole.intsode.com.conf.bak-certbot-2026-11-04`). Logs: nginx-Standard (`combined`, volle IP,
Referrer, User-Agent) in `/var/log/nginx/access.log` für alle Vhosts, logrotate täglich, 14 Rotationen → nach 14 Tagen
gelöscht; fail2ban wertet `access.log` aus (Sperren bis 24 h). So steht es in der Datenschutzerklärung – ändert sich das,
Erklärung nachziehen. `include mime.types` + eigener
`types`-Block (mjs, apk, ttf, otf), gzip (auch wasm), `Cache-Control`: HTML/JS der App `no-cache`
(ETag), `/app/canvaskit/` und `/app/assets/assets/fonts/` 30 Tage, `/assets/` der Seite 1 Tag,
`/downloads/` 30 Tage + `Content-Disposition: attachment`. DNS: nur A-Record.

**Web-App-Code** (Desktop/Android unverändert):
- `lib/format/browser_files.dart` (reines Dart): `BrowserFiles` hält Bytes unter Schein-Pfaden
  `browser://<nr>/<Name>` – Titel, Endung, Tabs, „Zuletzt geöffnet" funktionieren wie mit Pfaden;
  `://` lässt ordnerbasierte Funktionen (Zweig-Vorschläge, verknüpfte Maps, Vergleich mit
  Vorjahr) den Pfad wie eine Android-URI überspringen.
- `lib/features/web/web_file_service.dart`: `WebMapFileService extends MapFileService` – Format am
  Inhalt; Öffnen = File System Access (`showOpenFilePicker`, Chromium; Handle bleibt → Strg+S
  schreibt in die Datei zurück), sonst `<input type=file>`; „Speichern unter" =
  `showSaveFilePicker` bzw. Download (`FilePicker.saveFile` → Blob); danach `format.adopt`.
  `WebFileAccess` kapselt die API (Tests: Nachbildung). Die installierte Web-App öffnet Dateien
  über `file_handlers` (`web/manifest.json`) + `launchQueue`. Keine Locks/Sicherungen.
- `lib/features/web/web_feature.dart` (`registerWebFeature` in `main()` nur bei `kIsWeb`):
  Drag & Drop aufs Fenster und `beforeunload`-Rückfrage über `browser_bridge.dart` (bedingter
  Import `dart.library.js_interop` → `browser_bridge_web.dart` mit `package:web`, sonst Stub),
  entfernt Befehle mit Ordnerzugriff (`kWebUnsupportedCommands`: Neue Reise, Als Vorlage
  speichern, Map-Teile), „Zuletzt geöffnet" nur aus der Sitzung (`RecentFiles.isAvailable`),
  Statusleiste zeigt den Namen (`StatusBar.describePath`).
- `kIsWeb`-Weichen: `Platform.*` in `main.dart`, `MapFileService.keyFor`, `mobile_feature`,
  Packlisten-Kachel, installierte Vorlagen; Import/Vergleich lesen auf Web die Bytes der Auswahl
  (`importMapBytes`), Anhang öffnen = herunterladen. `win32`/`ffi` liegen schon hinter
  `dart.library.ffi` (Rechtschreibung, Vollbild = Stub).
- `web/index.html` + `web/flutter_bootstrap.js`: Ladehinweis, noindex, `fontFallbackBaseUrl`
  auf den eigenen Server (keine Anfragen an Google-Schriften; fehlt einer Ersatzschrift ein Zeichen,
  bleibt es leer). CanvasKit lokal (`--no-web-resources-cdn`).
- **Im Web nicht verfügbar:** Neue Reise aus alter Reise, eigene Vorlagen, Map-Teile-Bibliothek,
  installierte Vorlagen, eigene Rechtschreibprüfung (der Browser prüft, siehe §5 „Ansichten“),
  Fenster-Vollbild der Präsentation, Links auf lokale
  Dateien, Sicherungen/Lock; im PDF nur Inter statt Systemschriften.
- Tests: `test/web/web_file_service_test.dart` (Byte-Schicht, Download, Import, Drop, Recent,
  Befehle). Live-Prüfung per Playwright-Skript (eigener Browser, nicht der MCP-Browser).
**Feinschliff am Handy** (`feat/mobilschliff`, 2026-11-04):
- **Bottom-Sheets nur über `showAreoleSheet`** (`lib/design/areole_sheet.dart`, `AreoleSheetBody`):
  Inhalt endet über Navigationsleiste (3 Tasten/Gesten, `MediaQuery.padding.bottom`) bzw.
  Tastatur (`viewInsets`), `heightFactor`/`maxHeightFactor` werden auf die freie Höhe begrenzt.
  Nie mehr `showModalBottomSheet` direkt. Vollbild-Dialoge (`AreoleDialogFrame` kompakt):
  `showDialog(useSafeArea: !isCompact(context))`, der Rahmen hält die Leisten frei.
- **Befehls-Sheets** der unteren Leiste (`features/shell/mobile_command_sheet.dart`): Gruppen
  (`AreoleCommand.group`) als Überschrift, Bezeichnung ohne Gruppennamen (`shortCommandLabel`),
  ≥ 3 Schalter mit Symbol = Auswahl-Kacheln (Layout, Ansichten; aktive Wahl signalblau),
  `format.icon.N`/`task.priority.N`/`task.progress.N` = Marker-Leiste in einer Reihe (was der
  gewählte Zweig trägt, ist umrandet), übrige Schalter mit Switch. Befehle ohne eigenes Symbol
  bekommen eines aus `command_icons.dart` (`commandIconFallback`, Test: kein Befehl ohne Symbol);
  neue Befehle dort oder bei der Registrierung mit `icon:` versehen.
- **Startansicht und Einpassen** (`MapCanvasController.initialView`/`readableView`): Handy
  (`isPhoneViewport`) passt ein, wenn der Zoom dabei ≥ `phoneReadableScale` (0,56) bleibt, sonst
  0,56 mit Hauptthema samt erster Ebene im Blick, je Achse ohne leeren Rand jenseits der Map (auch
  Drill-down). Einpassen am Handy mit `phoneFitMargin` 10 px (PC 56). Ausdrückliches Einpassen
  (`fitToView`) bleibt beim Wechsel der Leisten Einpassen, die Startansicht entscheidet neu.
- **Schrift:** „Segoe UI" (auch Semibold/Light …, nicht Symbol/Emoji) zeichnet außerhalb von
  Windows die gebündelte, metrisch kompatible **Selawik** (`assets/fonts/Selawik-*.ttf`, OFL,
  `OFL-Selawik.txt`; Breiten ≤ 3 % von Segoe UI, Test). Entscheidung in `renderFamily` nach dem
  echten Betriebssystem (`layout/host_os.dart`), nicht nach `defaultTargetPlatform` (in Tests
  Android); Tests/Screenshots erzwingen mit `debugSubstituteSegoeUi`. PDF bettet Selawik aus den
  Assets ein, wenn die Systemschrift fehlt.
- **Haarlinien** (`MapCanvasController.hairlineWidth`, Dichte aus `MapCanvas`): 1 logisches px bei
  100 %, kleiner gezoomt mit dem Zoom dünner, nie unter 1 Bildpunkt. Bei Dichte 1 (PC, Export)
  unverändert 1 Bildpunkt. Vergleich: `mobilschliff_linien_*` (alt · neu · immer 1 Bildpunkt).
- Abhak-Modus: Ring der Kopfzeile mit „%", erster Abschnitt schließt am Handy direkt an.
- Screenshots wie am Telefon (1080×2340, 2,5, Systemleisten):
  `flutter test test/shots/mobilschliff_shots_test.dart --dart-define=SHOTS=true` →
  `build/shots/mobilschliff_*.png` (Sheets, Start, Gliederung, Gantt, Kanban, Tastatur, Export,
  quer, dunkel). Hinweis: Dialog-Befehle kehren erst beim Schließen zurück (`unawaited`).

## 9. KI & MCP

Anleitung und Protokoll-Details: `docs/mcp.md`.
- **Markdown für KI** (`lib/format/markdown/ai_markdown.dart`, Import `ai_markdown_import.dart`,
  reines Dart): Frontmatter (title/author = `displayAuthor`/date/topics/`format: areole-markdown/1`),
  Hierarchie `AiMarkdownHierarchy` (Liste · Hauptzweige als Überschriften · Überschriften bis H6),
  Haken `[x]`/`[ ]`/`[ ] (50 %)`, Eigenschaftszeilen unter dem Zweig (`Priorität:`, `Start:`,
  `Fällig:`, `Dauer:`, `Ressourcen:`, `Symbole: 🚩 Flagge rot`, `Tags:`, `Link:`, `Anhang:`,
  `Eigenschaft <Name> (<Typ>):`, `Formel:`, `Umrandung:`, `Anmerkung:`), Notizen als Zitat, Abschnitte
  mit Marke `<!-- areole:floating|relations|dependencies -->`, optional `<!-- id:… -->`.
  `MarkdownImport.import` leitet an den KI-Import weiter, wenn `AiMarkdownImport.looksLike`.
  Symbolnamen ohne Flutter in `icon_names.dart` (Test: gleich `StockIcons.catalog`).
  Export-Dialog: Option „Für KI" (`ExportOptions.markdownForAi/markdownHierarchy/markdownIds`,
  `features/export/markdown_options.dart`). Befehle `ai.copyMarkdown` (Export-Menü, Palette) und
  `ai.copyMarkdownBranch` (Kontextmenü) – überall, auch Android/Web.
  Golden: `test/format/goldens/ai_markdown_full.md` (neu schreiben: `--dart-define=UPDATE_GOLDEN=true`).
- **MCP-Kern** `lib/mcp/` (reines Dart, eigene JSON-RPC-Umsetzung, kein Paket): `McpServer`
  (dual-era: 2026-07-28 mit `_meta`/`server/discover`/`resultType` + `initialize`-Fassungen
  2025-11-25 … 2024-11-05), Werkzeuge `mcp_tools.dart` (Reihenfolge fest, Test listet sie),
  `MapBackend` (Schnittstelle), `map_model_ops.dart` (TopicIndex, JSON, Eingaben), Transporte
  `stdio_transport.dart` und `http_transport.dart` (`McpHttpServer`: nur `InternetAddress.loopbackIPv4`,
  Host/Origin → 403, Bearer → 401, nur POST /mcp, Anfragen seriell). Werkzeugfehler =
  `McpToolError` (Ergebnis `isError`, Text mit Ursache + „Nächster Schritt"), Protokollfehler = `McpError`.
  Jede Änderung läuft erst auf einer Kopie (`deepCopy`) – Fehler hinterlassen nichts.
- **App** (`lib/features/ai/`, `registerAiFeature` in `createWorkspace`): `AiAccess` (SharedPreferences
  `areole.mcp.enabled/port/token/readOnly`, Standard aus, Port 47600, `AiAccess.of(ws)`),
  `WorkspaceMapBackend` (Map-IDs `m1…` je `MapDocument`, Änderung = `doc.mutate('KI: …')` = ein
  Undo-Schritt, ungespeichert; `save_map` über `doc.save`), Befehle `ai.access` „KI-Zugriff (MCP)"
  und `ai.connect` „KI verbinden …" (Menü Datei, Gruppe KI) nur bei `aiServerSupported`
  (Windows/Linux/macOS), Statusleisten-Element `ai` („KI verbunden (Client)", „KI hat „…" geändert").
  Dialog `connect_dialog.dart`, Schnipsel `config_snippets.dart` (Claude Code HTTP/stdio, Claude
  Desktop direkt/`mcp-remote`, Cursor, VS Code).
- **Konsolen-Modus** `bin/areole_mcp.dart` → `areole-mcp.exe` (`dart build cli`; `dart compile exe`
  geht nicht, weil ein Paket Build-Hooks hat), `FileMapBackend` (`lib/mcp/file_backend.dart`: Sperrdatei
  respektieren, eigene Sperre nur solange ungespeichert, „außerhalb geändert", Sicherung in
  `<AppData>/backups`, atomar; Vorschau `Preview.png` bleibt die alte). Build: `windows/mcp_cli.cmake`
  bzw. `linux/mcp_cli.cmake` (nur bei geänderten Quellen, nach `flutter_assemble`), installiert als
  `areole-mcp(.exe)` neben der App. `areole.exe --mcp` → `windows/runner/mcp_helper.cpp`
  (geerbte Std-Handles, `CREATE_NO_WINDOW`, Job-Objekt), Linux `execv` in `linux/runner/main.cc`.
  Kein Proxy auf den laufenden Server (Begründung in docs/mcp.md).
- **Tests:** `test/format/ai_markdown_test.dart`, `test/mcp/*` (Protokoll, HTTP gegen laufenden
  Server), `test/features/ai_feature_test.dart` (in Widget-Tests `HttpOverrides.global = null`, sonst
  liefert flutter_test für jeden HttpClient 400). Ende-zu-Ende mit Claude Code:
  `powershell -File tool\mcp_e2e_claude.ps1` (eigene `--mcp-config` + `--strict-mcp-config`,
  `--no-session-persistence`, Kopie einer Beispiel-Map im Temp-Ordner).

## 10. Linux (Ubuntu: .deb, tar.gz, Snap)

**Bauen ohne Linux-PC:** `powershell -ExecutionPolicy Bypass -File tool\linux\build_linux.ps1 [-Test] [-Smoke] [-Snap]`
(`-SkipBuild`, `-Clean` = Quellstand/Container/Pub-Cache auf dem Server weg, Build-Image bleibt). Läuft auf dem
Hetzner-Server **nur in Docker** (Arbeitsordner `/home/projects/areole-build/`, auf dem Host nichts installieren,
prüft vorher ≥ 20 GB frei): Arbeitskopie per `git archive` (temporärer Index, auch neue Dateien, `core.autocrlf=false`)
→ `src/`, Image `areole-linux-build:3.47.2` aus `tool/linux/Dockerfile` (Ubuntu 24.04 = core24, Flutter 3.47.2,
clang/cmake/ninja/GTK 3, dpkg/lintian/appstream, Xvfb/xdotool). Ergebnis lokal in `build/linux/packages`
(Pakete, `snap-review.txt`, Flatpak-Manifest) und `build/linux/smoke` (Screenshots, Protokoll). Kein Heavy-Lock nötig.
- `tool/linux/package.sh all|pack|integration`: `flutter build linux --release`, dann
  **`areole_<v>_amd64.deb`** (Programm `/usr/lib/areole`, Link `/usr/bin/areole`, Abhängigkeiten per
  `dpkg-shlibdeps` + `libegl1`/`libgles2` – die Engine lädt EGL per dlopen; Ubuntu ab 24.04 / Debian ab 13 wegen
  der t64-Paketnamen) und **`areole-<v>-linux-x64.tar.gz`** (Bundle + `install.sh`/`uninstall.sh` für
  `~/.local`, `LIESMICH.txt`). `integration` erzeugt `.desktop` (`com.intsode.areole.desktop`, `StartupWMClass`,
  `MimeType=`), MIME-XML (`*.mmap`, Unterklasse von `application/zip`, Symbol = App-Icon), AppStream
  (`com.intsode.areole.metainfo.xml`, validiert) und hicolor-Icons 16–512 (`tool/icon/make_icon.py linux`).
  **Der MIME-Typ steht nirgends im Klartext**: `tool/linux/mime_type.dart` gibt `mmapMimeType` aus
  `lib/format/mmap/format_ids.dart` aus, die Vorlagen tragen `@MIME@`.
- **Dateitypen** (`tool/linux/com.intsode.areole.mime.xml.in`): `.areole` = `application/vnd.intsode.areole+zip`
  (Unterklasse ZIP, Magic `PK\003\004` an 0, `mimetype` an Byte 30 und MIME-Typ ab 38, Priorität 70, Dateisymbol
  `application-vnd.intsode.areole+zip` aus `make_document_icon.py linux`), `.mmap`/`.mmat` über `@MIME@`, eigene Typen
  für `application/vnd.xmind.workbook`, `application/x-freemind` (`*.mm` mit Magic `<map version=` gegen
  Objective-C++), `application/x-simplemind`, `application/x-jsoncanvas` (Unterklasse JSON), `text/vnd.mermaid`,
  `text/vnd.plantuml`; OPML/Markdown nennt nur die `.desktop` (systembekannt), `.txt` bewusst nicht. `.desktop`
  `MimeType=`, AppStream `<provides>` und die Registry prüft `test/tool/linux_file_types_test.dart`; der Smoke-Test
  protokolliert Dateityp + Standard-App der Fixtures („FEHLER" bei falscher `.areole`-Erkennung, bricht nicht ab).
- `tool/linux/smoke_test.sh` (Wegwerf-Container `ubuntu:24.04` ohne Toolchain): `dpkg -i` (scheitert erwartbar an
  Abhängigkeiten) → `apt-get -f install` → Xvfb + D-Bus + `xdg-desktop-portal-gtk`, öffnet eine Beispiel-Map, legt
  eine neue Map an (Strg+N, Tippen, Tab, Enter), speichert (Portal-Dialog), zweiter Programmstart mit Datei,
  Fenstergröße. Ohne Fenstermanager folgt der Tastaturfokus dem Zeiger (`xdotool mousemove`/`click`).
- `tool/linux/store_shots.sh`: Store-Screenshots vom echten Programm mit den erfundenen Maps aus
  `test/store/store_maps_test.dart` (`--dart-define=STORE=true` → `build/store/maps/`).
- `flutter test` unter Linux (`-Test`, `--concurrency=4`): im Container wird vorher `git init && git add -A`
  gemacht (der Wächtertest liest `git ls-files`). Packlisten-Fixtures fehlen dort (gitignored) → deren Tests werden
  übersprungen. Zeitmessungen (`user_flow_test` „2 000 Zweige") schwanken auf dem geteilten Server.

**Runner** (`linux/runner/my_application.cc`, Gegenstück zu `windows/runner/areole_native.cpp`): App-ID
`com.intsode.areole` (auch `g_set_prgname` → Wayland-app_id = Name der .desktop-Datei). **Einzelinstanz** über
GApplication (`G_APPLICATION_HANDLES_OPEN`): ein zweiter Start gibt seine Dateien per D-Bus an das laufende
Fenster (`open` → Kanal `areole/window` `openFiles`) und endet mit 0; klappt die Anmeldung des Namens nicht
(Sandbox ohne Freigabe, kein Session-Bus), läuft jede Instanz für sich (`NON_UNIQUE`). Kanal `areole/window`:
`setTitle` (Kopfleiste + Fenstertitel), `setFullscreen` (Präsentation; Dart wartet nicht auf die Antwort,
`fullscreen_native.dart`). Fenstergröße + „maximiert" in `$XDG_CONFIG_HOME/areole/window.ini` (Position nicht –
Wayland erlaubt sie nicht). Fenstersymbol: Icon-Thema, sonst `data/areole.png` neben dem Programm (tar.gz).
Hintergrund bis zum ersten Bild `#F1F4F6`.

**Plattform-Unterschiede (Dart)**: Pfade über `path_provider` (Linux: `~/.local/share/com.intsode.areole` =
Sicherungen/Vorlagen, im Snap unter `~/snap/areole/<rev>/`), Dateidialoge über file_picker → XDG-Desktop-Portal
(D-Bus; ohne Portal meldet die Shell „Dateiauswahl nicht möglich"), Segoe UI → Selawik (`host_os.dart`),
Rechtschreibung über Hunspell, falls installiert (§5 „Ansichten“; System-Rechtschreibdienst nur nach echtem
Android/iOS, `hostIsMobile` – unter Linux stellen Tests Android ein, ein Dienst fehlt dort), relative Links aus Windows-Dateien (`Listen\Zelt.pdf`)
löst `LinkTarget.resolvePath` auf POSIX mit `/` auf. Drucken: Paket `printing` (GTK-Druckdialog, lädt beim
Bauen pdfium). Tests mit Windows-Pfaden (`D:\…`) sind auf `p.join` umgestellt; die Beispiel-Lock-Datei ist
`binary` (CRLF gehört zum Format, `.gitattributes`).

**Snap** (`snap/snapcraft.yaml`, Name `areole`, noch nicht registriert): `base: core24`, `confinement: strict`,
`grade: stable`, Extension `gnome`, Plugs `home`, `removable-media` (manuell verbinden), `cups`, `network-bind`
(MCP-Server auf 127.0.0.1, §9); kein `network`. `areole --mcp` geht auch im Snap (`areole-mcp` liegt im Bundle).
Part `plugin: nil` baut mit dem Flutter aus dem Container (sonst lädt es 3.47.2), Version aus `pubspec.yaml`
(`craftctl set`), `.desktop`/AppStream über `package.sh integration`, `parse-info` = metainfo. Der D-Bus-Slot für
die Einzelinstanz ist auskommentiert (braucht eine Snap-Deklaration = manuelle Prüfung). Bau:
`tool/linux/snap_build.sh` (vom Host aufgerufen, nur Docker): Image `areole-snap-build` aus
`tool/linux/Dockerfile.snap` (systemd + snapd im **privilegierten** Container, `--cgroupns=private`). Fallen und
Lösungen: AppArmor im Container als „aus" melden (Datei mit `N` über
`/sys/module/apparmor/parameters/enabled`, `apparmor_parser` entfernt – sonst bricht snap-confine ab bzw. lädt
snapd Profile in den Host-Kernel); snapfuse scheitert → `/dev/fuse` verbergen, Loop-Knoten `/dev/loop0..63`
anlegen (Loop-Geräte des Hosts, beim Aufräumen per `umount` wieder frei – vorher/nachher `losetup -a` gleich);
die **Host-AppArmor-Profile für snap-confine binden per Pfad auch im Container** (`snap-update-ns: Permission
denied`) → im Container eine snapd-Revision installieren, die der Host nicht hat (Skript wählt candidate/beta/edge).
Dann `snapcraft pack --destructive-mode`,
`review-tools.snap-review`, danach `snap install --dangerous` + Start unter Xvfb (`snap_start.png`; ohne AppArmor
keine Sandbox-Prüfung). Grenzen im Snap: keine eigene MIME-Definition (snapd wertet die MIME-XML nicht aus;
`MimeType=` nennt trotzdem alle Typen – greifen tun nur systembekannte wie Markdown/OPML, `*.mmap`/`*.areole` sind dort
`application/zip` → „Öffnen mit" nur über „andere Anwendung"), Dateien außerhalb von `~` über das Dokument-Portal
(`/run/user/<uid>/doc/…`). Store-Texte, Felder, Schritte für Göran: `docs/store/snap_store.md`.

**Flatpak** (nur Vorbereitung, nicht eingereicht): `tool/linux/flatpak/com.intsode.areole.yml.in` →
`build/linux/packages/com.intsode.areole.yml` (GNOME-47-Laufzeit, Quelle = tar.gz von der Website samt SHA-256).

## 11. Dateiformate

Ziel: Maps anderer Programme öffnen **und** in deren Format zurückspeichern; eigenes,
offenes Format `.areole`. Recherche `docs/recherche/formate.md`, Anleitung für Format-Pakete
`docs/formats/README.md`, Spezifikation `docs/format/areole_format.md` (+ JSON-Schema).

- **Schnittstelle** `MapFormat` (`lib/format/codec/map_format.dart`, reines Dart, nur Bytes):
  `id`, `name`, `extensions`, `mimeTypes`, `canRead`/`canWrite`/`saveInPlace`,
  `writableFeatures`, `sniff(bytes, fileName:)`, `read(bytes, title:, sidecars:)`,
  `write(map, original:, options:)`, `losses(map, options:)`, `hasTextExtras`, `openNotes(map)`,
  `adopt(map, written)`.
- **Registry** `MapFormats.instance` (`codec/map_formats.dart`): `detect` (höchster
  `SniffScore`, Endung nur bei Gleichstand), `forFileName`, `writableFor`, `readable…`.
  Die Formate stehen in `lib/format/format_list.dart` – je Format eine Import- und eine
  Listen-Zeile, alphabetisch. Plätze (`PlannedFormat`, „noch nicht unterstützt" mit Hinweis)
  für `xmind/`, `freeplane/`, `textformats/` (Mermaid, PlantUML), `simplemind/`, `canvas/`:
  deren Pakete ändern nur ihre eigene Datei. Umgezogen: `MmapFormat` + `MmapTemplateFormat`
  (`.mmat`/`.mmmp` nur lesen), `OpmlCodec`, `MarkdownCodec` (dünne Hülle, Inhalt in
  `markdown_import/export.dart`), `TextCodec`. `formats.dart` bleibt Fassade
  (`MapFileFormat`, `importBytes`/`exportBytes`, neu `readMapBytes`/`detectFormat`).
- **Erkennung am Inhalt** über `SniffInfo.of(bytes)` (`codec/sniff.dart`, je Puffer
  zwischengespeichert): ZIP-Einträge, XML-Wurzel + Attribute, JSON-Schlüssel, erste Zeile,
  `isText` (keine Nullbytes, kaum Steuerzeichen). Dateien mit falscher/fehlender Endung öffnen
  im erkannten Format und speichern auch darin.
- **Merkmale/Verlustliste** (`codec/map_features.dart`): `MapFeature` (36 Merkmale mit
  deutscher Ein-/Mehrzahl), `countFeature`, Fingerabdrücke `featurePrints` (Zweige über ihre
  Lage im Baum, nicht über IDs), `changedFeatures(before, after, shapeOf:)` (vom Format nur
  ergänzte Standards zählen nicht), `describeLosses` → „3 Termine, 1 Anmerkung".
  Text-Formate melden Verluste per Probe-Rundlauf (`lossesByRoundTrip`, Umformung
  `floatingAsMainBranches`). OPML schreibt freie Zweige als äußere `outline`s mit
  `_areoleFloating="true"`.
- **Fremdquellen:** `ForeignSource(formatId, raw)` (`lib/model/foreign_source.dart`) in
  `source` jedes Modellobjekts; Writer lesen nur ihre eigenen (`sourceOf`), .mmap behält das
  `XmlElement` direkt (byte-gleich). `adoptByIds` übernimmt nach dem Speichern Quellen + Paket.
- **Medienspeicher** `MapMedia` (`lib/model/map_media.dart`): `read`, `add` (GUID-IDs),
  `ids`, `mimeTypeOf`; `MmapPackage` setzt ihn um (`bin/<id>.bin`), `MemoryMedia` für neue
  Maps/Fremdformate, `AreolePackage` für .areole. `BinImageCache`, Export, Map-Teile,
  `ContentStore` lesen nur noch darüber. Der .mmap-Writer übernimmt bei Maps ohne .mmap-Paket
  die referenzierten Medien als `bin/` (und Tag-Farben als `TextLabelMarkers`).
- **Symbole je Format:** `IconMapping('<id>', [(areoleName, fremd)])`
  (`codec/icon_mapping.dart`), Areole-Namen ohne Präfix (`FlagRed`, `areoleIconNames`).
- **.areole** (`lib/format/areole/`): ZIP mit `mimetype` (erster Eintrag, unkomprimiert),
  `areole.json` (Format-Version `1.1`, vollständiges Modell inkl. Ansichten, Kalender,
  Zusammenfassungen; Schlüssel alphabetisch, Farben `#rrggbb[aa]`, Datum ohne Zone, Notizen
  `html` + abgeleitet `text`), `meta.json`, `preview.png`, `media/<id>.<ext>`,
  `icons/<n>.<ext>` (Bilder eigener Symbole). Unbekannte Schlüssel (auch verschachtelt) und
  ZIP-Einträge bleiben erhalten (`KeySpec`/`mergeUnknown`), höhere Unterversion bleibt stehen,
  höhere Hauptversion wird abgelehnt. MIME `application/vnd.intsode.areole+zip`.
  `diffMapsDeep` (`model_compare.dart`) vergleicht alle Felder; **neues Modellfeld** →
  `test/formats/areole/model_fields_test.dart` schlägt fehl (liest `lib/model/*.dart`), bis es
  in `areole_json.dart`, Schema, Doku, `diffMapsDeep` und dort (Mutator oder Begründung)
  eingetragen ist. Neue Funktion, die andere Formate nicht tragen → eigenes `MapFeature`
  (`map_features.dart`, nennt der Verlust-Dialog) und in `fullFeatureMap()` nutzen.
- **Speichern** (`saveDocument` in `core_commands.dart` + Hooks aus `files_feature.dart`):
  Strg+S schreibt in das Format der Datei zurück; ginge etwas verloren → Verlust-Dialog
  (`format_dialogs.dart`: Liste, „Trotzdem speichern" · „Als .areole speichern" · „Abbrechen",
  „Für diese Datei nicht mehr fragen" = SharedPreferences `areole.lossDialogMuted`).
  „Speichern unter" (F12) = Format-Dialog mit Verlusten je Format, dann Dateidialog. Neue Maps
  und nur lesbare Dateien speichern als `.areole` (`MapFileHooks.defaultSaveExtension`).
  Automatisch speichern (Android) nur ohne Verlust (`MapFileHooks.autoSaveAllowed`).
  Tab und Fenstertitel zeigen die Endung (`MapDocument.fileExtension`/`fileName`).
- **Tests:** Bausatz `test/formats/_shared/format_test_kit.dart` (Fixture, unverändert,
  Änderung, Verluste genau wie gemeldet mit `fullFeatureMap()`, Kreuzmatrix Beispiel-Maps/
  Packlisten, Zufalls-Maps `randomMap`, Erkennung); je Format `test/formats/<id>/`.
  `.areole`: `test/formats/areole/` (Rundläufe streng, .mmap → .areole → .mmap, Vorwärts-
  kompatibilität, Schema-Prüfung, Fixture `test/fixtures/areole/feldtest.areole`, neu schreiben
  mit `--dart-define=FIXTURE_SCHREIBEN=true`). Byte-Vergleich .mmap mit einem anderen Stand:
  `test/tool/mmap_bytes_test.dart` (`MMAP_DUMP=<ordner>` in beiden Ständen, dann
  `MMAP_COMPARE=<a>;<b>`; Zeitstempel genullt) – 2026-11-04: 56/56 gleich gegenüber main.
  Abläufe: `test/features/files/format_flow_test.dart`, `test/mobile/android_formats_test.dart`,
  `test/web/web_formats_test.dart`; Plattform-Listen `test/tool/file_types_test.dart`.
- **App-Anbindung** (`feat/integration`):
  - **Nachbardateien** `SidecarFiles` (`codec/sidecar_files.dart`): `read(…, sidecars:)`,
    `MapWriteOptions.sidecars`, `losses(map, options:)` (ohne `sidecars` = Android/Web → Bilder auf der Verlustliste;
    `lossesByRoundTrip` schreibt bei der Probe nie Nachbardateien). Desktop: `DiskSidecars`
    (`lib/features/files/disk_sidecars.dart`, neue Dateien in `<map>_dateien/`, gleiche Bytes werden nicht neu
    geschrieben, merkt sich gelesene relative Verweise); `FormatFile` hält sie, „Speichern unter" in einen anderen
    Ordner kopiert die gelesenen Dateien mit (`copyReadFilesTo`, nie über `..`, vorhandene nicht überschrieben).
    `MapFileService.supportsSidecars` (Android-/Web-Dienst: false), `sidecarsFor(path)` (null für `://`-Pfade).
  - **Canvas-Vault:** `FormatFile.readAt` legt bei `.canvas` `withCanvasFiles(canvasVaultResolver(path), …)` um das
    Lesen (Ordner mit `.obsidian` darüber, sonst der Ordner der Datei; nichts außerhalb des Vaults, ≤ 64 MB).
  - **Hinweise beim Öffnen:** `MapFormat.openNotes(map)` (Standard leer; XMind, Freeplane: nicht geladene Bilder,
    SimpleMind: Gruppenränder/frei platzierte Bilder/Sprachnotizen, Canvas: rohe Gruppen/Knoten/Kanten und
    Datei-Knoten ohne Datei) – ganze Sätze. `MapFileService.openNotesFor(path)` (auch Android/Web), Banner
    `banner-open-notes` in `file_banners.dart` („<Format>: Hinweis · Hinweis."), „Ausblenden" bis zum nächsten Öffnen.
  - **Text-Extras:** `MapWriteOptions.textExtras` (Standard an), `MapFormat.hasTextExtras` (Mermaid, PlantUML).
    Format-Dialog (`showSaveFormatDialog` → `SaveFormatChoice`) zeigt das Häkchen „Areole-Zusatzdaten als Kommentar
    mitschreiben", Verluste je Format rechnen mit; die Wahl gilt je Dokument (`MapFileService.textExtrasFor/
    setTextExtras`, Expando) auch für Strg+S, Android und Web.
  - **Android-Zurück beim Beenden** (`mobile_back_scope.dart`, `confirmAndExit`, Hook `MapFileHooks.onConfirmExit` →
    `showExitDialog`): je Map, die nicht automatisch gespeichert werden kann (`exitWouldLose`: neu oder Format mit
    Verlusten) „Als .areole sichern · Trotzdem als .<endung> · Verwerfen · Abbrechen" (neue Maps ohne „Trotzdem"),
    danach Autosave des Rests und Beenden.
  - Tests: `test/features/files/format_integration_test.dart`, `test/mobile/android_exit_test.dart`,
    `test/tool/linux_file_types_test.dart`.
- **Offen:** Abnahme der Fremdformate mit den Originalprogrammen über die App (die Pakete sind je einzeln mit
  XMind/Freeplane/SimpleMind/Obsidian/mermaid-cli/PlantUML abgenommen); Freeplane-Bilder mit `../`-Verweisen werden bei
  „Speichern unter" nicht mitkopiert; Linux-Dateitypen nur per Test/Smoke-Protokoll geprüft, nicht im Dateimanager.

- **Text-Formate** (`lib/format/textformats/`, `feat/fmt-textformats`): Mermaid (`.mmd`) und PlantUML
  (`.puml`) lesen/schreiben. Zusatzdaten als `%% areole: {…}` bzw. `' areole: {…}`-JSON-Kommentar
  (`text_extras.dart`, Schlüssel wie `.areole`); Sichtbares gewinnt, `adopt` über die Lage im Baum
  (`adoptByPosition`, auch OPML). Ohne Kommentare: `MapWriteOptions(textExtras: false)` (Häkchen im
  Format-Dialog) bzw. fest `MermaidFormat(areoleComments: false)`. `markdown/markdown_dialects.dart`: YAML-Kopf, Markmap-`fold`, Logseq
  (Eigenschaften, TODO/DONE, `[#A]`, SCHEDULED/DEADLINE). OPML: Haken (Workflowy/Dynalist/
  OmniOutliner), `category`, `expansionState`, unbekannte Attribute bleiben. Abnahme: mermaid-cli per
  `npx`, `P:\programs\plantuml\plantuml.jar`; Dateien erzeugt `abnahme_dump_test.dart`
  (`--dart-define=TEXTFORMATS_DUMP=<ordner>`). Doku `docs/formats/textformats.md`.
- **JSON Canvas** (`lib/format/canvas/`, `feat/fmt-canvas`, Doku `docs/formats/canvas.md`): Baum aus dem
  Graphen (`tree_from_graph.dart`, wiederverwendbar für draw.io/Excalidraw), Schreiben mit eigenem
  Pure-Dart-Layout (`canvas_layout.dart`, Offsets ×1,6), alles Unsichtbare in `"areole"`-Feldern
  (Obsidian 1.15 behält sie), Sichtbares aus Obsidian gewinnt; Knoten ohne passendes `areole.at`
  bleiben stehen. Datei-Knoten nur über `withCanvasFiles` (Desktop: Vault, siehe „App-Anbindung"), sonst
  Links. Abnahme: Obsidian mit eigenem `--user-data-dir`, DevTools-Port,
  `--disable-features=CalculateNativeWinOcclusion`.
- **FreeMind/Freeplane** (`lib/format/freeplane/`, `feat/fmt-freeplane`, Doku `docs/formats/freeplane.md`):
  liest FreeMind 0.9/1.0 und Freeplane 1.x, schreibt in den Dialekt zurück (nur Geändertes, Unbekanntes
  bleibt); neue Maps `freeplane 1.12.15`, FreeMind-tauglich. Extras unsichtbar im XML-Attribut `AREOLE`
  (JSON + Prüfsumme, in Freeplane Geändertes gewinnt) – nie Kind-Elemente (FreeMind bricht ab). Texte mit
  „=" am Anfang → `FORMAT="NO_FORMAT"`. Bilder als Nachbardateien über `SidecarFiles` (siehe „App-Anbindung"). Abnahme `test/formats/freeplane/abnahme/`
  mit `P:\programs\freeplane` (1.13.4, JDK 22, Plugins codeexplorer/ai deaktiviert) und
  `P:\programs\freemind` (1.0.1, Java 8) auf unsichtbarem Desktop.
- **XMind** (`lib/format/xmind/`, `feat/fmt-xmind`, Doku `docs/formats/xmind.md`): `content.json`
  (Datenstruktur 2/3, Version der Quelle bleibt, neu = 2) lesen/schreiben, XMind 8 (`content.xml`) nur
  lesen, verschlüsselte Dateien abgelehnt. Blatt 1 = Map, weitere Blätter roh erhalten. Native Felder
  schreiben und sofort zurücklesen; nur Abweichungen als `extensions` `com.intsode.areole`
  (`values`/`absent`/`base`) – XMind 27 behält sie, entfernt aber `null`. Umrandung um einen Zweig =
  `(i,i)` am Elternthema; Medien-ID = Dateiname unter `resources/`. Hinweise beim Öffnen liefert
  `XmindFormat().openNotes(map)` (Banner, siehe „App-Anbindung"). Abnahme: XMind 27.01 portabel `P:\programs\xmind`,
  per CDP im Hintergrund (`areole_abnahme\`).
- **SimpleMind** (`lib/format/simplemind/`, `feat/fmt-simplemind`, Doku `docs/formats/simplemind.md`):
  ZIP `document/mindmap.xml` (BOM, CRLF) + `images/<sha1>.png`, flache Themenliste mit `parent`,
  Positionen = Mitte in px. Hauptzweige → Offset ohne Pin (Seite) und je Seite nach Höhe sortiert,
  übrige Positionen in der Quelle; neue per `SmmxAutoLayout` (reines Dart), Merker `areole-auto`
  (`true`/`x|y`/`pin:x|y`, SimpleMind verwirft ihn). Labels = Anmerkungen, `hull` = Umrandung,
  Gruppenränder bleiben in der Quelle. Nur PNG-Bilder. Abnahme SimpleMind Pro 2.10.1 (Testversion,
  innoextract) portabel unter `P:\programs\simplemind` auf unsichtbarem Desktop.

## 12. macOS (.dmg)

**Bauen** (auf einem Mac mit Xcode + Flutter): `tool/macos/package.sh` (`all` = `flutter build macos --release`,
`pack` = vorhandenen Release-Build packen) → `build/macos/packages/Areole-<v>-macos.dmg` (+ `.sha256`): Universal
(arm64 + x86_64), `Areole.app`, Verknüpfung „Programme", `LIESMICH.txt` (aus `tool/macos/LIESMICH.txt.in`).
`areole-mcp` wird per `dart build cli` gebaut; das Bundle (`bin/areole_mcp` + `lib/objective_c.dylib`, über
`path_provider`) liegt unverändert in `Areole.app/Contents/Helpers/areole-mcp/` (dort sucht `mcpCliPath`).
**Signatur:** ohne Zertifikat ad hoc – läuft, Gatekeeper blockt beim ersten Start („Trotzdem öffnen" in
Datenschutz & Sicherheit, steht in der LIESMICH). Mit Developer ID: `AREOLE_SIGN_ID="Developer ID Application: …"`
(Hardened Runtime), `AREOLE_NOTARY_PROFILE=<profil>` notarisiert und heftet das DMG.
- **Keine App-Sandbox** (`macos/Runner/*.entitlements`): Areole braucht Nachbardateien (Sicherung, Bilder neben
  FreeMind-Maps, verknüpfte Maps, Pack & Go); Vertrieb außerhalb des App Store. Daten unter
  `~/Library/Application Support/com.intsode.areole`. `files.user-selected.read-write` muss trotzdem in den
  Entitlements stehen – file_picker prüft es auch ohne Sandbox (sonst `ENTITLEMENT_NOT_FOUND` beim Öffnen/Speichern).
- **Dateitypen** (`Info.plist`): `.areole` exportiert (Owner), `.mmap`/`.mmat` Rang Default (kein Referenzprogramm
  auf dem Mac; ein installiertes mit Owner gewinnt), übrige Formate Alternate; Dokumentsymbole erzeugt das System
  (`CFBundleTypeIconSystemGenerated`). Lock-Dateien werden versteckt (`chflags hidden`, `hide_file.dart`).
  Die Zuordnung gilt erst, wenn `Areole.app` in „Programme" liegt (vom DMG aus gestartet verschwindet sie beim
  Auswerfen).
- **Runner** (`macos/Runner/MainFlutterWindow.swift`, `AppDelegate.swift`): Kanal `areole/window` wie Windows/Linux
  (`setTitle`, `setFullscreen` = macOS-Vollbild für die Präsentation, `openFiles`), dazu `setAppearance`
  (`syncWindowAppearance` in `window_bridge.dart`, aus `AreoleApp`). Finder „Öffnen mit"/Dock kommen über
  `application(_:open:)`; vor dem Dart-Start angekommene Dateien warten, bis Dart `ready` meldet (`WindowBridge.listen`;
  nicht auf `setTitle` warten – der kommt auf der Startseite nie). Schließen-Knopf
  = `NSApp.terminate` → Dart fragt nach ungespeicherten Änderungen (`onExitRequested`). Fenstergröße/-position per
  `setFrameAutosaveName` (erster Start 1280×820 mittig; Mindestgröße 640×420, darunter wäre es das Handy-Layout).
  **Rahmen wie Mac-Programme mit Werkzeugleiste:** `fullSizeContentView`, Titelleiste unsichtbar, die Ampelknöpfe
  sitzen mittig in der 48-pt-Befehlsleiste (`placeTrafficLights`, nach jedem Layout), hinter Flutter eine
  `NSVisualEffectView` (Material Seitenleiste, folgt dem Aktiv-Zustand), Flutter-Fläche durchsichtig. Dart-Seite
  `lib/design/mac_chrome.dart`: `MacTitleBarArea` um die Befehlsleiste (80 pt Platz links außer im Vollbild –
  `fullscreenChanged` → `macFullscreen`; leere Stellen ziehen das Fenster `startDrag`, Doppelklick =
  `titleBarDoubleClick` nach Systemeinstellung), `chromeFill` = durchscheinende Leisten (Befehlsleiste,
  Seitenleiste, Tabs, Statusleiste); Scaffold durchsichtig, Inhalt deckend (`_opaque` in `areole_shell.dart`).
  Das Suchfeld der Befehlsleiste schrumpft in schmalen Fenstern bis zum Lupen-Knopf (alle Plattformen).
  Info.plist `CFBundleDevelopmentRegion = de` (Systemmenüs, Dialoge deutsch). Test `test/shell/mac_chrome_test.dart`. Menüleiste deutsch und schlank im Code (Areole, Bearbeiten, Darstellung,
  Fenster, Hilfe) – die Areole-Befehle bleiben in der Leiste im Fenster, damit keine Menü-Kürzel Textfeldern
  ⌘C/⌘V wegnehmen (`AppDelegate.buildMainMenu` ersetzt beim Start das Menü aus `MainMenu.xib`).
- **Dateitypen** (`Info.plist`): `.areole` exportiert (`com.intsode.areole`, Owner), Fremdformate importiert mit Rang
  `Alternate` (nur „Öffnen mit", Standard-App bleibt), Markdown über `net.daringfireball.markdown`.
- **Tastenkürzel** (`lib/design/platform_keys.dart`): auf dem Mac ⌘ statt Strg (Strg löst weiter aus), außer
  Tab/Leertaste/Esc (⌘Tab, ⌘Leertaste gehören dem System). `CommandRegistry.handleKey`, `platformBindings` für
  `CallbackShortcuts`, `keysText` für Kürzel in Tooltips/Hinweisen, `formatShortcut` in Mac-Schreibweise (⇧⌘S);
  angezeigt wird das erste Kürzel ohne Einfg-Taste. Schalter ist `defaultTargetPlatform` (Tests: Android, außer
  `debugDefaultTargetPlatformOverride`), nicht im Browser. Test `test/shell/platform_keys_test.dart`. ⌘H/⌘Q/⌘M
  bleiben beim System.
- App-Icon: `python tool/icon/make_icon.py macos` (Apple-Raster: Fläche 824/1024, Schatten).
- **Website** (§8): `tool/website/deploy_mac.sh` (Bash, auf dem Mac, Ziel `$AREOLE_SERVER`) lädt die DMG nach
  `/downloads/` (nichts wird gelöscht, vorher/nachher geprüft, SHA-256 verglichen) und baut die Seite wie
  `deploy_website.ps1 -SiteOnly` neu; `--site-only` ohne Upload, `--skip-upload` nur lokal. macOS-Karte
  `<!-- mac-karte -->` in `tool/website/site/index.html`, Werte aus `tool/website/mac_card.py` (`build_site.py --dmg`),
  ohne DMG ausgeblendet. Reihenfolge der Karten: Windows, macOS, Linux, Android, Browser; bei genau 4 sichtbaren setzt
  `build_site.py` `dl--two` (2 Spalten). **Systemerkennung** (Inline-Skript am Ende von `index.html`, nichts wird
  gesendet/gespeichert): passende Karte (`data-os` windows/macos/linux/android/web; iPhone/iPad/ChromeOS → Browser,
  iPad per Touch trotz Mac-Kennung) wandert in `.dl-pick` „Passend für dein Gerät", die übrigen in ein aufklappbares
  `<details class="dl-more">` „Andere Systeme: …"; „Herunterladen" oben heißt dann „Für macOS herunterladen" o. Ä.
  Ohne Skript bleiben alle Karten sichtbar. `deploy_website.ps1` liest die DMG bei `-SiteOnly` vom Server und übernimmt
  sie beim vollen Deploy per Hardlink, wenn keine lokale DMG unter `build\macos\packages` liegt.
