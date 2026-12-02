<#
.SYNOPSIS
  Prüft Aufgaben-Abhängigkeiten und Gantt-Termine aus Areole mit
  Referenz 17 - unsichtbar per COM (Muster: tool/ref_check.ps1).

.DESCRIPTION
  1. Erzeugt per `flutter test test/planning/ref_planning_export_test.dart`
     in einem Temp-Ordner (nie Originale):
       planung_basis.mmap          - Beispielprojekt ohne Abhängigkeiten (XSD-Basis)
       planung_kopie.mmap          - Beispielprojekt, Abhängigkeiten aller 4 Typen,
                                     im Gantt verschoben/verlängert
       abhaengigkeiten_kopie.mmap  - vom Referenzprogramm erzeugte Fixture, in Areole
                                     Typ geändert, entfernt, neu verknüpft
     und expected.json.
  2. XSD-Validierung (keine neuen Fehler gegenüber der Basis).
  3. Öffnet die Dateien unsichtbar in Referenz 17 und vergleicht dessen
     Document.Xml (Abhängigkeiten mit Typ, Termine) mit expected.json.
  4. Erkennt die Referenz die Abhängigkeit? `Topic.SetDependency` auf ein schon
     verknüpftes Paar darf keine zweite Verbindung anlegen (Gegenprobe auf
     einer weiteren Temp-Kopie, die danach unter neuem Namen gespeichert wird).
  Läuft das Referenzprogramm bereits, werden 3 und 4 übersprungen (Instanz des Nutzers
  nicht anfassen); beendet wird nur die selbst gestartete Instanz.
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
  $OutDir = Join-Path ([IO.Path]::GetTempPath()) ('areole_planning_check_' + (Get-Date -Format 'yyyyMMdd_HHmmss'))
}
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$failures = New-Object System.Collections.Generic.List[string]
function Fail([string]$msg) { $failures.Add($msg); Write-Host "  FEHLER: $msg" -ForegroundColor Red }
function Ok([string]$msg) { Write-Host "  ok  $msg" }

if (-not $SkipGenerate) {
  Write-Host "1) Erzeuge Prüfdateien in $OutDir"
  $env:AREOLE_PLANNING_CHECK_DIR = $OutDir
  Push-Location $repo
  try {
    & $Flutter test test/planning/ref_planning_export_test.dart | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "flutter test ist fehlgeschlagen (Exit $LASTEXITCODE)." }
  } finally {
    Pop-Location
    Remove-Item Env:\AREOLE_PLANNING_CHECK_DIR -ErrorAction SilentlyContinue
  }
}
$expected = Get-Content -Raw -Encoding UTF8 (Join-Path $OutDir 'expected.json') | ConvertFrom-Json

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

Write-Host '2) XSD-Validierung'
$base = Get-XsdErrors (Join-Path $OutDir 'planung_basis.mmap')
$fixtureErrors = Get-XsdErrors (Join-Path $repo 'test\planning\fixtures\abhaengigkeiten_ref17.mmap')
foreach ($e in $expected) {
  $errs = Get-XsdErrors (Join-Path $OutDir $e.file)
  $known = if ($e.file -like 'abhaengigkeiten*') { $fixtureErrors } else { $base }
  $new = @($errs | Where-Object { $known -notcontains $_ })
  if ($new.Count -gt 0) { Fail "$($e.file): $($new.Count) neue XSD-Fehler, z. B. $($new[0])" }
  else { Ok "$($e.file) ($($errs.Count) XSD-Meldungen, keine neuen)" }
}

$ap = $RefNsAp
$ptm = 'http://schemas.iaresearch.com/PTMAddin'
function Read-Dependencies([xml]$xml) {
  $ns = New-Object Xml.XmlNamespaceManager($xml.NameTable)
  $ns.AddNamespace('ap', $ap)
  $text = @{}
  foreach ($t in $xml.SelectNodes('//ap:Topic', $ns)) {
    $tx = $t.SelectSingleNode('ap:Text', $ns)
    if ($tx) { $text[$t.GetAttribute('OId')] = $tx.GetAttribute('PlainText') }
  }
  $deps = New-Object System.Collections.Generic.List[string]
  foreach ($r in $xml.SelectNodes('/*/ap:Relationships/ap:Relationship', $ns)) {
    $type = $null
    foreach ($c in $r.ChildNodes) {
      if ($c.LocalName -eq 'Custom' -and $c.GetAttribute('Uri') -eq $ptm) { $type = $c.GetAttribute('DependencyType', $ptm) }
    }
    if (-not $type) { continue }
    $refs = @($r.SelectNodes('ap:ConnectionGroup/ap:Connection/ap:ObjectReference', $ns) | ForEach-Object { $_.GetAttribute('OIdRef') })
    $deps.Add(('{0}->{1} {2}' -f $text[$refs[0]], $text[$refs[1]], $type))
  }
  return , $deps
}

Write-Host '3) Referenz 17 (COM, unsichtbar)'
if ((Get-RefProcess).Count -gt 0) {
  Write-Warning 'Das Referenzprogramm ist geöffnet - COM-Prüfung übersprungen (Instanz des Nutzers nicht anfassen).'
} else {
  $app = New-Object -ComObject $RefProgId
  $refPids = @(Get-RefProcess | ForEach-Object Id)
  try {
    $app.Visible = $false
    Write-Host "  Referenz $($app.Version)"
    foreach ($e in $expected) {
      $doc = $null
      try {
        $doc = $app.AllDocuments.Open([string](Join-Path $OutDir $e.file), '', $false)
        $xml = New-Object Xml.XmlDocument
        $xml.LoadXml($doc.Xml)
        $ns = New-Object Xml.XmlNamespaceManager($xml.NameTable)
        $ns.AddNamespace('ap', $ap)
        $problems = New-Object System.Collections.Generic.List[string]
        $got = Read-Dependencies $xml
        $exp = @($e.dependencies | ForEach-Object { '{0}->{1} {2}' -f $_.from, $_.to, $_.type })
        if (($got -join ' | ') -ne ($exp -join ' | ')) { $problems.Add("Abhängigkeiten: $($got -join ' | ') statt $($exp -join ' | ')") }
        foreach ($d in $e.dates) {
          $t = $null
          foreach ($n in $xml.SelectNodes('//ap:Topic', $ns)) {
            $tx = $n.SelectSingleNode('ap:Text', $ns)
            if ($tx -and $tx.GetAttribute('PlainText') -eq $d.topic) { $t = $n; break }
          }
          $task = $t.SelectSingleNode('ap:Task', $ns)
          if (-not $task.GetAttribute('StartDate').StartsWith($d.start)) { $problems.Add("$($d.topic): Start $($task.GetAttribute('StartDate')) statt $($d.start)") }
          if (-not $task.GetAttribute('DeadlineDate').StartsWith($d.due)) { $problems.Add("$($d.topic): Fällig $($task.GetAttribute('DeadlineDate')) statt $($d.due)") }
        }
        if ($problems.Count -gt 0) { Fail "$($e.file): $($problems -join ' | ')" }
        else { Ok "$($e.file): $($got.Count) Abhängigkeiten mit Typ, $(@($e.dates).Count) Termine" }

        # 4) Gegenprobe: erkennt die Referenz die Abhängigkeit als solche?
        $first = @($e.dependencies)[0]
        $topics = @{}
        foreach ($t in $doc.Range(2, $true)) { $topics[$t.Text] = $t }
        $from = $topics[$first.from]; $to = $topics[$first.to]
        $before = (Read-Dependencies $xml).Count
        $relBefore = $xml.SelectNodes('/*/ap:Relationships/ap:Relationship', $ns).Count
        [void]$from.SetDependency($to, 0)
        $xml2 = New-Object Xml.XmlDocument
        $xml2.LoadXml($doc.Xml)
        $ns2 = New-Object Xml.XmlNamespaceManager($xml2.NameTable)
        $ns2.AddNamespace('ap', $ap)
        $relAfter = $xml2.SelectNodes('/*/ap:Relationships/ap:Relationship', $ns2).Count
        if ($relAfter -ne $relBefore) { Fail "$($e.file): Die Referenz legt für '$($first.from) -> $($first.to)' eine zweite Verbindung an ($relBefore -> $relAfter) - Abhängigkeit nicht erkannt" }
        else { Ok "$($e.file): Die Referenz erkennt '$($first.from) -> $($first.to)' als Abhängigkeit ($before Abhängigkeiten)" }
        # Nicht das Prüfobjekt überschreiben: unter neuem Namen speichern.
        $doc.SaveAs([string](Join-Path $OutDir ('ref_' + $e.file)))
      } catch {
        Fail "$($e.file): $($_.Exception.Message)"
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
}

Write-Host ''
if ($failures.Count -eq 0) {
  Write-Host "Prüfung bestanden: $($expected.Count) Dateien in $OutDir" -ForegroundColor Green
  exit 0
}
Write-Host "Prüfung mit $($failures.Count) Fehler(n) - Dateien in $OutDir" -ForegroundColor Red
exit 1
