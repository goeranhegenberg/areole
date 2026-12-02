# XMind (.xmind)

Format-ID `xmind`, Code in `lib/format/xmind/`, Tests in `test/formats/xmind/`,
Fixtures in `test/fixtures/xmind/` (Herkunft im README dort). Eine formale Spezifikation
gibt es nicht; Grundlage sind das offizielle [xmind-sdk-js](https://github.com/xmindltd/xmind-sdk-js)
(`src/common/model.ts`, MIT), [xmind-generator](https://github.com/xmindltd/xmind-generator)
(MIT), [xmind-mcp](https://github.com/mab-go/xmind-mcp) (MIT),
[xmindparser](https://github.com/tobyqin/xmindparser) (MIT) und Dateien aus XMind 27.01
selbst. Übernommen ist nur der Platzhalter `content.xml` (xmind-sdk-js, MIT, Hinweis im
Code); kein Pub-Paket nötig.

## Dateien

| Datei | Inhalt |
|---|---|
| `xmind_format.dart` | `XmindFormat` (lesen + schreiben, `writableFeatures` = alle), Erkennung, `openNotes` |
| `xmind_reader.dart` | ZIP → Modell, Verschlüsselung erkennen, Hinweise beim Öffnen |
| `xmind_writer.dart` | Modell → ZIP (Quelle kopieren, nur Bekanntes ändern) |
| `xmind_native.dart` | was XMind selbst trägt: Topic, Umrandung, Verbindung, Theme ↔ Areole |
| `xmind_extras.dart` | unsichtbare Areole-Zusatzdaten in `extensions` |
| `xmind_legacy.dart` | XMind 8 (`content.xml`) → JSON-Modell, nur lesen |
| `xmind_icons.dart` | Marker ↔ Symbole, Priorität, Fortschritt |
| `xmind_html.dart` | Notizen HTML ↔ XHTML (nachsichtig, ohne HTML-Paket), Zen-Absatzmodell |
| `xmind_package.dart` | `XmindPackage` (ZIP-Einträge, Blätter, Metadaten; Medienspeicher) |
| `xmind_json.dart`, `xmind_placeholder.dart` | Hilfen, Kennungen, Platzhalter für XMind 8 |

## Aufbau der Datei

- **Neu (XMind 2020 bis 27.x):** ZIP mit `content.json` (Array der Blätter),
  `metadata.json`, `manifest.json` (`file-entries`, Werte `{}`), `resources/<sha256>.<ext>`,
  `Thumbnails/thumbnail.png`, Platzhalter `content.xml` (4309 Byte, zeigt in XMind 8 eine
  Warn-Map; XMind schreibt ihn selbst mit).
- **Datenstruktur 2** (XMind 2020–26.01, `layoutEngineVersion` 3/4) und **3** (ab 26.02,
  `layoutEngineVersion` 5). Unterschied am Blatt: `arrangeableLayerOrder` (IDs von
  Hauptthema und freien Zweigen) und `zones` (meist leer). XMind 27 fragt beim Speichern
  einer Datei mit 2 („kann danach mit 26.01 oder früher nicht mehr geöffnet werden",
  „Sichern"/„Sichern unter") und schreibt dann 3.
- **Zurückspeichern:** `metadata.json` bleibt unverändert, also auch die Version; bei 3
  pflegt Areole `arrangeableLayerOrder` (bekannte Reihenfolge, gelöschte raus, neue
  freie Zweige hinten). **Neue Dateien:** Datenstruktur 2, `layoutEngineVersion` 3,
  Erzeuger `Areole` – öffnet in jeder XMind-Version ab 2020; XMind 27 zeigt nur den
  Hinweis „Der Mapstil wurde auf den der aktuellen Version aktualisiert".
- **XMind 8:** `content.xml` (`urn:xmind:xmap:xmlns:content:2.0`), `styles.xml`
  (Stil-IDs → Eigenschaften), `meta.xml` (Autor), `attachments/`. Wird beim Lesen in das
  JSON-Modell übersetzt (`xap:attachments/x` → `xap:resources/x`), gespeichert wird im
  neuen Format (Datenstruktur 2), die XMind-8-Einträge entfallen.
- **Verschlüsselt:** `manifest.json` mit `encryption-data`/`password-hint` (bzw.
  `META-INF/manifest.xml` mit `encryption-data`) → `UnsupportedFormatException` mit
  Ursache und nächstem Schritt („In XMind das Passwort entfernen …").

## Abbildung

| XMind | Areole |
|---|---|
| Blatt 1 | die Map; weitere Blätter bleiben roh im Paket und werden unverändert zurückgeschrieben (Hinweis „n weitere Blätter") |
| `title` des Blatts | `metadata.title` |
| `rootTopic`, `children.attached` | Hauptthema, Unterzweige |
| `children.detached` (am Hauptthema), `position` (px) | freie Zweige, Offset in mm (× 25,4/96) |
| `children.callout` | Anmerkungen (deren Unterzweige nur in den Zusatzdaten) |
| `title` | Text |
| `notes.realHTML` (sonst Zen-`notes.html.paragraphs`, sonst `notes.plain`) | Notiz (XHTML, oberste `<div>` → `<p>`); geschrieben `plain` + `realHTML` |
| `href` `http…`/`mailto:` | Link; `xmind:#<id>` ↔ Zweig-Link; `file:///C:/…` ↔ `C:\…` |
| `href` `xap:resources/…` | Anhang (Name = Titel); XMind kennt nur ein `href`: Link geht vor, weitere Anhänge in den Zusatzdaten |
| `image` (`src`, `width`/`height` px, `align`) | Bild (mm), Lage |
| `markers` `priority-1…9` | Priorität |
| `markers` `task-start` … `task-done` (Achtel) | Fortschritt 0/13/25/38/50/63/75/88/100 % (andere Werte: nächstes Achtel + genauer Wert in den Zusatzdaten) |
| `extensions` `org.xmind.ui.task` (`status` todo/done, `progress` 0…1) | Fortschritt 0/100 bzw. Prozent; wird nachgeführt, wenn die Quelle so arbeitet (To-dos sind in der XMind-Freeversion gesperrt) |
| übrige `markers` | Symbole laut `xmind_icons.dart`; unbekannte (Sterne, Personen, Länderflaggen, Monate …) bleiben in der Quelle und werden wieder eingefügt |
| `labels` | Tags |
| `style.properties` `svg:fill`, `line-color`, `shape-class`, `line-class`, `fo:*` | Füllung, Linienfarbe, Form, Linienart, Schrift |
| `structureClass` | Anordnung: `map.*` → Map, `logic.right/left`, `tree.right/left`, `org-chart.down/up`, `timeline.*`; Fischgräte, Klammer, Tabelle, Matrix bleiben roh (Hinweis) |
| `branch: "folded"` | eingeklappt |
| `boundaries` `range: "(i,i)"` am Eltern bzw. `"master"` am Zweig selbst | Umrandung um Zweig i bzw. um den Zweig (Füllung deckend geschrieben, XMind setzt die Deckkraft selbst) |
| `boundaries` `range: "(i,j)"`, i < j | bleibt roh (Hinweis „Umrandung über mehrere Zweige") |
| `summaries` + `children.summary` | bleiben roh (Hinweis „Zusammenfassung") |
| `relationships` (`end1Id`/`end2Id`, `title`, `controlPoints` px, Stil) | Verbindungen (Kontrollpunkte mm, manuell) |
| `theme` (`map.svg:fill`, `centralTopic` … `calloutTopic`, `relationship`, `boundary`) | Hintergrund, `MapStyle` (auf dunklen Flächen Schrift weiß, wie XMind) |
| LaTeX (`org.xmind.ui.mathJax`), Audio-Notizen, Nummerierung, `attributedTitle`, Breite … | bleiben roh in der Quelle |

**IDs** bleiben (XMind akzeptiert auch Areoles Base64-OIds mit `+ / =`, geprüft).
**Medien-ID** = Dateiname unter `resources/` ohne Endung; neue Medien heißen
`resources/<GUID>.<endung>` (Endung aus dem Anhangsnamen bzw. MIME-Typ). Beim Schreiben
kommen alle Medien des Modells ins ZIP und alles, worauf die übrigen Rohdaten noch
verweisen (weitere Blätter, Zusammenfassungen, Audio).

## Areole-Zusatzdaten (`com.intsode.areole`)

Was XMind nicht darstellt, steht unsichtbar in `extensions` – am Topic und am Blatt
(Map-Werte, Verbindungen). Der Writer schreibt die nativen Felder, liest sie sofort
nativ zurück und legt nur die **Abweichungen** ab:

```json
{"provider": "com.intsode.areole",
 "content": {"version": 1,
             "values": {"task.due": "2027-05-01T17:00:00", "properties": [...]},
             "absent": ["icons"],
             "base": {"icons": ["FlagRed"]}},
 "resourceRefs": ["xap:resources/<GUID>.txt"]}
```

- `values`: Areole-Werte mit den Schlüsseln von `.areole` (`topicToJson`), Aufgabe, Bild,
  Lage und Schrift einzeln (`task.due`, `image.width`, `offset.x` …). `absent`: Felder, die
  in Areole fehlen, XMind aber zeigt. `base`: was XMind beim Schreiben nativ zeigte.
- Beim Lesen gilt ein Wert nur, solange XMind noch `base` zeigt – wer das Feld in XMind
  ändert, behält seine Änderung (Test „in XMind geänderte Felder gewinnen").
- Am Blatt: `map` (Dokumenteigenschaften außer Titel, Design, Markierungsliste,
  Tag-Farben …) und `relationships` je ID (Abhängigkeit, Pfeile, Strichart …).
- Typischer Inhalt: Termine, Dauer, Ressourcen, Meilenstein, Eigenschaften, Formeln,
  Zeichenformate, Offsets von Hauptzweigen, Filterzustand, Nummerierung, weitere Anhänge,
  Unterzweige von Anmerkungen, nicht abbildbare Symbole und Fortschrittswerte.
- **Geprüft mit XMind 27.01.05087:** Datei mit Zusatzdaten öffnet ohne Warnung, XMind
  zeigt nichts davon an und behält die Einträge beim eigenen Speichern (auch Ressourcen,
  die nur über `resourceRefs` verwiesen sind). XMind entfernt dabei alle `null`-Werte –
  deshalb gibt es `absent` statt `null`. Unbekannte Schlüssel direkt am Topic (außerhalb
  von `extensions`) verwirft XMind.

## Verluste

- **Areole → XMind → Areole:** keine (Bausatz-Test 4–6: Feldtest-Map, Beispiel-Maps,
  50 Packlisten, Zufalls-Maps; dazu der Test mit entfernten `null`-Werten und
  Datenstruktur 3 wie nach dem Speichern in XMind).
- **Für XMind-Nutzer unsichtbar** (aber erhalten): alles aus den Zusatzdaten.
- **XMind → Areole → XMind:** nichts geht verloren; nicht dargestellt (Hinweise beim
  Öffnen, `XmindFormat.openNotes`): weitere Blätter, Zusammenfassungen, Umrandungen über
  mehrere Zweige, Fischgräte/Klammer/Tabelle/Matrix, LaTeX, Audio-Notizen. Zusammen-
  fassungen und Bereichs-Umrandungen hängen an Zweig-Indizes: fügt man in Areole davor
  Zweige ein, verschiebt sich der Bereich (wie beim Bearbeiten in XMind-fremden Werkzeugen).

## Abnahme mit XMind (2026-11-04)

- **Programm:** XMind 27.01.05087 (Freeversion), portabel unter `P:\programs\xmind`
  (aus dem Installer `$PLUGINSDIR\app-64.7z` per 7-Zip entpackt, keine Installation,
  Nutzerdaten mit `--user-data-dir` im Scratchpad).
- **Bedienung im Hintergrund:** Start mit `--remote-debugging-port=19777` (eigener Port),
  Steuerung per Chrome DevTools Protocol (playwright-core `connectOverCDP`): Datei per
  Kommandozeile öffnen, Fenster per `SetWindowPos` nach −3000 px schieben, Screenshots per
  `Page.captureScreenshot` (nur das XMind-Fenster), Befehle über XMinds Befehlsliste
  (`pinia._s.get('commands').handleCommand('save' | 'editor.addBoundary' | …)`), den
  Versions-Dialog („Sichern") per `BM_CLICK`. Achtung: XMind-Fenster nicht per CDP
  schließen (danach Fehler „fromId"), sondern die eigene Instanz beenden.
- **Areole → XMind:** Feldtest-Map, alle Beispiel-Maps, neue Map aus `MmapTemplate`,
  Map ohne Vorlage, über Areole gespeicherte XMind-8-Datei: öffnen ohne Fehlermeldung,
  Zweige, Layouts, Marker, Tags, Bild, Notiz, Link, Anhang, Anmerkung, Umrandung,
  Verbindung mit Beschriftung, freier Zweig, Hintergrund sind da.
- **XMind speichert → Areole liest:** Feldtest in XMind um Umrandung, Zusammenfassung,
  Anmerkung, Blatt und Titeländerung ergänzt → Areole sieht genau diese Änderungen, alle
  Zusatzdaten sind noch da (Fixture `xmind27_feldtest_bearbeitet.xmind`). Sommerfest
  unverändert in XMind gespeichert → Modell gleich (Fixture
  `xmind27_sommerfest_gespeichert.xmind`).
- **XMind → Areole → XMind → Areole:** Zweig mit formatierter Notiz, Tag und Termin in
  Areole ergänzt, in XMind geöffnet (Zusammenfassung, Blatt 2, Umrandung, Callouts
  sichtbar), dort umbenannt und gespeichert → in Areole nur die Umbenennung anders.
- **kitchen-sink.xmind** (xmind-mcp, 15 Blätter, lokal, nicht im Repo): jedes Blatt als
  Blatt 1 unverändert und mit Änderung zurück.
- Bildschirmfotos: `build/shots/xmind/` (nicht im Repo).
- In der Freeversion gesperrt (Bezahl-Dialog): To-dos/Aufgaben. Gelesen wird
  `org.xmind.ui.task` trotzdem (aus kitchen-sink geprüft).
