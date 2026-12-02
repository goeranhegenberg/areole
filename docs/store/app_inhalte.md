# Google Play – App-Inhalte: Datensicherheit, Inhaltsbewertung, Zielgruppe (Areole)

Stand 2026-11-04, Version 1.1.0 (versionCode 3). Abgeleitet aus dem Code und dem Manifest der gebauten AAB
(`bundletool dump manifest`). Antworten so in die Play Console (Richtlinien → App-Inhalte) übernehmen. Ändert sich die App
(neue Berechtigung, Online-Funktion, SDK), diese Datei, die Datenschutzerklärung (`tool/website/site/datenschutz.html`)
und das Formular nachziehen. Hintergrund und Quellen: `docs/recherche/play_store.md` §3.

## 1. Belege aus dem Code

- **Berechtigungen (Release-Manifest der AAB):** nur `com.intsode.areole.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`
  (AndroidX-intern, nicht deklarationspflichtig). **Kein** `INTERNET`, kein Speicherzugriff, kein `QUERY_ALL_PACKAGES`,
  kein `AD_ID`, keine Laufzeit-Berechtigungen.
- **Plugins:** `file_picker`, `shared_preferences`, `path_provider`, `printing`, `url_launcher`, `pasteboard` – alle lokal.
  Kein Analytics-, Crash-, Werbe- oder Firebase-SDK.
- **Dateien:** nur über die Android-Dateiauswahl (SAF), „Öffnen mit“ und „Teilen“.
- **Lokal gespeichert:** „Zuletzt geöffnet“ (SharedPreferences), Sicherungskopien (`files/backups`, ≤ 20 je Datei), Eingang
  (`app_flutter/Eingang`), eigene Vorlagen (`files/Vorlagen`), Map-Teile (`files/Map-Teile`), Cache.
- **Android-Sicherung:** `allowBackup="true"` mit `data_extraction_rules.xml`/`backup_rules.xml`: gesichert werden nur
  `files/Vorlagen` und `files/Map-Teile`.
- **Links** öffnen den externen Browser bzw. die Mail-App (`url_launcher`, `LaunchMode.externalApplication`).

## 2. Datensicherheit

| Frage | Antwort |
|---|---|
| Erhebt oder teilt deine App erforderliche Nutzerdatentypen? | **Nein** |
| (Folgefragen zu Verschlüsselung, Löschung, Datentypen) | erscheinen nach „Nein“ nicht |
| Konto-Erstellung / Web-Link zum Löschen | entfällt (Areole hat keine Konten) |
| Ergebnis im Store | „Keine Daten werden mit Drittanbietern geteilt“ · „Keine Daten erhoben“ |

Begründung: Daten, die nur auf dem Gerät verarbeitet werden, gelten bei Google nicht als „erhoben“. Teilen, Export und
Drucken geben Dateien über Android an eine App weiter, die der Nutzer selbst auswählt; das ist keine Übertragung an den
Entwickler. Die Android-Sicherung verwaltet Google im Konto des Nutzers (System-Funktion, nicht die App).

## 3. Inhaltsbewertung (IARC-Fragebogen)

| Frage | Antwort |
|---|---|
| E-Mail-Adresse für IARC | info@intsode.com |
| Kategorie | **Alle anderen App-Typen** (Dienstprogramm, Produktivität, Kommunikation …) – *nicht* Spiel, *nicht* soziale Netzwerke |
| Gewalt, Blut, Angst | Nein |
| Sexuelle Inhalte, Nacktheit | Nein |
| Vulgäre Sprache, Schimpfwörter | Nein |
| Drogen, Alkohol, Tabak | Nein |
| Glücksspiel, simuliertes Glücksspiel | Nein |
| Können Nutzer miteinander interagieren oder Inhalte austauschen? | **Nein** (keine Funktion in der App; „Teilen“ über das Android-Menü zählt nicht) |
| Teilt die App den Standort des Nutzers mit anderen? | Nein |
| Erlaubt die App den Kauf digitaler Güter? | Nein |
| Uneingeschränkter Internetzugang (Browser, Suchmaschine)? | Nein |
| Enthält die App Inhalte von Nutzern, die anderen gezeigt werden? | Nein |
| **Erwartetes Ergebnis** | USK ab 0 · PEGI 3 · IARC 3+ · ESRB Everyone, ohne Zusatzhinweise |

## 4. Zielgruppe und Inhalte

| Frage | Antwort |
|---|---|
| Altersgruppen der Zielgruppe | **13–15, 16–17, 18 und älter** (nicht „unter 13“: das würde die Families-Richtlinie mit Zusatzprüfung auslösen) |
| Könnte die App Kinder ansprechen? / Ist sie für Kinder bestimmt? | Nein |
| Store-Eintrag spricht Kinder an? | Nein |

Alternative: nur „18 und älter“ (wie Stachel). Bei Areole nicht nötig, weil es weder Konten noch Inhalte anderer Nutzer gibt.

## 5. Weitere Erklärungen unter „App-Inhalte“

| Punkt | Antwort |
|---|---|
| Datenschutzerklärung | **https://areole.intsode.com/datenschutz/** |
| App-Zugriff | „Alle Funktionen sind ohne besondere Zugriffsrechte verfügbar“ (keine Anmeldung). Optional als Hinweis für Prüfer: „Start → Beispiel“ öffnet eine Beispiel-Map, „Neue Map“ eine leere. |
| Werbung | **Nein**, die App enthält keine Werbung |
| Werbe-ID | **Nein**, die App verwendet keine Werbe-ID |
| Nachrichten-App | Nein |
| Gesundheits-Apps | „Meine App hat keine Gesundheitsfunktionen“ |
| Finanzfunktionen | „Meine App bietet keine Finanzfunktionen“ |
| Behörden-App | Nein |
| COVID-19-App | Nein |
| Nachrichten (News) | Nein |
| Dienst im Vordergrund, genaue Wecker, Fotos/Videos, Bedienungshilfen-API | entfällt (keine dieser Berechtigungen) |

## 6. Store-Einstellungen

| Feld | Wert |
|---|---|
| App oder Spiel | App |
| Kostenlos / kostenpflichtig | **Kostenlos** (lässt sich später nicht mehr auf kostenpflichtig umstellen) |
| Kategorie | **Produktivität** |
| Tags (bis 5) | Mindmap · Notizen · Checkliste · Projektmanagement · Organisation (Auswahl aus Googles Liste, je nach Angebot) |
| Kontakt-E-Mail (öffentlich) | info@intsode.com |
| Website | https://areole.intsode.com |
| Telefon | leer lassen (nur Pflicht, wenn der Händlerstatus es verlangt) |
| Standardsprache | Deutsch (de-DE), Übersetzung Englisch (en-US) |
| Länder | alle, oder EWR + Schweiz (Göran entscheidet) |
