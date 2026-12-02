# Google Play – Store-Eintrag Areole

Stand 2026-11-04, Version 1.1.0 (versionCode 3). Die Texte liegen einzeln zum Kopieren unter `listing/<sprache>/`; ihre
Längen prüft `test/store/listing_limits_test.dart`, Herstellernamen prüft `test/branding/no_vendor_names_test.dart`
(für alles unter `docs/store/`). Formular-Antworten: `app_inhalte.md`. Klickfolge: `play_console_checkliste.md`.

## 1. Texte

| Feld (Limit) | de-DE | en-US |
|---|---|---|
| App-Name (30) | `listing/de-DE/title.txt` – „Areole – Mindmap & Checkliste“ (29) | `listing/en-US/title.txt` – „Areole – Mind Map & Checklist“ (29) |
| Kurzbeschreibung (80) | `short_description.txt` (80) | `short_description.txt` (72) |
| Vollständige Beschreibung (4000) | `full_description.txt` (2392) | `full_description.txt` (2231) |
| Release-Notes (500) | `release_notes.txt` (437) | `release_notes.txt` (375) |

Gezählt in Unicode-Zeichen inklusive Leerzeichen und Zeilenumbrüchen, ohne Zeilenende am Dateiende (so zählt die Console).

Regeln, nach denen die Texte geschrieben sind:
- Kein Name eines anderen Mindmap-Programms oder Herstellers, keine Vergleiche („wie …“, „Alternative zu …“,
  „kompatibel mit …“). Kompatibilität nur über das Format: „.mmap-Format“, „verlustfrei“. Seit 1.1.0 stehen die weiteren
  Formate mit ihrem üblichen Formatnamen in der Liste „Öffnet und speichert …“ (XMind, FreeMind/Freeplane, SimpleMind,
  Obsidian Canvas, Mermaid, PlantUML) – nur als Dateiformat, ohne Vergleich und ohne Herstellernamen. Areole tritt als
  eigenständige Mindmap-App auf, Dateiformate sind ein Punkt unter vielen; geplante Formate nicht im Store-Text.
- Keine Werbewörter (Nr. 1, beste, kostenlos), keine Emojis, Abschnittsüberschriften in normaler Schreibweise.
- Die englische Beschreibung sagt offen, dass die Oberfläche nur Deutsch ist.

## 2. Jede genannte Funktion auf Android geprüft

Geprüft am 04.11.2026 im Emulator (AVD `Pixel_8_API_35`, Android 15) mit der universellen APK aus der Release-AAB
(`bundletool build-apks --mode=universal`, Upload-Schlüssel), Beispiel-Maps aus `test/store/store_maps_test.dart`.

| Funktion im Text | Ergebnis |
|---|---|
| Öffnen über die Android-Dateiauswahl, „Zuletzt geöffnet“ mit Speicherort | ✓ („Interner Speicher › Download › Areole“) |
| Speichern in dieselbe Datei, Sicherung, automatisch beim Verlassen | ✓ laut Code und Tests (`test/mobile/`), nicht erneut von Hand |
| „Öffnen mit“ / „Teilen“ | ✓ laut Code und Tests (Intent-Filter im Manifest) |
| Öffnen und Speichern von OPML, Markdown, Text | ✓ laut Code (`AndroidMapFileService.fileNameFor`, `format/formats.dart`), nicht von Hand im Emulator |
| Zweige, Notizen, Links, Anhänge, Bilder, Tags, Markierungen, Aufgaben | ✓ Zweig-Menü per Langdruck enthält alle Einträge |
| Verbindungen, Umrandungen, Anmerkungen, Map-Designs, Nummerierung, Sortieren | ✓ Einträge vorhanden (Zweig-Menü, Format) |
| Vorlagen für neue Maps | ✓ Galerie mit Areole-Vorlagen |
| Abhak-Modus, „Nur Offenes“, Packlisten öffnen als Checkliste | ✓ |
| Gliederung, Filter, Suchen, Fokus | ✓ Einträge im Menü Ansicht bzw. in der Befehlssuche |
| Präsentation im Vollbild | ✓ |
| Gantt, Zeitplan, Kanban, Aufgabenliste | ✓ (Gantt auf dem Handy eng, besser quer oder auf dem Tablet) |
| Export PNG/SVG/PDF/Word/HTML/Markdown/OPML/Text/CSV | ✓ Dialog mit Vorschau, Word-Datei per Dateiauswahl gespeichert |
| Drucken mit Seitenansicht | ✓ Vorschau in der App, dann Android-Druckdienst |
| Langdruck-Menü, Zoomen mit zwei Fingern, hoch/quer, hell/dunkel | ✓ |
| Keine Internet-Berechtigung | ✓ `bundletool dump manifest` |

**Bewusst nicht im Text:**
- **„Neue Reise aus alter Reise“ geht auf Android nicht.** Der Dialog meldet bei einer per Dateiauswahl geöffneten Map
  „Datei nicht lesbar: PathNotFoundException“, weil er in den Ordner der alten Datei schreiben will (`content://`-URI).
  Muss in der App behoben werden, bevor die Funktion im Store genannt wird.
- Rechtschreibprüfung (nur Windows), Vorlagen anderer Programme (nur Windows).
- Die Lizenzseite („Lizenzen“ in „Über Areole“) zeigt Flutter-Standardtexte englisch, weil die App keine
  Material-Übersetzungen lädt. Kein Play-Problem.

## 3. Grafiken

| Datei | Format | Verwendung |
|---|---|---|
| `graphics/play_icon_512.png` | 512 × 512, PNG 32 Bit, volle Fläche (Play rundet ab) | App-Symbol |
| `graphics/feature_graphic_de_1024x500.png` | 1024 × 500, PNG 24 Bit ohne Alpha | Feature-Grafik de-DE |
| `graphics/feature_graphic_en_1024x500.png` | 1024 × 500, PNG 24 Bit ohne Alpha | Feature-Grafik en-US |

Neu erzeugen: `python docs/store/tools/render_graphics.py` (Pillow; Motiv aus `tool/icon/make_icon.py`, Schrift Inter,
Map-Ausschnitt aus Screenshot 06).

## 4. Handy-Screenshots

Emulator-Aufnahmen (Statusleiste im Demo-Modus 9:30, ohne Benachrichtigungen), nur erfundene Beispiel-Maps
„Sommerfest 2027“, „Sommerfest Planung“ und „Radtour Ostsee“ (dieselben wie auf der Website). Die App-Oberfläche ist
deutsch, deshalb gelten dieselben Bilder für de-DE und en-US. PNG 24 Bit ohne Alpha. Play erlaubt 2–8 Bilder; für Empfehlungen mindestens 4 mit
≥ 1080 px.

| Reihenfolge | Datei | Größe | Motiv |
|---|---|---|---|
| 1 | `screenshots/phone/01_checkliste.png` | 1080 × 1920 | Packliste „Radtour Ostsee“ im Abhak-Modus |
| 2 | `screenshots/phone/02_map.png` | 1080 × 1920 | Map „Sommerfest 2027“, Zweig ausgewählt mit „+“-Knöpfen |
| 3 | `screenshots/phone/03_zweigmenue.png` | 1080 × 1920 | Zweig-Menü per Langdruck |
| 4 | `screenshots/phone/04_aufgabenliste.png` | 1080 × 1920 | Aufgabenliste mit Terminen und Ressourcen |
| 5 | `screenshots/phone/05_export.png` | 1080 × 1920 | Export-Dialog mit PDF-Vorschau |
| 6 | `screenshots/phone/06_map_quer.png` | 1920 × 1080 | ganze Map im Querformat |
| 7 | `screenshots/phone/07_kanban_quer.png` | 1920 × 1080 | Kanban nach Tags im Querformat |

Tablet-Screenshots (7"/10") sind nicht gemacht. Sie sind optional; ohne sie erscheint Areole auf Tablets trotzdem.

### Neu aufnehmen

1. Beispiel-Maps erzeugen: `flutter test test/store/store_maps_test.dart --dart-define=STORE=true` → `build/store/maps/`.
2. Universelle APK aus der AAB: `java -jar bundletool.jar build-apks --bundle=build/app/outputs/bundle/release/app-release.aab
   --output=build/store/areole-universal.apks --mode=universal --ks=… --ks-key-alias=upload` (Werte aus
   `android/key.properties`), `.apks` entpacken → `universal.apk`.
3. Emulator nur lesend starten: `emulator -avd Pixel_8_API_35 -read-only -no-snapshot-save -port 5580`.
   **Immer `adb -s emulator-5580`** – Görans Telefon hängt oft auch an adb.
4. `adb -s emulator-5580 install -r universal.apk`, Maps nach `/sdcard/Download/Areole/` schieben,
   `adb shell wm size 1080x1920`, Demo-Modus der Statusleiste (`settings put global sysui_demo_allowed 1`,
   `am broadcast -a com.android.systemui.demo -e command clock -e hhmm 0930` …).
5. In der App „Öffnen …“ → Dateiauswahl → Gerät › Download › Areole (der Bereich „Downloads“ zeigt per adb kopierte
   Dateien erst nach einem Medien-Scan). Aufnahme: `adb exec-out screencap -p > datei.png` (in Git Bash, nicht PowerShell).
   Querformat: `settings put system accelerometer_rotation 0`, dann `settings put system user_rotation 1`.
6. Danach `adb shell wm size reset` und Demo-Modus beenden (`-e command exit`).
