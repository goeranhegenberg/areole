# Neues Dateiformat hinzufügen

Anleitung für die Format-Pakete (XMind, FreeMind/Freeplane, Text-Formate, SimpleMind,
JSON Canvas, später draw.io, iThoughts …). Hintergrund und Formatdetails:
[`docs/recherche/formate.md`](../recherche/formate.md). Areoles eigenes Format:
[`docs/format/areole_format.md`](../format/areole_format.md).

**Ziel:** Areole öffnet die Datei des anderen Programms und speichert sie wieder in dessen
Format – mit Strg+S direkt zurück, ein Verlust-Dialog nennt nur, was dabei wirklich
verloren ginge.

## 1. Was ein Paket anlegt – und was nicht

Jedes Paket arbeitet **nur in seinen eigenen Ordnern**. Mehrere Pakete laufen parallel;
gemeinsame Dateien fasst keines an.

| Datei | Inhalt |
|---|---|
| `lib/format/<id>/<id>_format.dart` | **die** Format-Klasse (`extends MapFormat`) – für die geplanten Formate liegt sie schon als Platz (`extends PlannedFormat`) da |
| `lib/format/<id>/*.dart` | Reader, Writer, Symbol-Tabelle (`<id>_icons.dart`), Hilfen |
| `test/formats/<id>/<id>_format_test.dart` | Tests mit dem Bausatz (Abschnitt 4) |
| `test/fixtures/<id>/` | Beispieldateien + `README.md` (Herkunft, Programmversion, Lizenz) |
| `docs/formats/<id>.md` | kurze Notizen: Eigenheiten, Abbildung, Abnahme-Protokoll |

Plätze, die schon bestehen (nichts in gemeinsamen Dateien nötig):

| Paket | ID | Ordner | Endungen |
|---|---|---|---|
| XMind | `xmind` | `lib/format/xmind/` | `.xmind` |
| FreeMind/Freeplane | `freeplane` | `lib/format/freeplane/` | `.mm` |
| Text-Formate | `mermaid`, `plantuml` (+ bestehende `opml`, `markdown`, `text`) | `lib/format/textformats/` (+ `opml/`, `markdown/`, `text/`) | `.mmd`, `.puml` |
| SimpleMind | `simplemind` | `lib/format/simplemind/` | `.smmx` |
| JSON Canvas | `canvas` | `lib/format/canvas/` | `.canvas` |

Das Paket ersetzt in seiner Datei `extends PlannedFormat` durch `extends MapFormat` und
setzt `canRead`/`canWrite`, `read`, `write`, `writableFeatures` (und ggf. `losses`) um.
Klassenname, `id`, Endungen und MIME-Typen bleiben (oder werden in der eigenen Datei
korrigiert).

**Neue** Formate (ab Welle 3) tragen sich mit genau zwei Zeilen in
`lib/format/format_list.dart` ein – eine Import-Zeile und eine Listen-Zeile, beide
alphabetisch. So entstehen höchstens triviale Konflikte. Datei-Zuordnungen für neue
Endungen (Windows-Installer, Android-Manifest, Web-Manifest) zieht das Integrationspaket
nach; `test/tool/file_types_test.dart` zeigt, was fehlt.

**Nicht anfassen:** `lib/format/codec/*`, `lib/format/formats.dart`, `lib/model/*`,
`lib/features/**`, `lib/format/mmap/*`, `test/formats/_shared/*`, Installer, Manifeste,
`CLAUDE.md`. Fehlt im Grundpaket etwas, im Bericht melden – nicht selbst einbauen.

## 2. Die Schnittstelle

```dart
abstract class MapFormat {
  String get id;                     // stabil, steht in ForeignSource.formatId
  String get name;                   // „XMind"
  List<String> get extensions;       // ['xmind'] – ohne Punkt, klein, erste = Standard
  List<String> get mimeTypes;        // erste = Standard (Android, Web)
  bool get canRead;
  bool get canWrite;
  bool get saveInPlace => canWrite;  // Strg+S schreibt zurück (sonst „neue Map")
  Set<MapFeature> get writableFeatures;   // was ein Rundlauf erhält
  double sniff(Uint8List bytes, {String? fileName});          // 0 … 1 (SniffScore)
  MindMap read(Uint8List bytes, {String? title, SidecarFiles? sidecars});
  Uint8List write(MindMap map, {Uint8List? original, MapWriteOptions options});
  List<FormatLoss> losses(MindMap map, {MapWriteOptions options});
                                     // Standard: lossesOutside(map, writableFeatures)
  bool get hasTextExtras => false;   // Zusatzdaten abschaltbar (Mermaid, PlantUML)
  List<String> openNotes(MindMap map) => const [];  // Hinweis-Banner beim Öffnen
  void adopt(MindMap target, Uint8List written);  // Standard: Quellen per ID übernehmen
}
```

- **Nachbardateien** (`codec/sidecar_files.dart`): `read(…, sidecars:)` und
  `MapWriteOptions.sidecars` geben Zugriff auf Dateien neben der Map (Desktop:
  `DiskSidecars`, neue Dateien in `<map>_dateien/`; „Speichern unter" in einen anderen
  Ordner kopiert die gelesenen mit). Android und Web geben keine – `losses` muss dann
  melden, was ohne sie verloren geht (`options.sidecars == null`).
- **`MapWriteOptions.textExtras`** (Standard an): Areole-Zusatzdaten als Kommentar.
  Formate mit `hasTextExtras` bekommen im Format-Dialog ein Häkchen; `losses` berücksichtigt
  den Schalter.
- **`openNotes`**: kurze, ganze Sätze über das, was die Datei trägt, Areole aber nicht
  anzeigt („2 Gruppen bleiben erhalten, werden aber nicht angezeigt"). Die Shell zeigt sie
  als ausblendbares Banner „<Formatname>: Hinweis · Hinweis."

Alles **ohne `dart:io`** und ohne Flutter – nur Bytes (läuft auf Android, im Web und im
Konsolen-Modus). Dateien, Sperren, Sicherungen, Dialoge macht die App.

## 3. Konventionen

- **Zwischenmodell ist `MindMap`** (`lib/model/mind_map.dart`). Kein zweites Modell.
- **Verlustfrei zurückschreiben:** Beim Lesen hängt das Paket die Rohdaten jedes Elements
  an: `topic.source = ForeignSource('<id>', rohJsonOderXml)` (auch `MindMap.source`,
  `Relationship.source`, `Boundary.source`, `TopicImage.source`, `Attachment.source`).
  Der Writer holt sie mit `sourceOf(obj.source, id)`, **kopiert** sie und überschreibt nur
  Felder, die Areole kennt. Was Areole nicht darstellen kann (weitere Blätter, LaTeX,
  bedingte Stile …), bleibt so erhalten. Alternativ/zusätzlich liegt in `write` das
  `original` (Bytes beim Öffnen) bereit, z. B. für unbekannte ZIP-Einträge. Quellen
  anderer Formate (z. B. das XML einer .mmap) ignoriert der Writer: dann „neues Objekt".
- **IDs:** Original-IDs behalten (Links und Verbindungen bleiben gültig). Neue Zweige
  bekommen beim Schreiben eine gültige ID des Formats; Verweise mit umschreiben.
- **Medien:** Bilder und Anhänge nur über `map.ensureMedia().add(bytes, mimeType:, name:)`
  ablegen und über `map.media?.read(id)` lesen (`MapMedia`). Die Medien-ID ist eine GUID;
  den Originalpfad im Format (z. B. `resources/abc.png`) in der `ForeignSource` merken.
  Eine eigene Paket-Klasse (`MindMap.package`) DARF es geben, sie muss dann `MapMedia`
  umsetzen (z. B. `extends MemoryMedia`).
- **Symbole:** eigene Tabelle `const xyzIcons = IconMapping('<id>', [('FlagRed',
  'flag-red'), …])` (Areole-Namen siehe `areoleIconNames`). Nie unbekannte Werte in
  `Topic.icons` schreiben – sie bleiben in der `ForeignSource`, beim Schreiben eines nicht
  abbildbaren Areole-Symbols meldet `losses` es (`IconMapping.unmappedCount`).
- **Verlustliste:** `writableFeatures` ehrlich setzen. Hängt der Verlust vom Inhalt ab
  (Text-Formate: Zeilenumbrüche, Zeichen am Zeilenanfang), `losses` mit
  `lossesByRoundTrip(this, map, shape: …, notes: {…})` umsetzen. Bekannte Umformungen
  (freie Zweige → Hauptzweige) über `shape:` und `notes:` beschreiben.
- **Erkennung:** `sniff` schaut über `SniffInfo.of(bytes)` (ZIP-Einträge, XML-Wurzel,
  JSON-Schlüssel, erste Zeile) – nie nur auf die Endung. Eindeutige Kennung →
  `SniffScore.certain`, nur Endung → `extensionOnly`.
- **Meldungen:** `FormatException` bzw. `UnsupportedFormatException` mit Ursache und
  nächstem Schritt („Die Datei ist mit einem Passwort geschützt. In XMind ohne Passwort
  speichern und erneut öffnen.").
- **Keine Herstellernamen des Referenzprogramms** im Repo (Wächtertest
  `test/branding/no_vendor_names_test.dart`). Kennungen des .mmap-Formats nur über
  `lib/format/mmap/format_ids.dart`. Namen der Zielprogramme (XMind, Freeplane …) sind ok.
- **Fixtures:** selbst erzeugen (Testcode oder mit dem Originalprogramm gespeichert) oder
  MIT-lizenziert mit Hinweis. GPL-Dateien nicht ins Repo. Nie echte Daten.
- **Schwere Läufe** (kompletter `flutter test`, `flutter build`) nur unter
  `P:\tmp\areole-heavy.lock` (Ordner anlegen, sonst warten; danach löschen).

## 4. Tests mit dem Bausatz

```dart
import 'package:areole/format/xmind/xmind_format.dart';
import 'package:flutter_test/flutter_test.dart';
import '../_shared/format_test_kit.dart';

void main() {
  final kit = FormatTestKit(const XmindFormat());
  kit.fixtureTests({
    'kuechenspuele.xmind': (map) {
      expect(map.relationships, hasLength(4));          // 1. Fixture lesen
    },
  }, canonical: (b) => canonicalZip(b, ignore: {'metadata.json'}));  // 2.
  kit.standardTests();                                  // 3.–7.
}
```

| Nr. | Prüfung | Helfer |
|---|---|---|
| 1 | Fixture lesen: eigene Erwartungen je Datei | `fixtureTests({...})` |
| 2 | Unverändert zurückschreiben: Modell gleich, Datei semantisch gleich | `expectUnchanged`, `canonicalJson`/`canonicalXml`/`canonicalZip` |
| 3 | Rundlauf mit Änderung (Zweig neu + umbenannt) | `expectEdit` |
| 4 | Map mit allen Merkmalen → Format → zurück: verloren geht **genau**, was `losses` meldet | `expectLossesExact(fullFeatureMap())` |
| 5 | Kreuzmatrix: Beispiel-Maps und lokale Packlisten-Kopien | `standardTests` |
| 6 | Zufalls-Maps mit Sonderzeichen, stabil beim zweiten Rundlauf | `randomMap(seed)`, `RandomMapOptions` |
| 7 | Erkennung ohne, mit falscher und mit richtiger Endung | `expectSniffed` |

Bekannte Umformungen: `FormatTestKit(format, shape: floatingAsMainBranches)`. Reiner Text
ohne eindeutige Kennung: `sniffByContent: false`. Ein Fehlschlag in 4–6 zeigt das Merkmal
und die Stelle (`describeFeatureChanges`) – entweder das Format richtig machen oder den
Verlust ehrlich melden.

## 5. Definition of Done

- [ ] `flutter analyze` ohne Meldungen, alle Tests des Pakets grün, dazu
      `flutter test test/formats test/format test/branding`.
- [ ] Lesen und Schreiben mit Fixtures aus **dem Originalprogramm** (aktuelle Version);
      Herkunft in `test/fixtures/<id>/README.md`.
- [ ] Unverändert zurückgeschrieben: semantisch gleich (2.), unbekannte Teile erhalten.
- [ ] Verlustliste stimmt (4.–6.), Texte im Dialog verständlich („3 Termine").
- [ ] **Abnahme mit dem Originalprogramm**, portabel unter `P:\programs\<name>` (nichts
      ins System installieren; Web-Werkzeuge im Browser): eine von Areole geschriebene
      Datei (neue Map mit allen Merkmalen **und** eine bearbeitete Fixture) öffnet ohne
      Fehlermeldung, Inhalte sind da (Bildschirmfoto im Hintergrund, Skill
      `screenshot-window`), im Originalprogramm speichern, Areole liest sie wieder.
      Ergebnis in `docs/formats/<id>.md`.
- [ ] In der App geprüft: Öffnen (Dialog, Drag & Drop, Erkennung ohne Endung), Strg+S
      ins Format, Verlust-Dialog, „Speichern unter" mit Formatwahl.
- [ ] Keine gemeinsame Datei geändert (siehe 1.). CLAUDE.md-Notizen (3–6 Zeilen für den
      Abschnitt „Dateiformate") stehen im Abschlussbericht – das Integrationspaket führt
      sie zusammen.
- [ ] Commits mit `git -c user.name="Göran Hegenberg" -c user.email="goeran@intsode.com"`,
      ohne Co-Author-Zeilen.
