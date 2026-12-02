<#
.SYNOPSIS
  Prüft Markierungen, Aufgabeninfo und Abhak-Modus mit Referenz 17 -
  unsichtbar per COM (Muster: tool/ref_check.ps1).

.DESCRIPTION
  1. Erzeugt per `flutter test test/markers/ref_markers_export_test.dart`
     in einem Temp-Ordner zwei Kopien (nie die Originale):
       packen_kopie.mmap        - Packliste, im Abhak-Modus abgehakt
       markierungen_kopie.mmap  - Symbole (Gruppen-Regel), Priorität, Status,
                                  Termine, Aufwand, Ressourcen, Meilenstein,
                                  Füllfarbe, umbenannte/neue Markierungsliste
     und expected.json.
  2. XSD-Validierung jeder Datei.
  3. Öffnet die Dateien unsichtbar in Referenz 17 und vergleicht dessen
     Document.Xml (= was die Referenz geladen hat) mit expected.json.
  Läuft das Referenzprogramm bereits, wird Schritt 3 übersprungen.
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
  $OutDir = Join-Path ([IO.Path]::GetTempPath()) ('areole_marker_check_' + (Get-Date -Format 'yyyyMMdd_HHmmss'))
}
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$failures = New-Object System.Collections.Generic.List[string]
function Fail([string]$msg) { $failures.Add($msg); Write-Host "  FEHLER: $msg" -ForegroundColor Red }
function Ok([string]$msg) { Write-Host "  ok  $msg" }

if (-not $SkipGenerate) {
  Write-Host "1) Erzeuge Prüfdateien in $OutDir"
  $env:AREOLE_MARKER_CHECK_DIR = $OutDir
  Push-Location $repo
  try {
    & $Flutter test test/markers/ref_markers_export_test.dart | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "flutter test ist fehlgeschlagen (Exit $LASTEXITCODE)." }
  } finally {
    Pop-Location
    Remove-Item Env:\AREOLE_MARKER_CHECK_DIR -ErrorAction SilentlyContinue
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
    $settings.add_ValidationEventHandler({ param($s, $a) if ($a.Severity -eq 'Error') { $errors.Add("Zeile $($a.Exception.LineNumber): $($a.Message)") } })
    $doc = $zip.Entries | Where-Object { $_.FullName -eq 'Document.xml' }
    $reader = [Xml.XmlReader]::Create($doc.Open(), $settings)
    try { while ($reader.Read()) { } } finally { $reader.Close() }
    return , $errors
  } finally { $zip.Dispose() }
}

Write-Host '2) XSD-Validierung'
$fixtures = Join-Path $repo 'test\fixtures\packlisten'
$origFor = @{
  'packen_kopie.mmap'       = '2025_Winter_Schweden.mmap'
  'markierungen_kopie.mmap' = '2026_Winter_Silvester_Tschechien.mmap'
}
foreach ($e in $expected) {
  $errs = Get-XsdErrors (Join-Path $OutDir $e.file)
  $orig = Get-XsdErrors (Join-Path $fixtures $origFor[$e.file])
  $new = @($errs | Where-Object { $orig -notcontains $_ })
  if ($new.Count -gt 0) { Fail "$($e.file): $($new.Count) neue XSD-Fehler, z. B. $($new[0])" }
  else { Ok "$($e.file) ($($errs.Count) XSD-Meldungen, alle schon im Original)" }
}

Write-Host '3) Referenz 17 (COM, unsichtbar)'
if (Get-RefProcess.Count -gt 0) {
  Write-Warning 'Das Referenzprogramm ist geöffnet - COM-Prüfung übersprungen (Instanz des Nutzers nicht anfassen).'
} else {
  $ap = $RefNsAp
  $xsi = 'http://www.w3.org/2001/XMLSchema-instance'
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

        if ($e.file -eq 'packen_kopie.mmap') {
          # Fortschritt Thema für Thema in Dokumentreihenfolge.
          $got = New-Object System.Collections.Generic.List[string]
          function Visit($t, [bool]$isRoot) {
            $text = $t.SelectSingleNode('ap:Text', $ns)
            $task = $t.SelectSingleNode('ap:Task', $ns)
            $pct = -1
            if ($task -and $task.HasAttribute('TaskPercentage')) { $pct = [int]$task.GetAttribute('TaskPercentage') }
            $got.Add(("{0}`t{1}" -f $text.GetAttribute('PlainText'), $pct))
            foreach ($c in $t.SelectNodes('ap:SubTopics/ap:Topic', $ns)) { Visit $c $false }
            if (-not $isRoot) { foreach ($c in $t.SelectNodes('ap:FloatingTopics/ap:Topic', $ns)) { Visit $c $false } }
          }
          $root = $xml.SelectSingleNode('/*/ap:OneTopic/ap:Topic', $ns)
          Visit $root $true
          foreach ($f in $root.SelectNodes('ap:FloatingTopics/ap:Topic', $ns)) { Visit $f $false }
          $exp = @($e.sig)
          if ($got.Count -ne $exp.Count) { $problems.Add("$($got.Count) Themen statt $($exp.Count)") }
          for ($i = 0; $i -lt [Math]::Min($got.Count, $exp.Count); $i++) {
            if ($got[$i] -ne $exp[$i]) { $problems.Add("Thema ${i}: '$($got[$i])' statt '$($exp[$i])'"); if ($problems.Count -gt 5) { break } }
          }
          $checked = @($got | Where-Object { $_.EndsWith("`t100") }).Count
          if ($checked -ne $e.checked) { $problems.Add("$checked Haken statt $($e.checked)") }
          # Zusätzlich über das Objektmodell: Fortschritt eines abgehakten Eintrags.
          $hits = $doc.Range(2, $true)
          $seen = 0
          foreach ($t in $hits) { if ($t.Text -eq 'Anorak') { $seen = [int]$t.Task.Complete } }
          if ($seen -ne 100) { $problems.Add("Objektmodell: Anorak.Task.Complete = $seen statt 100") }
          $msg = "$($e.file): $($got.Count) Themen, $checked Haken (XML + Objektmodell)"
        } else {
          $t = $null
          foreach ($n in $xml.SelectNodes('//ap:Topic', $ns)) {
            $tx = $n.SelectSingleNode('ap:Text', $ns)
            if ($tx -and $tx.GetAttribute('PlainText') -eq $e.topic) { $t = $n; break }
          }
          if (-not $t) { throw "Thema '$($e.topic)' nicht gefunden" }
          $icons = @($t.SelectNodes('ap:IconsGroup/ap:Icons/ap:Icon', $ns) | Where-Object { $_.GetAttribute('type', $xsi) -like '*StockIcon' } | ForEach-Object { $_.GetAttribute('IconType').Replace($RefUrn, '') })
          if (($icons -join ',') -ne (@($e.icons) -join ',')) { $problems.Add("Symbole $($icons -join ',') statt $(@($e.icons) -join ',')") }
          $task = $t.SelectSingleNode('ap:Task', $ns)
          if ($task.GetAttribute('TaskPriority') -ne $e.priority) { $problems.Add("Priorität $($task.GetAttribute('TaskPriority'))") }
          if ([int]$task.GetAttribute('TaskPercentage') -ne $e.percent) { $problems.Add("Status $($task.GetAttribute('TaskPercentage'))") }
          if (-not $task.GetAttribute('StartDate').StartsWith($e.start)) { $problems.Add("Start $($task.GetAttribute('StartDate'))") }
          if (-not $task.GetAttribute('DeadlineDate').StartsWith($e.due)) { $problems.Add("Fällig $($task.GetAttribute('DeadlineDate'))") }
          if ($task.GetAttribute('Resources') -ne $e.resources) { $problems.Add("Ressourcen '$($task.GetAttribute('Resources'))'") }
          if ($task.GetAttribute('Milestone') -ne 'true') { $problems.Add("Meilenstein '$($task.GetAttribute('Milestone'))'") }
          $fill = $t.SelectSingleNode('ap:Color', $ns)
          if (-not $fill -or $fill.GetAttribute('FillColor') -ne $e.fill) { $problems.Add("Füllfarbe '$($fill.GetAttribute('FillColor'))'") }
          $groups = @($xml.SelectNodes('/*/ap:MarkersSetGroup/ap:IconMarkersSets/ap:IconMarkersSet/ap:Name', $ns) | ForEach-Object { $_.GetAttribute('Name') })
          if (($groups -join '|') -ne (@($e.groups) -join '|')) { $problems.Add("Gruppen $($groups -join '|')") }
          $first = $xml.SelectSingleNode('/*/ap:MarkersSetGroup/ap:IconMarkersSets/ap:IconMarkersSet/ap:IconMarkers/ap:IconMarker/ap:Name', $ns)
          if ($first.GetAttribute('Name') -ne $e.firstMarker) { $problems.Add("Bedeutung '$($first.GetAttribute('Name'))'") }
          $fm = $xml.SelectSingleNode('/*/ap:MarkersSetGroup/ap:FillColorMarkers/ap:FillColorMarker/ap:Name', $ns)
          if (-not $fm -or $fm.GetAttribute('Name') -ne $e.fillMarker) { $problems.Add('Füllfarben-Markierung fehlt') }
          $msg = "$($e.file): Symbole $($icons -join ','), Aufgabeninfo, Markierungsliste ($($groups -join ', '))"
        }
        if ($doc.IsModified) { Write-Host "  Hinweis: $($e.file) gilt in der Referenz nach dem Öffnen als geändert" -ForegroundColor Yellow }
        if ($problems.Count -gt 0) { Fail "$($e.file): $($problems -join ' | ')" } else { Ok $msg }
      } catch {
        Fail "$($e.file): $($_.Exception.Message)"
      } finally {
        if ($null -ne $doc) {
          try { if ($doc.IsModified) { $doc.Save() } } catch { }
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
