# Snap Store (Ubuntu App Center) – Store-Eintrag Areole

Stand 2026-11-04, Version aus `pubspec.yaml` (1.1.0). Snap-Name **`areole`**: am 04.11.2026 noch frei
(`https://snapcraft.io/areole` und `api.snapcraft.io/v2/snaps/info/areole` liefern 404). Registrieren,
Hochladen und Veröffentlichen braucht Görans Ubuntu-One-Konto; bisher ist nichts registriert und nichts
hochgeladen.

Gebaut wird ohne Linux-PC im Docker auf dem Build-Server (`tool/linux/build_linux.ps1 -Snap`, siehe CLAUDE.md
„Linux“). Ergebnis: `build/linux/packages/areole_<version>_amd64.snap` und `snap-review.txt`.

## 1. Texte

Der Snap Store kennt **nur eine Sprache pro Eintrag**. Vorschlag: englischer Eintrag (erreicht alle), mit
deutschem Absatz am Ende. Die Felder `title`, `summary` und `description` stehen schon in
`snap/snapcraft.yaml` (Englisch) und kommen beim Upload mit; im Dashboard lassen sie sich ändern.

| Feld (Limit) | Englisch | Deutsch |
|---|---|---|
| Titel (40) | Areole Mindmap (14) | Areole Mindmap (14) |
| Zusammenfassung (78) | Mind maps and checklists: .areole, .mmap, XMind, Freeplane and more (67) | Mindmaps und Checklisten: .areole, .mmap, XMind, Freeplane u. v. m. (67) |

Regeln wie bei Google Play (`play_listing.md`): kein Name eines anderen Mindmap-Programms oder Herstellers,
keine Vergleiche, Kompatibilität nur über das Format („.mmap-Format“, „verlustfrei“), keine Werbewörter. Die
weiteren Formate (XMind, FreeMind/Freeplane, SimpleMind, Obsidian Canvas, Mermaid, PlantUML) nur als Dateiformat.

### Beschreibung (Englisch, Vorschlag für den Eintrag)

```
Areole opens, edits and saves mind maps in the widespread .mmap format and in XMind, FreeMind/Freeplane,
SimpleMind, Obsidian Canvas, Mermaid, PlantUML, OPML and Markdown. .mmap is saved losslessly: anything the
app does not display stays in the file. New maps use .areole, Areole's own openly documented format
(https://areole.intsode.com/format/). Start a map on your desktop and keep working on it on your phone.

Please note: the app interface is currently available in German only.

Edit mind maps
- Add, move, collapse and expand topics
- Formatted notes, links, attachments, images and tags on each topic
- Markers for priority and progress, tasks with dates and resources
- Relationships, boundaries and callouts, map themes, numbering and sorting
- Templates for new maps

Checklists and packing lists
- Check-off mode turns a map into a checklist
- Progress per branch at a glance, optionally only what is still open

Views
- Outline, filter, find and replace, focus on a topic, full-screen presentation
- Gantt, schedule, Kanban and task list

Export and print
- PNG, SVG, PDF, Word, HTML, Markdown, OPML, plain text and CSV
- Print with page preview

Your files stay with you
- Opens files from your home folder and through the system file dialog; USB drives and other disks after
  "snap connect areole:removable-media"
- Saves back to the same file and keeps a backup copy first
- Before saving to a format that cannot hold everything, Areole lists what would be lost

Privacy
Areole needs no account and no server and contains no ads, no trackers and no analytics. The optional AI access
(MCP, off by default) listens only on this computer (127.0.0.1).

Areole is also available for Windows, Android and in the browser: https://areole.intsode.com
```

### Beschreibung (Deutsch)

```
Areole öffnet, bearbeitet und speichert Mindmaps im verbreiteten .mmap-Format und in XMind, FreeMind/Freeplane,
SimpleMind, Obsidian Canvas, Mermaid, PlantUML, OPML und Markdown. .mmap speichert Areole verlustfrei: Was die
App selbst nicht anzeigt, bleibt in der Datei erhalten. Neue Maps nutzen .areole, das eigene, offen
beschriebene Format (https://areole.intsode.com/format/). So legst du eine Map am Rechner an und bearbeitest
sie unterwegs auf dem Handy weiter.

Mindmaps bearbeiten
- Zweige anlegen, verschieben, ein- und ausklappen
- Notizen mit Formatierung, Links, Anhänge, Bilder und Tags am Zweig
- Markierungen für Priorität und Fortschritt, Aufgaben mit Termin und Ressourcen
- Verbindungen, Umrandungen und Anmerkungen, Map-Designs, Nummerierung und Sortieren
- Vorlagen für neue Maps

Checklisten und Packlisten
- Abhak-Modus: Eine Map wird zur Checkliste
- Fortschritt je Ast auf einen Blick, auf Wunsch nur das Offene

Ansichten
- Gliederung, Filter, Suchen und Ersetzen, Fokus auf einen Zweig, Präsentation im Vollbild
- Gantt, Zeitplan, Kanban und Aufgabenliste

Export und Drucken
- PNG, SVG, PDF, Word, HTML, Markdown, OPML, Text und CSV
- Drucken mit Seitenansicht

Deine Dateien bleiben bei dir
- Öffnet Dateien aus dem persönlichen Ordner und über die Dateiauswahl des Systems; USB-Sticks und andere
  Laufwerke nach "snap connect areole:removable-media"
- Speichert in dieselbe Datei zurück und legt vorher eine Sicherung an
- Vor dem Speichern in ein Format, das nicht alles aufnehmen kann, zeigt Areole, was fehlen würde

Datenschutz
Areole braucht kein Konto und keinen Server und enthält keine Werbung, keine Tracker und keine Analyse-Dienste.
Der optionale KI-Zugriff (MCP, standardmäßig aus) lauscht nur auf diesem Rechner (127.0.0.1).

Areole gibt es auch für Windows, Android und im Browser: https://areole.intsode.com
```

## 2. Weitere Felder im Dashboard (snapcraft.io/areole/listing)

| Feld | Wert |
|---|---|
| Icon | kommt mit dem Snap (`assets/icon/areole_icon_256.png`, 256 × 256) |
| Screenshots (max. 5, PNG/JPG) | `docs/store/snap/screenshots/01_map.png`, `02_gantt.png`, `03_gliederung.png` (vom echten Linux-Programm unter Xvfb, 1600 × 1000, erfundene Beispiel-Maps) |
| Kategorie | Hauptkategorie **Productivity**, zweite **Education** (Lernen/Strukturieren) – oder leer lassen |
| Lizenz | **offen, Göran entscheidet.** Im Repo gibt es noch keine `LICENSE`; vorläufig steht `license: Proprietary` in `snap/snapcraft.yaml` (der Snap prüft SPDX, `LicenseRef-proprietary` aus der AppStream-Datei lehnt `snap pack` ab). Soll Areole Open Source werden: SPDX-Kennung (z. B. `GPL-3.0-or-later` oder `MIT`) dort und in `tool/linux/com.intsode.areole.metainfo.xml.in` (`project_license`) eintragen und neu bauen. |
| Website | https://areole.intsode.com/ |
| Kontakt | https://intsode.com/kontakt/ (oder `mailto:info@intsode.com`) |
| Fehler melden | https://github.com/goeranhegenberg/areole/issues (oder `mailto:info@intsode.com`) |
| Datenschutz | https://areole.intsode.com/datenschutz/ (englisch `/privacy/`) |
| Herausgeber | Anzeigename des Ubuntu-One-Kontos, Vorschlag „INTSODE“. Das grüne Häkchen „Verified“ gibt es erst auf Antrag. |

## 3. Schritt für Schritt (Göran, einmalig)

Auf einem Rechner mit `snapcraft` (`sudo snap install snapcraft --classic`): ein Ubuntu-Rechner/-VM oder
unter Windows WSL mit Ubuntu 24.04 (systemd an, dann gehen Snaps). Der Bau-Container `areole-snap` aus
`tool/linux/snap_build.sh` läuft nur während des Baus und eignet sich nicht für den Login. Den Snap vorher aus
`build/linux/packages/` dorthin kopieren.

1. **Anmelden:** `snapcraft login` – Ubuntu-One-Konto (E-Mail, Passwort, ggf. 2FA). Für spätere
   automatische Uploads: `snapcraft export-login --snaps=areole --acls package_access,package_push,package_release areole.login`
   (Datei geheim halten, nicht ins Repo).
2. **Namen sichern:** `snapcraft register areole` (Bestätigen mit „y“). Name ist dann an das Konto gebunden.
3. **Hochladen in den Kanal edge:**
   `snapcraft upload --release=edge build/linux/packages/areole_1.1.0_amd64.snap`
   Der Store prüft automatisch (Review-Tools wie in `snap-review.txt`). Bei Erfolg: „Revision 1 … released
   to edge“.
4. **Auf echtem Ubuntu testen:** `sudo snap install areole --edge`, starten, Map öffnen/speichern
   (persönlicher Ordner und über „Öffnen …“ von einem USB-Stick), drucken, PDF-Export.
   USB/andere Laufwerke direkt: `sudo snap connect areole:removable-media`.
5. **Eintrag ausfüllen:** https://snapcraft.io/areole/listing – Screenshots, Kategorie, Lizenz, Kontakt,
   Datenschutz (Werte oben). Speichern.
6. **Veröffentlichen:** `snapcraft release areole <revision> stable` (Revision aus `snapcraft status areole`)
   oder im Dashboard unter „Releases“. Danach ist Areole im Ubuntu App Center und unter
   https://snapcraft.io/areole zu finden.
7. **Website:** Link in die Linux-Karte:
   `powershell -ExecutionPolicy Bypass -File tool\deploy_website.ps1 -SiteOnly -SnapUrl 'https://snapcraft.io/areole'`
   (Abzeichen „Jetzt im Snap Store“ erscheint, sonst bleibt es `hidden`).
8. **Optional danach:** Auto-Connect für `removable-media` im Forum beantragen (siehe 4.), Einzelinstanz per
   D-Bus-Namen (siehe 4.).

Spätere Versionen: `pubspec.yaml` hochzählen, `tool\linux\build_linux.ps1 -Snap`, dann Schritt 3 und 6.

## 4. Store-Review: Plugs und was geprüft wird

`confinement: strict`, `base: core24`, `grade: stable`, Extension `gnome` (GNOME 46-Laufzeit als Content-Snap,
bringt GTK 3 mit).

| Plug/Slot | Woher | Verbindung | Review |
|---|---|---|---|
| `desktop`, `desktop-legacy`, `wayland`, `x11`, `gsettings`, Grafik (`opengl`/`gpu-2404`), GNOME-Laufzeit, Themes | gnome-Extension | automatisch | automatisch erlaubt |
| `home` | snapcraft.yaml | automatisch (auf normalen Ubuntu-Systemen) | automatisch erlaubt |
| `removable-media` | snapcraft.yaml | **manuell** (`snap connect areole:removable-media`) | Deklarieren ist erlaubt; Auto-Connect nur auf Antrag im Forum |
| `cups` | snapcraft.yaml (Drucken) | automatisch | automatisch erlaubt |
| `network-bind` | snapcraft.yaml (KI-Zugriff/MCP, nur 127.0.0.1, standardmäßig aus) | automatisch | automatisch erlaubt |
| `network` | – | nicht deklariert | Areole baut keine Verbindungen auf (Links öffnet der Browser über das Portal) |
| D-Bus-Slot `com.intsode.areole` | auskommentiert | – | braucht eine Snap-Deklaration (manuelle Prüfung) |

**Ergebnis der Recherche – reicht strict mit home/removable-media für .mmap-Dateien?** Ja, eine manuelle
Prüfung ist für die erste Veröffentlichung nicht nötig:

- `home` deckt alle **nicht versteckten** Dateien im persönlichen Ordner ab (Dokumente, Downloads, Sync-Ordner
  von GoodSync/Drive …). Versteckte Ordner (`~/.irgendwas`) sind gesperrt – für .mmap-Dateien unüblich.
- Dateien **außerhalb** (USB-Stick, zweite Platte unter `/media`, `/mnt`, Netzlaufwerke) gehen auf zwei Wegen:
  über die **Dateiauswahl** (file_picker nutzt unter Linux das XDG-Desktop-Portal; der Snap bekommt die Datei
  über das Dokument-Portal, Pfad `/run/user/<uid>/doc/<id>/<name>`) oder direkt nach
  `snap connect areole:removable-media`. Das Deklarieren von `removable-media` ist ohne Prüfung erlaubt; nur
  das **automatische** Verbinden muss im Forum beantragt werden (Kategorie *store-requests*, wird für Programme
  gewährt, deren Zweck Dateien auf externen Datenträgern einschließt, z. B. Office-Programme; Begründung und
  Hinweis in der Beschreibung nötig).
- Der **D-Bus-Name** für die Einzelinstanz (ein zweiter Start gibt die Datei an das laufende Fenster) braucht
  eine Snap-Deklaration und damit eine manuelle Prüfung. Deshalb ist der Slot vorerst aus; der Runner fällt
  dann auf „jede Instanz für sich“ zurück (in `.deb`/`.tar.gz` funktioniert die Einzelinstanz).

Einschränkungen im Snap, die bleiben:
- **„Öffnen mit“ für .areole, .mmap, .xmind, .smmx …**: Snaps können keine eigenen MIME-Typ-Definitionen
  installieren, und shared-mime-info kennt diese Endungen nicht (Ubuntu 24.04 erkennt die ZIP-Formate als
  `application/zip`; Markdown und OPML kennt es, PlantUML erst auf neueren Systemen). Der
  Starter-Eintrag des Snaps nennt den Typ zwar (`MimeType=`), im Dateimanager erscheint Areole aber erst unter
  „Mit anderer Anwendung öffnen“. Das `.deb` und das `tar.gz` (`install.sh`) bringen die MIME-Definition mit.
- **Lock-Datei und atomares Speichern** bei Dateien, die über das Dokument-Portal kommen: Areole legt die Datei
  `~$<name>.~$lock` und eine Temp-Datei neben der Map an. Im Portal-Ordner sind das nur vorübergehende Dateien
  (das Dokument-Portal erlaubt das Ersetzen der freigegebenen Datei über eine Temp-Datei im selben Ordner) –
  **im echten Ubuntu prüfen** (Schritt 3.4: Datei vom USB-Stick ohne `removable-media` öffnen, ändern,
  speichern, in einem anderen Programm wieder öffnen). Schlägt der Lock fehl, arbeitet Areole ohne Lock weiter.
- Rechtschreibprüfung gibt es unter Linux nicht (auch nicht im .deb).

Quellen: Snapcraft-Doku „Interface management“ und „XDG desktop portals“, Forum-Anträge zu
`removable-media` (z. B. onlyoffice-desktopeditors, foliate), Flutter-Doku „Build and release a Linux app“
(D-Bus-Slot und Snap-Deklaration).

## 5. Automatische Prüfung vor dem Upload

`tool/linux/snap_build.sh` lässt nach dem Bau `review-tools.snap-review` laufen (dieselben Prüfungen wie der
Store) und legt das Ergebnis neben den Snap (`snap-review.txt`). Ergebnis am 04.11.2026 für
`areole_1.0.1_amd64.snap` (14 MB): **pass** (keine Fehler, keine Warnungen); `snapcraft`-Linter meldet nur
Hinweise (Bibliotheken der GNOME-Laufzeit, fehlendes `source-code`). Danach installiert es den Snap im Container
(`snap install --dangerous`) und startet ihn unter Xvfb (`snap_start.png`). Ohne AppArmor im Container prüft
dieser Start Paket, Starter, GNOME-Laufzeit und Grafik, aber nicht die Sandbox-Regeln – dafür ist Schritt 3.4.
