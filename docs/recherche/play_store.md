# Areole im Google Play Store – Recherche und Plan

Stand 04.11.2026 · App `com.intsode.areole` · Repo `P:\workspace_apps\aktuelle_apps\areole` (main `1ed1ff5`)
Nur recherchiert: Es wurde nichts geändert, nichts hochgeladen und kein Konto angefasst.
Keine Rechtsberatung. Richtlinien ändern sich, deshalb die verlinkten Google-Seiten vor dem Einreichen kurz gegenlesen.

---

## 0. Kurzfazit

| Thema | Stand | Handlungsbedarf |
|---|---|---|
| targetSdk / compileSdk | **36** (Flutter 3.47.2-Standard), minSdk 24 | keiner, erfüllt die Pflicht ab 31.08.2026 |
| 16-KB-Seitengröße | **erfüllt**: geprüft am Release-APK (zipalign `-P 16` ok, alle arm64/x86_64-`.so` mit ELF-Ausrichtung ≥ 0x4000), NDK 28.2, AGP 9.1 | keiner |
| AAB | noch nicht gebaut (nur APK) | `flutter build appbundle --release` |
| Signatur | Upload-Key vorhanden (SHA-256 `2F:29:0A:F8:…:E4:98`). **Das APK auf areole.intsode.com ist mit genau diesem Key signiert.** | **Göran muss entscheiden**, welchen App-Signaturschlüssel Play verwendet (§4.3) |
| Berechtigungen | Im Release-Manifest steht **keine einzige** Laufzeit- oder heikle Berechtigung, auch kein `INTERNET`. Es gibt nur die interne `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` von AndroidX. | keiner |
| Datenschutzerklärung | **fehlt**: `areole.intsode.com/datenschutz` liefert 404, und `intsode.com/datenschutzerklaerung/` erwähnt Areole nicht | **Pflicht**: Seite anlegen (§3.1) |
| Datensicherheit | „Keine Daten erhoben oder geteilt“ ist mit dem Code belegbar | in der Console ausfüllen |
| Store-Texte, Grafiken | Entwürfe in §2 und §6; das Icon 1024 liegt in `assets/icon/` | Feature-Grafik und Screenshots erstellen |
| Kontotyp | **unbekannt** | Göran prüft das in der Console. Bei einem privaten Konto, das nach dem 13.11.2023 angelegt wurde, gilt: **12 Tester × 14 Tage pro App** (§1.1) |
| DSA-Händlerstatus | Erklärung ab Nov. 2026, für bestehende Konten **bis 01.02.2027** | einmal pro Konto erklären (gilt auch für Kaktingo und Stachel) |
| Entwickler-Verifizierung | Bei der Neuanlage registriert Play den Paketnamen automatisch | Den Website-APK-Schlüssel ggf. als zusätzlichen Schlüssel registrieren (§1.3) |

**Dauer realistisch:** Mit einem **Organisationskonto** oder einem alten Privatkonto rund **3–10 Tage**. Mit einem **neuen Privatkonto** rund **3–4 Wochen**, weil der geschlossene Test 14 Tage dauert und danach zwei Google-Prüfungen folgen.

---

## 1. Voraussetzungen für eine neue App

### 1.1 Kontotyp und Testpflicht

- Die Pflicht gilt noch, ist aber kleiner geworden. Seit dem **11.12.2024** braucht es **12 Tester statt 20**. Diese müssen **14 Tage ohne Unterbrechung** im **geschlossenen** Test eingetragen sein. Interne Tests zählen nicht. Wer sich vorher abmeldet, zählt nicht.
  Danach stellt Göran den Antrag auf Produktionszugang mit Fragebogen. Quelle: [Play-Hilfe 14151465](https://support.google.com/googleplay/android-developer/answer/14151465).
- **Für wen:** Die Pflicht gilt nur für **private** Entwicklerkonten, die **nach dem 13.11.2023** angelegt wurden. Organisationskonten mit D-U-N-S-Nummer sind ausgenommen.
- **Pro App:** Die Hürde gilt für **jede neue App** einzeln. Dass Kaktingo oder Stachel im Konto liegen, hilft Areole nicht. Beide sind laut Memory bisher nur im **internen** Test, Produktionszugang also vermutlich noch nicht nachgewiesen. Quellen: [RevenueCat](https://www.revenuecat.com/blog/engineering/google-play-14-day), [PrimeTestLab 20→12](https://primetestlab.com/blog/google-play-changed-20-to-12-testers).
- **So prüft Göran es:** Play Console → Einstellungen → Entwicklerkonto → „Über dich“ / Kontodetails (Kontotyp und Erstellungsdatum). Alternativ zeigt das Dashboard der neuen App „Produktionszugang beantragen“ mit einem Tester-Zähler.
- **Ausweg Organisationskonto:** Ein privates Konto lässt sich umwandeln. Der Weg ist Entwicklerkonto → Über dich → **Kontotyp ändern**. Dafür braucht es eine D-U-N-S-Nummer (kostenlos bei Dun & Bradstreet, Vergabe dauert oft Tage bis Wochen), eine verifizierte Firmen-Website und ein **neues** Zahlungsprofil für die Organisation.
  Für INTSODE als Einzelunternehmen ist das möglich. Es lohnt sich aber erst, wenn mehrere Apps in Produktion sollen (Kaktingo, Stachel, Areole). Quellen: [snappai](https://snappai.co/blog/individual-vs-organization-developer-account), [Play-Hilfe 16260648](https://support.google.com/googleplay/android-developer/answer/16260648).
- **Tester:** Für Stachel gibt es die Tester-Listen „Kaktingo“ und „Göran“, und das Kaktingo-Team kann helfen. Es zählen nur Google-Konten, die sich über den Test-Link **angemeldet** haben.

### 1.2 Technische Pflichten

| Pflicht | Regel (Stand Nov. 2026) | Areole |
|---|---|---|
| Target API | Ab **31.08.2026** müssen neue Apps und Updates **API 36** (Android 16) ansprechen. Eine Verlängerung war bis 01.11.2026 möglich, ist also vorbei. Bestehende Apps brauchen mindestens 35, um sichtbar zu bleiben. [Play-Hilfe 11926878](https://support.google.com/googleplay/android-developer/answer/11926878) | targetSdk 36 ✓ |
| 16 KB Page Size | Pflicht für Apps mit targetSdk ≥ 35 auf 64-Bit-Geräten. Die Frist wurde mehrmals verschoben (11/2025 → 05/2026). Laut aktueller Doku werden Updates ohne 16-KB-Unterstützung **ab 01.02.2027** nicht mehr angenommen. [developer.android.com/16kb-page-size](https://developer.android.com/guide/practices/page-sizes) | ✓ geprüft (§4.1) |
| AAB | Neue Apps nur als Android App Bundle (seit 2021) | muss gebaut werden |
| Play App Signing | Für neue Apps Pflicht. Google hält den App-Signaturschlüssel, Göran signiert mit dem Upload-Key. [Play-Hilfe 9842756](https://support.google.com/googleplay/android-developer/answer/9842756) | Entscheidung zum Schlüssel, §4.3 |
| App-Qualität (neu) | **Ab Februar 2027** gelten Grenzwerte in Android Vitals: Speicher (Anonymous RSS + Swap), Bitmap-Speicher im Hintergrund und **DEX-Optimierung ≥ 25 % (R8)**. Wer sie überschreitet, wird schlechter sichtbar und kann eingeschränkt veröffentlichen. [Android-Blog 08/2026](https://android-developers.googleblog.com/2026/08/app-quality-memory-optimization-secure-onboarding.html) | R8 läuft schon (Flutter-Release, `mapping.txt` vorhanden). Den Speicher bei großen Maps nach dem Start in Vitals beobachten. |
| Zero-Tap-Sign-In | ab April 2027, nur für Apps mit Anmeldung | entfällt (kein Konto) |

### 1.3 Neue Pflichten 2026/27

**Android Developer Verification (betrifft Sideloading)**
- Ab **30.09.2026** schützt Android in Brasilien, Indonesien, Singapur und Thailand vor Apps unverifizierter Entwickler. **Ab 2027** gilt das weltweit auf zertifizierten Geräten. [developer.android.com/developer-verification](https://developer.android.com/developer-verification)
- Für Play-Entwickler ist die Identität über das bestehende Play-Konto schon verifiziert. Legt Göran eine **neue** App an, registriert Play den Paketnamen automatisch. [Guide Play Console](https://developer.android.com/developer-verification/guides/google-play-console)
- **Relevant für Areole:** Auf areole.intsode.com liegt ein APK, das mit dem **Upload-Key** signiert ist. Nimmt Play einen anderen App-Signaturschlüssel (Standard), sollte Göran den Upload-Key-Fingerabdruck bei „Android developer verification → Paketnamen → Schlüssel hinzufügen“ eintragen. Sonst lässt sich das Website-APK ab 2027 auf zertifizierten Geräten nicht mehr installieren. [Play-Hilfe 16762301 „Adding additional keys“](https://support.google.com/googleplay/android-developer/answer/16762301)

**DSA-Händlerstatus („Trader“)**
- Die Erklärung ist ab **November 2026** Pflicht. Neue Konten erklären sofort, **bestehende Konten bis 01.02.2027**. Wer das versäumt, riskiert gesperrte Updates und die Entfernung aus dem Store weltweit.
- Ab **01.03.2027** zeigt Play bei Händlern im EWR Kontaktdaten, Telefon, ggf. D-U-N-S, einen AGB-Link und eine Selbstverpflichtung an.
- Bei „kein Händler“ zeigt Play den Hinweis, dass Verbraucherrechte nicht gelten. Quellen: [Play-Hilfe 17594752](https://support.google.com/googleplay/android-developer/answer/17594752), [Ankündigung 29.10.2026](https://support.google.com/googleplay/android-developer/answer/18100766).
- Die Einschätzung aus den Stachel-Unterlagen (`stachel/docs/legal/play_und_apps.md` P6) gilt hier genauso. Göran veröffentlicht als INTSODE, und die App wirbt für sein Unternehmen. Das spricht für **„Händler“**.
  Die Erklärung gilt **einmal pro Konto** für alle Apps. Für die öffentliche Anzeige braucht Göran eine Telefonnummer, die öffentlich sein darf. Pro App ist ein AGB-/Nutzungsbedingungen-Link nötig. Für Areole genügt eine kurze Seite „Nutzungsbedingungen / Lizenz“ auf areole.intsode.com.

**Weitere Punkte aus der Ankündigung vom 29.10.2026**
- Die Regeln zu Standort, Kontakten, lokalem Netz und Anrufliste betreffen Areole nicht, weil die App keine dieser Berechtigungen nutzt.

---

## 2. Store-Eintrag

### 2.1 Felder und Limits

Quellen: [Play-Hilfe 9859152](https://support.google.com/googleplay/android-developer/answer/9859152) (Texte), [9866151](https://support.google.com/googleplay/android-developer/answer/9866151) (Grafiken), [Metadaten-Richtlinie 9898842](https://support.google.com/googleplay/android-developer/answer/9898842).

| Feld | Limit / Vorgabe | Vorschlag |
|---|---|---|
| App-Name | ≤ 30 Zeichen, keine Emojis, kein „Nr. 1“, „kostenlos“, „bester“ | DE „Areole – Mindmap & Checkliste“ (29) · EN „Areole – Mind Map & Checklist“ (29). Kurz: „Areole Mindmap“ (14) / „Areole Mind Map“ (15) |
| Kurzbeschreibung | ≤ 80 | siehe §2.2 |
| Beschreibung | ≤ 4000, keine anonymen Testimonials, keine Vergleiche mit anderen Apps/Marken, keine durchgehenden Großbuchstaben im Fließtext (Abschnittsüberschriften sparsam) | DE 1 903 / EN 1 723 Zeichen (§2.2) |
| App-Symbol | 512 × 512, PNG 32 Bit mit Alpha, ≤ 1 MB | aus `assets/icon/areole_icon_1024.png` verkleinern (volle Fläche, Play rundet ab) |
| Feature-Grafik | 1024 × 500, JPG oder PNG 24 Bit **ohne Alpha**; kein reines Weiß/Dunkelgrau | neu: Wortmarke + Map-Ausschnitt im INTSODE-Stil |
| Handy-Screenshots | 2–8; Seiten 320–3840 px; **lange Seite ≤ 2 × kurze Seite**; für Empfehlungen **≥ 4 Stück mit ≥ 1080 px** | 4–6 Stück, 1080 × 1920 (9:16). ⚠️ Ein Pixel-8-Screenshot (1080 × 2400) ist zu lang und muss auf 1080 × 1920 oder 1080 × 2160 zugeschnitten werden |
| Tablet 7"/10" | je mindestens 4, 1080–7680 px, 16:9 oder 9:16 | empfohlen, weil Areole ab 600 dp die Desktop-Oberfläche zeigt; Emulator „Pixel Tablet“ |
| Inhalt der Screenshots | echte App, **keine Geräterahmen, keine Play-Badges, keine fremden Marken/Figuren, kein „Best/#1“** | nur eigene Beispiel-Maps. In den Beispiel-Maps keine fremden Firmennamen und Links (in `sample_maps.dart` steht z. B. ein Fähr-Link). Keine fremden Vorlagen-Namen. |
| Video | optional, YouTube öffentlich oder nicht gelistet | weglassen |
| Kategorie | App → **Produktivität** (Alternative: Business) | |
| Tags | bis 5 aus Googles Liste | z. B. Mindmap, Notizen, Projektmanagement, Checkliste, Organisation |
| Kontakt-E-Mail | Pflicht, öffentlich | **info@intsode.com** (wie bei Stachel empfohlen) |
| Website | optional | https://areole.intsode.com |
| Datenschutz-URL | Pflicht | https://areole.intsode.com/datenschutz (neu anlegen, §3.1) |
| Preis | kostenlos | ⚠️ Eine kostenlose App kann man später nicht auf kostenpflichtig umstellen |
| Sprachen | Deutsch (Standard) + Englisch (en-US) | |

### 2.2 Entwürfe Store-Texte

Alle Längen sind nachgezählt (Unicode-Zeichen inkl. Leerzeichen). Die Funktionsliste stammt aus CLAUDE.md §4–§7 und von areole.intsode.com. **Vor dem Einreichen am Android-Gerät gegenprüfen**, ob jede genannte Funktion dort wirklich funktioniert, vor allem Präsentation, Gantt, Kanban, Drucken und Word-Export. Die Rechtschreibprüfung läuft nur unter Windows und ist deshalb bewusst nicht erwähnt.

**Titel**
- DE: `Areole – Mindmap & Checkliste` (29)
- EN: `Areole – Mind Map & Checklist` (29)

**Kurzbeschreibung**
- DE (Variante A, 71): `Mindmaps im .mmap-Format öffnen, bearbeiten und speichern – ohne Konto.`
- DE (Variante B, 80): `Mindmaps und Packlisten unterwegs bearbeiten. Offline, ohne Konto, ohne Werbung.`
- EN (Variante A, 75): `Open, edit and save mind maps in .mmap format – offline, no account needed.`
- EN (Variante B, 72): `Edit mind maps and packing lists on the go. Offline, no account, no ads.`

**Beschreibung DE (1 903 Zeichen)**

```text
Areole ist eine Mindmap-App für Android, die Mindmaps im .mmap-Format öffnet, bearbeitet und wieder speichert. Areole speichert verlustfrei: Was die App selbst nicht anzeigt, bleibt in der Datei erhalten. So könnt ihr eine Map am Schreibtisch anlegen und unterwegs auf dem Handy weiterbearbeiten.

DATEIEN BLEIBEN BEI EUCH
• Öffnen und Speichern über die Android-Dateiauswahl: interner Speicher, SD-Karte, Google Drive und andere Cloud-Ablagen
• „Öffnen mit“ und „Teilen“ aus Mail, Messenger und Dateimanager
• Speichert in dieselbe Datei zurück und legt vorher eine Sicherung an
• Speichert automatisch, wenn ihr die App verlasst
• „Zuletzt geöffnet“ mit Speicherort

MINDMAPS BEARBEITEN
• Zweige anlegen, verschieben, ein- und ausklappen
• Notizen mit Formatierung, Links, Anhänge, Bilder und Tags am Zweig
• Markierungen für Priorität und Fortschritt, Aufgaben mit Termin
• Verbindungen, Umrandungen und Anmerkungen
• Map-Designs, Nummerierung und Sortieren
• Vorlagen für neue Maps

CHECKLISTEN UND PACKLISTEN
• Abhak-Modus: eine Map wird zur Checkliste, die ihr mit dem Daumen abhakt
• Packlisten öffnen auf dem Handy direkt als Checkliste
• Aus einer alten Reise eine neue machen

ANSICHTEN
• Gliederung, Filter, Suchen und Ersetzen
• Fokus auf einen Zweig und Präsentation
• Gantt, Zeitplan, Kanban und Aufgabenliste

EXPORT UND DRUCKEN
• PNG, SVG, PDF, Word, HTML, Markdown, OPML, Text und CSV
• Drucken mit Seitenansicht

FÜR HANDY UND TABLET
• Langes Drücken öffnet das Menü eines Zweigs
• Zoomen mit zwei Fingern
• Hoch- und Querformat

DATENSCHUTZ
Areole braucht kein Konto und keinen Server. Die App hat keinen Internetzugriff, enthält keine Werbung, keine Tracker und keine Analyse-Dienste. Eure Maps bleiben auf eurem Gerät oder in der Ablage, die ihr selbst auswählt.

Areole gibt es auch für Windows und im Browser: areole.intsode.com

Fragen oder Wünsche? Schreibt an info@intsode.com.
```

**Description EN (1 723 characters)**

```text
Areole is a mind map app for Android that opens, edits and saves mind maps in the .mmap format. Areole saves losslessly: anything the app does not display stays in the file. Start a map at your desk and keep working on it on your phone.

YOUR FILES STAY WITH YOU
• Open and save through the Android file picker: internal storage, SD card, Google Drive and other cloud storage
• "Open with" and "Share" from email, messengers and file managers
• Saves back to the same file and keeps a backup copy first
• Saves automatically when you leave the app
• "Recent files" with their location

EDIT MIND MAPS
• Add, move, collapse and expand topics
• Formatted notes, links, attachments, images and tags on each topic
• Markers for priority and progress, tasks with due dates
• Relationships, boundaries and callouts
• Map themes, numbering and sorting
• Templates for new maps

CHECKLISTS AND PACKING LISTS
• Check-off mode turns a map into a checklist you tick with your thumb
• Packing lists open directly as a checklist on your phone
• Turn last year's trip into a new one

VIEWS
• Outline, filter, find and replace
• Focus on a topic and presentation mode
• Gantt, schedule, Kanban and task list

EXPORT AND PRINT
• PNG, SVG, PDF, Word, HTML, Markdown, OPML, plain text and CSV
• Print with page preview

MADE FOR PHONES AND TABLETS
• Long-press a topic to open its menu
• Pinch to zoom
• Portrait and landscape

PRIVACY
Areole needs no account and no server. The app has no internet access and contains no ads, no trackers and no analytics. Your maps stay on your device or in the storage you choose.

Areole is also available for Windows and in the browser: areole.intsode.com

Questions or ideas? Write to info@intsode.com.
```

Hinweise zu den Texten:
- **„Google Drive“** ist eine Google-Marke. Im Play Store ist sie unkritisch und sachlich richtig. Wer es ganz markenfrei will, schreibt „Cloud-Ablagen“.
- **„keinen Internetzugriff“** stimmt für den heutigen Stand, denn das Release-Manifest hat kein `INTERNET`. Links öffnen den externen Browser. Kommt je eine Online-Funktion dazu, müssen Text, Datensicherheit und Datenschutzerklärung angepasst werden.
- Die Großbuchstaben-Überschriften sind wie bei Stachel gewählt. Die Richtlinie verbietet Großbuchstaben nur als Stilmittel, Abschnittstitel werden in der Praxis akzeptiert. Wer sicher gehen will, schreibt sie normal, z. B. „Dateien bleiben bei euch“.

---

## 3. Richtlinien und Formulare (Play Console → „App-Inhalte“)

### 3.1 Datenschutzerklärung (Pflicht, auch ohne Datenerhebung)

- Google: „Even developers with apps that do not collect any user data must complete this form and provide a link to their privacy policy.“ [Play-Hilfe 10787469](https://support.google.com/googleplay/android-developer/answer/10787469)
- Die Erklärung muss öffentlich erreichbar sein, darf **kein PDF** sein und muss sich auf die App beziehen.
- **Heute:** Die Website verlinkt auf `intsode.com/datenschutzerklaerung/`. Dort kommt Areole nicht vor, und `areole.intsode.com/datenschutz` liefert 404.
- **Empfehlung:** eine eigene kurze Seite **https://areole.intsode.com/datenschutz** (statische Seite der Areole-Website), mit diesem Inhalt:
  1. Verantwortlicher: INTSODE, Göran Hegenberg, Anschrift, E-Mail (wie Impressum).
  2. Die App erhebt, speichert und überträgt keine personenbezogenen Daten an INTSODE oder Dritte. Sie hat kein Konto, keinen Server, keine Werbung, kein Tracking und keine Analyse. Die App hat keine Internet-Berechtigung.
  3. Lokal gespeichert werden Einstellungen, die Liste „Zuletzt geöffnet“ (Dateiname, Ort), Sicherungskopien geöffneter Maps (max. 20, App-Speicher) und Kopien von Dateien aus „Teilen“ (Ordner „Eingang“). Die Daten liegen nur auf dem Gerät und verschwinden beim Deinstallieren.
  4. Dateizugriff läuft nur über die Android-Dateiauswahl (Storage Access Framework) auf Dateien, die der Nutzer selbst wählt. Die App liest keinen Speicher ohne diese Auswahl.
  5. **Android-Sicherung:** Android kann App-Daten in die Google-Sicherung des Nutzers übernehmen, wenn er das in den Systemeinstellungen eingeschaltet hat. INTSODE hat darauf keinen Zugriff. (Siehe §4.2 zu `allowBackup`.)
  6. Google Play selbst verarbeitet Daten beim Download und bei Absturzberichten über Android. Dafür gilt die Datenschutzerklärung von Google (Link).
  7. Website areole.intsode.com: Server-Logs, Hoster, Cookies – diesen Abschnitt aus der INTSODE-Erklärung übernehmen oder dorthin verlinken.
  8. Betroffenenrechte, Beschwerderecht (Sächsische Datenschutzbeauftragte), Stand/Datum.
- **Nebenbefund Impressum:** Die Website verlinkt das Impressum auf `intsode.com/kontakt/`. Laut Stachel-Prüfung (L7) steht das Impressum auf `intsode.com/ueber-uns/`. Göran sollte das prüfen und den Link der Areole-Website ggf. anpassen.
- Bekannter Befund aus der Stachel-Prüfung: intsode.com lädt Google Fonts. Das betrifft die INTSODE-Erklärung, nicht die App.

### 3.2 Datensicherheitsformular

Belegt durch das Release-Manifest (`build/app/intermediates/merged_manifests/release/…`) und `pubspec.yaml`. Es gibt kein Analytics-, Crash- oder Werbe-SDK und kein Firebase. Die Plugins sind `file_picker`, `shared_preferences`, `path_provider`, `printing`, `url_launcher` und `pasteboard`, alle lokal.

| Frage | Antwort |
|---|---|
| Erhebt oder teilt Ihre App erforderliche Nutzerdatentypen? | **Nein**. Das Formular endet damit; Verschlüsselungs- und Löschfragen erscheinen dann nicht. |
| Konto-Löschung (Web-Link) | entfällt, weil die App keine Konten anlegen lässt |
| Ergebnis im Store | „Keine Daten werden mit Drittanbietern geteilt“ / „Keine Daten erhoben“ |

Begründung nach Google-Definition: Daten, die nur auf dem Gerät verarbeitet und nicht übertragen werden, gelten nicht als „erhoben“ (On-device processing, 10787469). Teilen und Export geben Dateien über Android an eine App weiter, die der Nutzer selbst wählt. Das ist eine Handlung des Nutzers und keine Übertragung an den Entwickler.

### 3.3 Weitere Punkte unter „App-Inhalte“

| Punkt | Antwort für Areole |
|---|---|
| **Datenschutzerklärung** | URL aus §3.1 |
| **App-Zugriff** | „Alle Funktionen sind ohne besondere Zugriffsrechte verfügbar“ (kein Login). Für Prüfer optional ein Hinweis: „Neue Map“ oder Beispiel-Map über die Startseite |
| **Werbung** | Nein |
| **Inhaltsbewertung (IARC)** | Kategorie „Alle anderen App-Typen“ / Dienstprogramm-Produktivität. Gewalt, Sexualität, Sprache, Drogen, Glücksspiel: **Nein**. **Interaktion zwischen Nutzern: Nein** (keine Funktion in der App; Teilen über das Android-Menü ist keine Nutzer-Interaktion). Standort teilen: Nein. Digitale Käufe: Nein. Uneingeschränkter Internetzugang: Nein. **Erwartet: USK 0 / PEGI 3 / IARC 3+, ohne Zusatzhinweise** |
| **Zielgruppe** | Empfehlung **13+** (Häkchen bei 13–15, 16–17, 18+). „Spricht die App Kinder an?“ → Nein. Unter 13 auszuwählen löst die Families-Richtlinie aus (Zusatzprüfung). Weil Areole keine Daten erhebt, wäre das machbar, bringt aber nichts. 18+ wie bei Stachel ginge auch, ist bei Areole aber unnötig, weil es keine Konten und keine UGC gibt. |
| **Nachrichten-App** | Nein |
| **Gesundheits-Apps-Erklärung** | Pflicht für **alle** Apps → „Meine App hat keine Gesundheitsfunktionen“ ([Hinweis](https://www.closetesting.in/blog/play-console-app-content-declarations)) |
| **Finanzfunktionen-Erklärung** | Pflicht für alle Apps → „Keine Finanzfunktionen“ ([Play-Hilfe 13849271](https://support.google.com/googleplay/android-developer/answer/13849271)) |
| **Werbe-ID** | „Nein, nutzt keine Werbe-ID“ (`AD_ID` nicht im Manifest) |
| **Behörden-App / COVID / Foreground-Service / genaue Wecker / Foto-Video-Berechtigungen** | alles entfällt |
| **UGC-Richtlinie** | entfällt (keine Inhalte, die andere Nutzer in der App sehen) |

### 3.4 Berechtigungen (AndroidManifest)

- `android/app/src/main/AndroidManifest.xml` und das zusammengeführte Release-Manifest enthalten **keine** `uses-permission` außer der AndroidX-internen `com.intsode.areole.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`. Darin stehen **kein** `INTERNET`, **kein** Speicherzugriff (`READ/WRITE_EXTERNAL_STORAGE`, `MANAGE_EXTERNAL_STORAGE`), **kein** `QUERY_ALL_PACKAGES` und **kein** `AD_ID`. Der Dateizugriff läuft komplett über SAF. Deklarationspflichtige Berechtigungen gibt es damit nicht.
- `<queries>` nennt nur gezielte Intents (`PROCESS_TEXT`, `VIEW https`, `SENDTO mailto`). Das ist zulässig.
- Provider: `PrintFileProvider` (Plugin printing) und `InitializationProvider`, beide nicht exportiert. Unkritisch.

### 3.5 Markenrecht und Beschreibung der Kompatibilität

- **Regel von Göran und Play-Richtlinie:** Play verbietet Marken Dritter, wenn sie Verwechslung oder eine Verbindung nahelegen ([IP-Richtlinie 9888072](https://support.google.com/googleplay/android-developer/answer/9888072)) sowie Vergleiche mit anderen Apps/Marken ([Metadaten 9898842](https://support.google.com/googleplay/android-developer/answer/9898842)). Der Name des Herstellers und seines Programms bleibt deshalb aus Titel, Texten, Screenshots, Feature-Grafik und Tags heraus. Das gilt auch für Schreibweisen mit Versionsnummer.
- **Kompatibilität beschreiben ohne Namen:**
  - „öffnet und speichert Mindmaps im **.mmap-Format**“
  - „verlustfrei: Was Areole nicht anzeigt, bleibt in der Datei erhalten“
  - „Maps vom Schreibtisch unterwegs weiterbearbeiten“
  - „tauscht Dateien mit Desktop-Mindmap-Programmen aus, die das .mmap-Format nutzen“ (das ist die vorsichtigste Formulierung, die über das Format hinausgeht)
  - **Vermeiden:** „kompatibel mit …“, „Alternative zu …“, „wie …“, „Viewer für …“, „offiziell“, „zertifiziert“. Auch Logos oder nachgebaute Oberflächen der Referenz gehören nicht in Screenshots.
- **„.mmap“:** Eine Dateiendung ist eine technische Formatangabe und beschreibt ein Merkmal, kein Herkunftszeichen. Ein Markeneintrag für „.mmap“ oder „MMAP“ ist mir nicht bekannt. Eine DPMA/EUIPO-Suche wurde nicht gemacht und wäre ein Fünf-Minuten-Check für Göran. Die Endung sachlich zu nennen gilt als unproblematisch.
- **Technische Fundstelle, nicht im Store sichtbar:** Das Manifest registriert den herstellerspezifischen MIME-Typ `application/vnd.<hersteller>.<produkt>` für „Öffnen mit“. Das ist eine technische Kennung, die Android-Apps für die Dateizuordnung brauchen. Sie erscheint nicht im Store-Eintrag und ist kein Markengebrauch im Sinne der Richtlinie. Sie kann bleiben.
- In der App ist ein Wächtertest für Herstellernamen in sichtbaren Texten vorhanden (`b390cc6`). Die Vorlagen-Galerie liest fremde Vorlagen nur unter Windows aus einem installierten Programmordner. Auf Android ist dieser Bereich leer, und die App liefert keine fremden Vorlagen mit.
- Eigener Name: Für „Areole“ ist (soweit bekannt) keine Markenrecherche gemacht. Göran sollte DPMA/EUIPO in Klasse 9 kurz prüfen, bevor der Name im Store steht.

---

## 4. Technische Prüfung im Repo

### 4.1 Was erfüllt ist (geprüft am 04.11.2026)

| Punkt | Befund | Beleg |
|---|---|---|
| targetSdk / compileSdk | 36 / 36 | `aapt2 dump badging` am Release-APK; Flutter `FlutterExtension.kt` |
| minSdk | 24 (Android 7.0) | `build.gradle.kts`: `maxOf(flutter.minSdkVersion, 24)` |
| 16 KB | **erfüllt**: `zipalign -c -P 16 -v 4` → „Verification successful“; ELF-LOAD-Ausrichtung arm64/x86_64: libflutter/libapp 0x10000, libdartjni/libdatastore_shared_counter 0x4000; `extractNativeLibs=false` | Build-Tools 36.0.0, APK vom 04.11. 13:09 |
| Toolchain | AGP 9.1.0, Gradle 9.3.1, Kotlin 2.4.0, NDK 28.2 (r28 richtet standardmäßig auf 16 KB aus) | `settings.gradle.kts`, Wrapper |
| Version | `1.0.0+1` → versionName 1.0.0, versionCode 1 | `pubspec.yaml` |
| Signatur | Release mit Upload-Key über `android/key.properties` (gitignored), Fallback Debug | `app/build.gradle.kts` |
| R8 | aktiv (Flutter-Release, `outputs/mapping/release/mapping.txt`) | wichtig für die DEX-Regel ab 02/2027 |
| Adaptives Icon | `mipmap-anydpi-v26/ic_launcher.xml` mit Hintergrund (Farbe) und Vordergrund, alle Dichten | ✓, **aber ohne `<monochrome>`** |
| Predictive Back | `android:enableOnBackInvokedCallback="true"`; Dart nutzt `PopScope`/`onPopInvokedWithResult` (`mobile_back_scope.dart`), kein `WillPopScope` | ✓ |
| Edge-to-Edge | Flutter 3.47 zeichnet ab API 35 randlos; die Shell nutzt `SafeArea`, Sheets und Dialoge ebenfalls; Präsentation schaltet `immersiveSticky` ↔ `edgeToEdge` | ✓ im Code, am Gerät mit API 36 noch nicht gesehen |
| Große Bildschirme | keine Ausrichtungs- oder Größensperre im Manifest (Android 16 ignoriert Sperren ab 600 dp) | ✓ |
| Native Libs / ABIs | arm64-v8a, armeabi-v7a, x86_64; APK 74 MB (fett), als AAB pro Gerät deutlich kleiner | ✓ |

### 4.2 Was fehlt bzw. konkrete Änderungen

**Pflicht vor dem Einreichen**
1. **AAB bauen:** `flutter build appbundle --release` (mit Heavy-Lock wie in CLAUDE.md). Danach liegt `build/app/outputs/bundle/release/app-release.aab` vor.
   Prüfen mit `bundletool dump config --bundle=app-release.aab | grep alignment` → `PAGE_ALIGNMENT_16K`. Nach dem Upload zeigt der App-Bundle-Explorer „16 KB unterstützt“.
2. **versionCode festlegen:** Play verlangt pro Upload einen höheren versionCode. Hinweis: Sideload-Nutzer mit versionCode 1 bekommen ein Play-Update nur, wenn Play einen höheren versionCode hat **und** der Signaturschlüssel gleich ist (§4.3). Empfehlung: den ersten Play-Upload als `1.0.1+2` oder später bauen.
3. **Datenschutzseite** `areole.intsode.com/datenschutz` erstellen und deployen (§3.1). Das ist eine Website-Änderung, keine App-Änderung.

**Empfohlen (kein Play-Muss)**
4. **„Über Areole“ in der App** mit Version, Links zu Datenschutz und Impressum, sowie **Lizenzen** über `showLicensePage`. Die Inter-Schrift (OFL) muss ihre Lizenz mitliefern. `assets/fonts/OFL-Inter.txt` liegt im Repo, ist aber nicht als Asset eingebunden. Lösung: per `LicenseRegistry.addLicense` registrieren.
   In `lib/` gibt es weder `showLicensePage` noch `LicenseRegistry`. Das ist dieselbe Lücke, die bei Stachel als „HOCH (Lizenzverstoß)“ eingestuft wurde.
5. **Monochromes Icon-Layer** für Android-13-Designsymbole: `<monochrome android:drawable="@mipmap/ic_launcher_monochrome"/>` in `ic_launcher.xml` plus PNGs aus `tool/icon/make_icon.py`. Die Stachel-Vorlage dafür liegt in `stachel/docs/store/graphics/adaptive/`.
6. **Android-Sicherung bewusst einstellen:** `allowBackup` ist nicht gesetzt, also aktiv. Gesichert würden auch `<appSupport>/backups` (bis 20 Map-Kopien) und `Eingang/`, und das Kontingent der Auto-Sicherung liegt bei 25 MB.
   Vorschlag: `android:dataExtractionRules` / `android:fullBackupContent` so setzen, dass nur Einstellungen gesichert werden und die Ordner `backups` und `Eingang` nicht. In der Datenschutzerklärung beschreiben.
7. **Test auf API 36** (Emulator-Image Android 16 zusätzlich zum vorhandenen `Pixel_8_API_35`). Dabei Gesten- und 3-Tasten-Navigation, randlose Darstellung, die Zurück-Geste (Predictive-Back-Animation ab Startseite) und den 16-KB-Emulator („Google APIs Experimental 16 KB Page Size“) prüfen.
8. **Bekannte Play-Warnung:** Bei Flutter-Apps meldet die Console oft „Ihre App verwendet eingestellte APIs für randlose Darstellung“ (`Window.setStatusBarColor` …), ausgelöst durch die Flutter-Engine. Die Warnung blockiert nichts und kann ignoriert werden ([flutter#175262](https://github.com/flutter/flutter/issues/175262)).
9. **Website nach dem Start:** Den Play-Button einschalten (`build_site.py --play <URL>`, Kommentar im HTML) und das Website-APK passend zur Schlüssel-Entscheidung aus §4.3 ersetzen.

### 4.3 Entscheidung: App-Signaturschlüssel (wegen des Website-APKs)

Das APK `areole-1.0.0.apk` auf areole.intsode.com ist mit dem **Upload-Key** signiert (SHA-256 `2f290af8…f96ae498`, geprüft mit `apksigner`). Ein Android-Gerät aktualisiert eine App nur mit gleicher Signatur. Göran hat zwei Möglichkeiten:

| Variante | Ablauf | Folgen |
|---|---|---|
| **A – Google erzeugt den Schlüssel (Standard, empfohlen)** | Beim ersten Release in der Console „Von Google generierter Schlüssel“ wählen; der vorhandene Keystore bleibt Upload-Key | Wer das Website-APK installiert hat, bekommt **keine** Play-Updates und muss einmal deinstallieren. Map-Dateien bleiben erhalten, weil sie im Nutzerspeicher liegen; „Zuletzt geöffnet“ geht verloren. Künftig auf der Website das **von Play signierte universelle APK** anbieten (App-Bundle-Explorer → Download). Dann sind Website und Play gleich signiert. Den Upload-Key-Fingerabdruck für die Entwickler-Verifizierung als zusätzlichen Schlüssel registrieren, solange alte APKs im Umlauf sind |
| **B – vorhandenen Schlüssel als App-Signaturschlüssel hochladen** | In der Console „Anderen App-Signaturschlüssel verwenden“ → mit dem PEPK-Tool verschlüsselt exportieren und hochladen → **neuen** Upload-Key anlegen und hinterlegen | Website- und Play-Version sind gleich signiert, Sideload-Nutzer bekommen Play-Updates. Der Schlüssel lag aber schon lokal, und für spätere Funktionen (Key-Upgrade) ist ein Google-Schlüssel sauberer. Die Keystore-Datei muss dafür angefasst werden, das macht nur Göran |

Weil das Website-APK erst seit wenigen Tagen online ist und vermutlich kaum Installationen hat: **Variante A**. Die Entscheidung lässt sich nach dem ersten Upload nicht mehr ändern.

---

## 5. Ablauf-Plan

Legende: **[A]** kann ein Agent per Code/Datei vorbereiten · **[G]** macht Göran in der Play Console bzw. entscheidet · **[G+H]** Göran zusammen mit der Hauptsitzung im Browser (Playwright-Profil, Play Console ist dort eingeloggt; ein AAB-Upload geht per `setInputFiles`, die Datei muss dafür vorher nach `C:\Users\goeran\.playwright-mcp\`)

### Phase 0 – Entscheidungen (Göran, ca. 15 min)
1. **[G]** Kontotyp und Erstellungsdatum ansehen. Ist es ein privates Konto nach dem 13.11.2023 → Testpflicht. Ggf. Umwandlung in ein Organisationskonto erwägen (D-U-N-S).
2. **[G]** App-Name (lang oder kurz), Kontakt-E-Mail (info@ vs. goeran@), Zielgruppe 13+ oder 18+.
3. **[G]** Signaturschlüssel: Variante A oder B (§4.3).
4. **[G]** DSA-Händlerstatus (empfohlen: Händler) und eine öffentliche Telefonnummer, falls das noch nicht für Stachel/Kaktingo erklärt ist.

### Phase 1 – Vorbereitung durch Agenten (ca. 1,5–3 h Agenten-Laufzeit, parallel möglich)
5. **[A]** Datenschutzseite `areole.intsode.com/datenschutz` und Seite „Nutzungsbedingungen / Lizenz“ schreiben und zur Freigabe vorlegen. Göran gibt frei, dann deployen. Den Impressum-Link der Website prüfen.
6. **[A]** App: „Über Areole“ mit Lizenzen, Datenschutz und Impressum; Monochrom-Icon; Backup-Regeln (§4.2 Nr. 4–6). Dazu Tests, `flutter analyze` und ein Emulator-Lauf auf API 35 und 36.
7. **[A]** Version auf `1.0.1+2` (o. ä.), AAB bauen, 16-KB- und Signatur-Prüfung, AAB nach `C:\Users\goeran\.playwright-mcp\` kopieren.
8. **[A]** Store-Grafiken: Icon 512 aus `areole_icon_1024.png`, Feature-Grafik 1024×500 (24 Bit ohne Alpha). Vorlage ist `stachel/docs/store/tools/render_graphics.mjs`.
9. **[A]** Screenshots: Emulator Pixel 8 (API 36), Beispiel-Maps ohne fremde Marken, 4–6 Motive, z. B.:
   1. Map mit Zweigen
   2. Packliste im Abhak-Modus
   3. Zweig-Menü per Langdruck
   4. Export-Dialog
   5. Gantt oder Kanban
   6. Dateiauswahl / „Zuletzt geöffnet“

   Auf 1080×1920 zuschneiden. Tablet-Screenshots mit dem AVD „Pixel Tablet“. Alternative: `flutter test test/mobile --dart-define=SHOTS=true` und die Bilder auf das Store-Format bringen. Echte App-Aufnahmen sind sicherer.
10. **[A]** Ordner `docs/store/` im Areole-Repo anlegen: Listing DE/EN (§2.2), Formular-Antworten (§3), Grafiken. Das entspricht der Stachel-Struktur.

### Phase 2 – App anlegen und interner Test (Göran + Hauptsitzung, ca. 60–90 min)
11. **[G+H]** Play Console → „App erstellen“: Name, Standardsprache Deutsch, App, kostenlos, Erklärungen bestätigen. Der Paketname `com.intsode.areole` wird beim ersten Upload festgelegt und für die Entwickler-Verifizierung registriert.
12. **[G+H]** „App-Inhalte“ ausfüllen: Datenschutz-URL, App-Zugriff, Werbung, IARC-Fragebogen, Zielgruppe, Datensicherheit, Gesundheit, Finanzen, Werbe-ID, Nachrichten-App, Behörden.
13. **[G+H]** „Haupt-Store-Eintrag“ DE und Übersetzung EN: Texte, Grafiken, Kategorie Produktivität, Kontakt.
14. **[G+H]** Interner Test → Release erstellen → bei Play App Signing Variante A oder B wählen → AAB hochladen → Release-Notizen (≤ 500 Zeichen) → veröffentlichen. Der interne Test ist meist **in Minuten** verfügbar.
15. **[G]** Ggf. den Upload-Key-Fingerabdruck unter „Android developer verification → Paketnamen“ als zusätzlichen Schlüssel eintragen (Variante A).
16. **[A]/[G]** Installation aus Play auf einem Testgerät/Emulator mit Testkonto (nicht Görans Handy) prüfen. Dabei Pre-Launch-Bericht und Vitals-Warnungen ansehen.

### Phase 3 – geschlossener Test (nur bei Testpflicht)
17. **[G+H]** Track „Geschlossener Test“ anlegen, Tester-Liste (≥ 12 Google-Konten; Liste „Kaktingo“ wiederverwenden bzw. erweitern), Länder, Release aus dem internen Test übernehmen, zur Prüfung senden. **Prüfung bei neuen Apps: einige Stunden bis ca. 7 Tage.**
18. **[G]** Den Testern den Opt-in-Link schicken. Alle müssen beitreten **und dabeibleiben**, damit 14 Tage zusammenkommen. Erste Tester-Rückmeldungen sammeln, weil der Fragebogen danach fragt. Ein Update mit kleinen Verbesserungen in dieser Zeit wirkt sich positiv aus.
19. **[G]** Nach 14 Tagen: Dashboard → „Produktionszugang beantragen“ → Fragebogen (Testablauf, Feedback, Zielgruppe, Bereitschaft). **Antwort meist innerhalb von 7 Tagen.** [A] kann die Antworten vorformulieren.

### Phase 4 – Produktion
20. **[G+H]** Produktion → Release (gleiches AAB oder neuer versionCode), Länder auswählen (alle oder EWR+CH), gestaffelter Rollout optional, zur Prüfung senden. **Prüfung: Stunden bis ca. 7 Tage** (bei der ersten Produktionsversion eher länger).
21. **[A]** Nach der Freigabe: Play-Button auf areole.intsode.com einschalten, Website-APK durch das von Play signierte universelle APK ersetzen (Variante A), CLAUDE.md §7 und Memory nachziehen.

### Zeitbedarf gesamt

| Szenario | Arbeit | Wartezeit Google | Kalenderzeit |
|---|---|---|---|
| Organisationskonto oder Konto ohne Testpflicht | ca. 3–4 h Agenten + 1,5 h Göran | Produktionsprüfung 1–7 Tage | **ca. 3–10 Tage** |
| Privates Konto nach 13.11.2023 | dazu ca. 30 min Göran für Tester und Fragebogen | Prüfung geschlossener Test 1–7 T. + **14 T. Test** + Antrag bis 7 T. + Produktionsprüfung 1–7 T. | **ca. 3–4 Wochen** |
| Umwandlung in ein Organisationskonto | D-U-N-S beantragen, Zahlungsprofil, Umwandlung | D-U-N-S oft 1–4 Wochen | lohnt sich nur, wenn mehrere Apps in Produktion sollen |

---

## 6. Vorlagen aus dem Stachel-Repo, die wiederverwendet werden können

- `stachel/docs/store/play_listing_de.md`: Aufbau des Listings, Prüfung der Texte gegen den Code, Grafik-Tabelle.
- `stachel/docs/store/data_safety.md` §5/§6: IARC- und Zielgruppen-Antworten. Für Areole ändern sich zwei Punkte: Interaktion = **Nein**, Zielgruppe ist ohne Konto auch 13+ möglich.
- `stachel/docs/legal/play_und_apps.md`: Testpflicht (P7), DSA-Händler (P6), Lizenzhinweise (P8). Für Areole entfallen UGC (P1) und Konto-Löschung (P2).
- `stachel/docs/store/tools/render_graphics.mjs`: Icon 512 und Feature-Grafik. `graphics/adaptive/` dient als Vorlage für das Monochrom-Icon.

---

## 7. Quellen

- Testpflicht: https://support.google.com/googleplay/android-developer/answer/14151465 · https://www.revenuecat.com/blog/engineering/google-play-14-day · https://primetestlab.com/blog/google-play-changed-20-to-12-testers
- Kontotyp ändern: https://support.google.com/googleplay/android-developer/answer/16260648 · https://snappai.co/blog/individual-vs-organization-developer-account
- Target API: https://support.google.com/googleplay/android-developer/answer/11926878
- 16 KB: https://developer.android.com/guide/practices/page-sizes
- Play App Signing: https://support.google.com/googleplay/android-developer/answer/9842756
- App-Qualität 2027: https://android-developers.googleblog.com/2026/08/app-quality-memory-optimization-secure-onboarding.html
- Entwickler-Verifizierung: https://developer.android.com/developer-verification · https://developer.android.com/developer-verification/guides/google-play-console · https://support.google.com/googleplay/android-developer/answer/16762301
- DSA-Händlerstatus: https://support.google.com/googleplay/android-developer/answer/17594752 · https://support.google.com/googleplay/android-developer/answer/18100766
- Store-Eintrag / Grafiken / Metadaten: https://support.google.com/googleplay/android-developer/answer/9859152 · https://support.google.com/googleplay/android-developer/answer/9866151 · https://support.google.com/googleplay/android-developer/answer/9898842
- Geistiges Eigentum: https://support.google.com/googleplay/android-developer/answer/9888072
- Datensicherheit: https://support.google.com/googleplay/android-developer/answer/10787469
- Finanzfunktionen: https://support.google.com/googleplay/android-developer/answer/13849271 · Gesundheit/App-Inhalte: https://www.closetesting.in/blog/play-console-app-content-declarations
- Flutter-Warnung randlose Darstellung: https://github.com/flutter/flutter/issues/175262
