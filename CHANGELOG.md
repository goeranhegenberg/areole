# Änderungen

## 1.2.2 (Build 6) – 2026-12-02

- **macOS:** Doppelklick auf eine `.mmap` im Finder öffnet die Map auch, wenn Areole noch auf der
  Startseite steht (vorher blieb die Datei liegen). Areole ist Standard-App für `.mmap`/`.mmat`,
  solange kein anderes Programm sie für sich beansprucht; Dateien zeigen ein Areole-Dokumentsymbol.
- **macOS:** „Öffnen …" und „Speichern unter …" funktionieren (vorher Fehler
  `ENTITLEMENT_NOT_FOUND`).

## 1.2.1 (Build 5) – 2026-12-02

- **Areole für macOS** (Apple Silicon und Intel): Fenster wie Mac-Programme mit Werkzeugleiste
  (Ampelknöpfe in der Leiste, durchscheinende Leisten), Tastenkürzel mit ⌘ statt Strg, deutsche
  Menüleiste, „Öffnen mit" im Finder, Rückfrage vor dem Schließen mit ungespeicherten Änderungen.
- **Schwarzweiß drucken:** Druck, PDF, Bilder und SVG wahlweise farbig, in Graustufen oder in
  Schwarzweiß mit hohem Kontrast – Schrift und Linien schwarz, Flächen hell, Flaggen und Markierer
  mit Mustern, Aufgaben-Hervorhebungen als Rahmen, mit Legende.
- Das Suchfeld der Befehlsleiste wird in schmalen Fenstern kürzer statt aus dem Fenster zu ragen.
- „Über Areole" zeigt wieder die richtige Version.
- Areole ist Open Source (MIT): https://github.com/goeranhegenberg/areole

## 1.2.0 (Build 4) – 2026-11-19

- **.mmap noch verlustfreier:** Das ZIP-Zusatzfeld der Referenz bleibt erhalten (manche Maps ließen
  sich nach dem Speichern dort nicht mehr öffnen). Verbindungen zu Umrandungen, Zusammenfassungen
  und Verbindungsbeschriftungen bleiben erhalten, ebenso Bilder in Notizen und der letzte Bearbeiter.
  Rückfrage beim Speichern, wenn die Datei inzwischen außerhalb geändert wurde.
- **Aufgaben hervorheben** wie die Referenz: erledigt grün, überfällig rosa, gefährdet gelb – auch
  sofort beim Abhaken und wieder weg bei 0 %; einstellbar im Map-Kalender.
- **Struktur:** Zusammenfassungen an Umrandungen, eigene Symbole, Kommentare (Strg+F11).
- **Eingabe:** Zweig aufteilen, Datum und Uhrzeit einfügen, Erinnerungen, Beschriftungen,
  Einfügen als Anmerkung/als nächster Zweig/als Link, mehrere Links je Zweig, Kontextleiste am
  Zweig, Tab-Menü und Tabs umsortieren, F1 zeigt alle Tastenkürzel.
- **Tastenkürzel wie die Referenz:** Gantt jetzt Strg+Alt+G, Neu aus Vorlage Strg+Alt+N,
  Abhaken Strg+Alt+K (Strg+Umschalt+G = Schriftfarbe, Strg+Umschalt+N = Map-Teile).
- **Ansicht:** Power-Filter mit gespeicherten Abfragen, „Filter ignorieren", Alles suchen,
  Spezialauswahl, Elemente ein-/ausblenden, Map-Statistik, Fenster teilen, Mini-Ansicht,
  Folienansicht, Analyseansicht (Quadranten, Bänder, 2 Achsen).
- **Planung:** Gantt drucken, als PDF/PNG/SVG exportieren, kopieren und andocken; Map-Kalender mit
  Arbeitstagen, Arbeitszeit und Feiertagen (Vorschlag je Bundesland); Ressourcen verwalten mit
  Verfügbarkeit und Auslastung; Aufrollen wie die Referenz.
- **Office und Projekte:** Export nach PowerPoint und Excel, Microsoft-Project-XML und MPX lesen und
  schreiben, Word-Gliederung importieren, Bilder auch als JPEG/BMP/GIF/EMF, Pack & Go,
  interaktive HTML-Map.
- **Gestaltung:** Fortschritt pro Ast auch im klassischen Design, Design-Editor und Map-Designs
  (`.mmas`), Map-Hintergrund und Wasserzeichen, Smart Fill (bedingte Füllfarbe), Legende einfügen,
  freie Bilder, Flussdiagramm- und Konzept-Map-Formen.
- Rechtschreibprüfung jetzt auch unter Linux (Hunspell) und im Web (Browser).
- Android: „Neue Reise aus alter Reise" auch für Maps aus der Dateiauswahl.
- Format `.areole` 1.1: trägt alle neuen Inhalte.

## 1.1.0 (Build 3) – 2026-11-04

- **Neue Formate öffnen und speichern:** XMind (ab XMind 2020; XMind 8 nur lesen, weitere Blätter
  bleiben erhalten), FreeMind/Freeplane (Bilder als Dateien neben der Map am PC), SimpleMind
  (nur PNG-Bilder, ein Symbol je Zweig), Obsidian Canvas (Datei-Karten aus dem Vault am PC),
  Mermaid und PlantUML (Areole-Zusatzdaten als Kommentar, abschaltbar).
- **Eigenes, offenes Format `.areole`** – Standard für neue Maps, verlustfrei, Spezifikation mit
  JSON-Schema unter https://areole.intsode.com/format/.
- Hinweis beim Öffnen, wenn eine Datei mehr enthält, als Areole anzeigt (z. B. weitere Blätter).
- Vor dem Speichern in ein Format, das nicht alles trägt: Liste der Verluste und Angebot, als
  `.areole` zu sichern; „Speichern unter" zeigt die Verluste je Format.
- Android: Die Zurück-Taste fragt nach, bevor ungespeicherte Änderungen verloren gehen.
- Linux: Dateizuordnung und MIME-Typen für `.areole` und die neuen Formate (.deb, tar.gz).
- Website: Formate-Übersicht mit Einschränkungen, Seite zum Format `.areole`.

## 1.0.1 (Build 2) – 2026-11-04

- Vorbereitung für Google Play: „Über Areole" mit Datenschutz, Impressum und Lizenzen,
  Designsymbol für Android 13+, Sicherungsregeln, App-Bundle.
- Windows-Installer (pro Benutzer, ohne Administratorrechte) mit VC++-Laufzeit.
- Linux: `.deb`, `tar.gz` und Snap.
- KI & MCP: „Markdown für KI", eingebauter MCP-Server (standardmäßig aus), `areole-mcp`.

## 1.0.0 (Build 1) – 2026-11-04

- Erste Version: Mindmaps im `.mmap`-Format verlustfrei öffnen und speichern, dazu OPML,
  Markdown und Text.
- Abhak-Modus für Pack- und Checklisten, Gantt, Zeitplan, Kanban, Aufgabenliste.
- Export (PNG, SVG, PDF, Word, HTML, Markdown, OPML, Text, CSV) und Drucken.
- Windows, Android (APK) und Web-App unter https://areole.intsode.com/.
