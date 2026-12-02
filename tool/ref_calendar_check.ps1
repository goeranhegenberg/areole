<#
.SYNOPSIS
  Prüft Map-Kalender, Aufrollen-Zweige und Ressourcen (Verfügbarkeit,
  Belastung) aus Areole mit Referenz 17 - unsichtbar per COM
  (Muster: tool/ref_planning_check.ps1).

.DESCRIPTION
  1. Erzeugt per `flutter test test/planning/ref_calendar_export_test.dart`
     (Schritt 1) in einem Temp-Ordner (nie Originale):
       basis.mmap, kalender_areole.mmap, aufrollen_areole.mmap,
       ressourcen_areole.mmap, kalender_rund.mmap, calendar_expected.json
  2. XSD-Validierung (keine neuen Fehler gegenüber basis.mmap bzw. der
     Referenz-Fixture).
  3. Öffnet die Dateien unsichtbar in Referenz 17 und vergleicht:
     - Kalender: `Document.Calendar` (Arbeitsstunden, Werktage, Feiertage)
       und alle Termine, die die Referenz beim Öffnen neu rechnet
       (Fällig = Start + Dauer im Kalender) - Tag für Tag mit Areole.
     - Aufrollen: `Topic.IsTaskRollupTopic` und die von der Referenz
       berechneten Werte (Start, Fällig, Dauer, Fortschritt).
     - Ressourcen: `ap:ResourceAvailability` in `MapMarkersXml`,
       `Task.GetResourcesLoad`.
     Speichert jede Datei als ref_<name> (Referenz → Areole).
  4. Liest die ref_*.mmap per Schritt 2 des Dart-Tests wieder in Areole.
  Läuft das Referenzprogramm bereits, werden 3 und 4 übersprungen.
#>
param(
  [string]$OutDir,
  [switch]$SkipGenerate,
  [string]$Flutter = 'P:\programs\flutter\bin\flutter.bat'
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib\ref_ids.ps1')
$repo = Split-Path -Parent $PSScriptRoot
if (-not $OutDir) {
  $OutDir = Join-Path ([IO.Path]::GetTempPath()) ('areole_calendar_check_' + (Get-Date -Format 'yyyyMMdd_HHmmss'))
}
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$failures = New-Object System.Collections.Generic.List[string]
function Fail([string]$msg) { $failures.Add($msg); Write-Host "  FEHLER: $msg" -ForegroundColor Red }
function Ok([string]$msg) { Write-Host "  ok  $msg" }

function Invoke-DartStep {
  $env:AREOLE_CALENDAR_CHECK_DIR = $OutDir
  Push-Location $repo
  try {
    & $Flutter test test/planning/ref_calendar_export_test.dart | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "flutter test ist fehlgeschlagen (Exit $LASTEXITCODE)." }
  } finally {
    Pop-Location
    Remove-Item Env:\AREOLE_CALENDAR_CHECK_DIR -ErrorAction SilentlyContinue
  }
}

if (-not $SkipGenerate) {
  Write-Host "1) Erzeuge Prüfdateien in $OutDir"
  Invoke-DartStep
}
$expected = Get-Content -Raw -Encoding UTF8 (Join-Path $OutDir 'calendar_expected.json') | ConvertFrom-Json

Add-Type -AssemblyName System.IO.Compression
function Get-XsdErrors([string]$mmapPath) {
  $bytes = [IO.File]::ReadAllBytes($mmapPath)
  $zip = New-Object IO.Compression.ZipArchive((New-Object IO.MemoryStream(, $bytes)), [IO.Compression.ZipArchiveMode]::Read)
  try {
    $set = New-Object System.Xml.Schema.XmlSchemaSet
    $set.XmlResolver = $null
    foreach ($e in $zip.Entries | Where-Object { $_.FullName -like 'xsd/*.xsd' }) {
      $r = [Xml.XmlReader]::Create($e.Open())
      try { [void]$set.Add([Xml.Schema.XmlSchema]::Read($r, $null)) } finally { $r.Close() }
    }
    $set.Compile()
    $settings = New-Object System.Xml.XmlReaderSettings
    $settings.ValidationType = [Xml.ValidationType]::Schema
    $settings.Schemas = $set
    $errors = New-Object System.Collections.Generic.List[string]
    $settings.add_ValidationEventHandler({ param($s, $a) if ($a.Severity -eq 'Error') { $errors.Add($a.Message) } })
    $doc = $zip.Entries | Where-Object { $_.FullName -eq 'Document.xml' }
    $reader = [Xml.XmlReader]::Create($doc.Open(), $settings)
    try { while ($reader.Read()) { } } finally { $reader.Close() }
    return , $errors
  } finally { $zip.Dispose() }
}

$files = @('kalender_areole.mmap', 'aufrollen_areole.mmap', 'ressourcen_areole.mmap', 'kalender_rund.mmap')
Write-Host '2) XSD-Validierung'
$base = Get-XsdErrors (Join-Path $OutDir 'basis.mmap')
$fixture = Get-XsdErrors (Join-Path $repo 'test\planning\fixtures\kalender_ref17.mmap')
foreach ($f in $files) {
  $errs = Get-XsdErrors (Join-Path $OutDir $f)
  $known = if ($f -eq 'kalender_rund.mmap') { $fixture } else { $base }
  $new = @($errs | Where-Object { $known -notcontains $_ })
  if ($new.Count -gt 0) { Fail "${f}: $($new.Count) neue XSD-Fehler, z. B. $($new[0])" }
  else { Ok "$f ($($errs.Count) XSD-Meldungen, keine neuen)" }
}

function Get-TopicMap($doc) {
  $m = @{}
  foreach ($t in $doc.Range(2, $true)) { if (-not $m.ContainsKey($t.Text)) { $m[$t.Text] = $t } }
  return $m
}
function Day($d) { ([datetime]$d).ToString('yyyy-MM-dd') }

Write-Host '3) Referenz 17 (COM, unsichtbar)'
if ((Get-RefProcess).Count -gt 0) {
  Write-Warning 'Das Referenzprogramm ist geöffnet - COM-Prüfung übersprungen (Instanz des Nutzers nicht anfassen).'
} else {
  $app = New-Object -ComObject $RefProgId
  $refPids = @(Get-RefProcess | ForEach-Object Id)
  try {
    $app.Visible = $false
    Write-Host "  Referenz $($app.Version)"
    foreach ($f in $files) {
      $e = $expected.$f
      $doc = $null
      $problems = New-Object System.Collections.Generic.List[string]
      try {
        $doc = $app.AllDocuments.Open([string](Join-Path $OutDir $f), '', $false)
        $topics = Get-TopicMap $doc
        if ($e.calendar) {
          $cal = $doc.Calendar
          if ($cal.WorkHours -ne [int]$e.workHours) { $problems.Add("WorkHours $($cal.WorkHours) statt $($e.workHours)") }
          $xml = New-Object Xml.XmlDocument
          $xml.LoadXml($doc.Xml)
          $attr = $null
          foreach ($c in $xml.DocumentElement.SelectNodes('//*[local-name()="Custom"]')) {
            $a = $c.Attributes | Where-Object { $_.LocalName -eq 'Calendar' }
            if ($a) { $attr = $a.Value; break }
          }
          if ($attr -ne $e.calendar) { $problems.Add("Calendar '$attr' statt '$($e.calendar)'") }
          $hol = @($cal.Holidays | ForEach-Object { Day $_ } | Sort-Object)
          $digits = $e.calendar.Split(';')[0]
          $expHol = @($e.calendar.Split(';') | Select-Object -Skip 1 | ForEach-Object { ([datetime]'1899-12-30').AddDays([double]::Parse($_, [Globalization.CultureInfo]::InvariantCulture)).ToString('yyyy-MM-dd') })
          if (($hol -join ',') -ne ($expHol -join ',')) { $problems.Add("Feiertage $($hol -join ',') statt $($expHol -join ',')") }
          # Werktage über eine Woche ohne Feiertage prüfen (Ziffer 0 = Sonntag).
          for ($i = 0; $i -lt 7; $i++) {
            $day = ([datetime]'2027-02-07').AddDays($i)  # Sonntag 07.02.2027
            $want = $digits[$i] -eq '1'
            if ($cal.IsWorkingDate($day) -ne $want) { $problems.Add("Werktag $($day.DayOfWeek): $(-not $want) statt $want") }
          }
          foreach ($t in $e.tasks) {
            $topic = $topics[$t.topic]
            if (-not $topic) { $problems.Add("Zweig '$($t.topic)' fehlt"); continue }
            $s = Day $topic.Task.StartDate; $d = Day $topic.Task.DueDate
            if ($s -ne $t.start -or $d -ne $t.due) { $problems.Add("$($t.topic): $s–$d statt $($t.start)–$($t.due)") }
          }
          if ($problems.Count -eq 0) { Ok "${f}: Kalender gleich, $(@($e.tasks).Count) Termine gleich" }
        }
        if ($e.rollup) {
          $topic = $topics[$e.rollup]
          if (-not $topic.IsTaskRollupTopic) { $problems.Add("'$($e.rollup)' ist in der Referenz kein Aufrollen-Zweig") }
          $s = Day $topic.Task.StartDate; $d = Day $topic.Task.DueDate
          if ($s -ne $e.start) { $problems.Add("Start $s statt $($e.start)") }
          if ($d -ne $e.due) { $problems.Add("Fällig $d statt $($e.due)") }
          if ($topic.Task.Complete -ne [int]$e.percentage) { $problems.Add("Fortschritt $($topic.Task.Complete) statt $($e.percentage)") }
          $mins = $topic.Task.DurationInHours * 60
          if ([math]::Abs($mins - [int]$e.durationMinutes) -gt 60) { $problems.Add("Dauer $mins min statt $($e.durationMinutes)") }
          if ($problems.Count -eq 0) { Ok "${f}: Aufrollen erkannt, Werte gleich ($s–$d, $($topic.Task.Complete) %, $mins min)" }
        }
        if ($e.availability) {
          $mx = $doc.MapMarkersXml
          foreach ($p in $e.availability.PSObject.Properties) {
            $pattern = 'Name="' + [regex]::Escape($p.Name) + '"/><ap:ResourceAvailability[^>]*Availability="' + $p.Value + '"'
            if ($mx -notmatch $pattern) { $problems.Add("Verfügbarkeit $($p.Name) = $($p.Value) fehlt in der Markierungsliste") }
          }
          $l = $e.load
          $got = $topics[$l.topic].Task.GetResourcesLoad($l.resource)
          if ($got -ne [int]$l.percent) { $problems.Add("Belastung $($l.resource) an '$($l.topic)': $got statt $($l.percent)") }
          if ($problems.Count -eq 0) { Ok "${f}: Verfügbarkeit und Belastung gleich" }
        }
        if ($problems.Count -gt 0) { Fail "${f}: $($problems -join ' | ')" }
        $doc.SaveAs([string](Join-Path $OutDir ('ref_' + $f)))
      } catch {
        Fail "${f}: $($_.Exception.Message)"
      } finally {
        if ($null -ne $doc) {
          try { $doc.Close() } catch { }
          [void][Runtime.InteropServices.Marshal]::ReleaseComObject($doc)
        }
      }
    }
  } finally {
    [void][Runtime.InteropServices.Marshal]::ReleaseComObject($app)
    [GC]::Collect(); [GC]::WaitForPendingFinalizers()
    for ($w = 0; $w -lt 20 -and @(Get-Process -Id $refPids -ErrorAction SilentlyContinue).Count -gt 0; $w++) { Start-Sleep -Milliseconds 500 }
    Get-Process -Id $refPids -ErrorAction SilentlyContinue | Stop-Process -Force
  }

  Write-Host '4) Referenz → Areole (ref_*.mmap zurücklesen)'
  try { Invoke-DartStep; Ok 'Kalender, Aufrollen, Verfügbarkeit und Belastung kommen in Areole an' }
  catch { Fail "Zurücklesen: $($_.Exception.Message)" }
}

Write-Host ''
if ($failures.Count -eq 0) {
  Write-Host "Prüfung bestanden - Dateien in $OutDir" -ForegroundColor Green
  exit 0
}
Write-Host "Prüfung mit $($failures.Count) Fehler(n) - Dateien in $OutDir" -ForegroundColor Red
exit 1
