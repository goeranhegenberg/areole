<#
.SYNOPSIS
  Gegenprobe der Gestaltungs-Funktionen (Welle 3) mit Referenz 17: Aufrollen,
  Smart Fill, Hintergrund/Wasserzeichen, freies Bild, Flussdiagramm-Formen,
  eigenes Map-Design (.mmap und .mmas), zugewiesenes Design der Referenz.

.DESCRIPTION
  1. Areole schreibt die Test-Maps:
       flutter test test/gestaltung/ref_maps_test.dart --dart-define=GESTALTUNG_OUT=<ordner>
  2. Dieses Skript prüft jede Datei gegen die XSD der Datei, öffnet eine Kopie
     unsichtbar im Referenzprogramm (COM), exportiert ein PNG, liest Werte per
     COM und speichert die Kopie mit der Referenz (`<name>.ref.mmap`) – die
     Runde Referenz → Areole prüft danach `ref_maps_test` bzw. ein Blick auf
     die PNGs. `.mmas` wird per `Document.AssignStyle` einer neuen Map
     zugewiesen. Läuft das Referenzprogramm schon, bricht das Skript ab.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tool\ref_check_gestaltung.ps1 -Dir P:\tmp\gestaltung_ref
#>
param([Parameter(Mandatory = $true)][string]$Dir)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib\ref_ids.ps1')
if ((Get-RefProcess).Count -gt 0) {
  Write-Warning 'Referenzprogramm läuft bereits – Gegenprobe übersprungen.'
  exit 2
}
$Dir = (Resolve-Path $Dir).Path
$out = Join-Path $Dir 'ref'
New-Item -ItemType Directory -Force $out | Out-Null
$failed = 0
function Fail([string]$m) { Write-Host "  FEHLER $m" -ForegroundColor Red; $script:failed++ }
function Ok([string]$m) { Write-Host "  ok  $m" }

Add-Type -AssemblyName System.IO.Compression
function Get-XsdErrors([string]$path) {
  $bytes = [IO.File]::ReadAllBytes($path)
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

Write-Host '1) XSD'
foreach ($f in Get-ChildItem $Dir -File | Where-Object { $_.Extension -in '.mmap', '.mmas' }) {
  $errs = Get-XsdErrors $f.FullName
  if ($errs.Count -gt 0) { Fail "$($f.Name): $($errs[0])" } else { Ok $f.Name }
}

Write-Host '2) Referenz 17 (COM, unsichtbar)'
$work = Join-Path ([IO.Path]::GetTempPath()) ('areole_gestaltung_' + (Get-Date -Format 'yyyyMMdd_HHmmss'))
New-Item -ItemType Directory -Force $work | Out-Null
$app = New-Object -ComObject $RefProgId
$refPids = @(Get-RefProcess | ForEach-Object Id)
try {
  $app.Visible = $false
  foreach ($f in Get-ChildItem $Dir -File -Filter '*.mmap') {
    $copy = Join-Path $work $f.Name
    Copy-Item -LiteralPath $f.FullName -Destination $copy
    $name = $f.BaseName
    $doc = $app.AllDocuments.Open([string]$copy, '', $false)
    try {
      $doc.GraphicExport.ExportZoomed([string](Join-Path $out "$name.png"), 3, [single]1.5, $true, 20000, 20000)
      $xml = [xml]$doc.Xml
      $ns = New-Object Xml.XmlNamespaceManager($xml.NameTable)
      $ns.AddNamespace('ap', $RefNsAp)
      switch ($name) {
        'gestaltung_alles' {
          foreach ($t in $doc.CentralTopic.AllSubTopics) {
            if ($t.Text -eq 'Packen') {
              if ($t.IsTaskRollupTopic) { Ok "Aufgerollt: Packen ($($t.Task.Complete) %)" } else { Fail 'Packen ist nicht aufgerollt' }
            }
          }
          if ($xml.SelectSingleNode('//ap:ConditionalRule', $ns)) { Ok 'Smart Fill gelesen' } else { Fail 'Smart Fill fehlt' }
          $bgi = $xml.SelectSingleNode('//ap:StyleGroup/ap:BackgroundImageData', $ns)
          if ($bgi -and $doc.Background.HasImage) { Ok "Hintergrundbild ($($bgi.ImageTileOption), $($bgi.Transparency) %)" } else { Fail 'Hintergrundbild fehlt' }
          $shapes = @($xml.SelectNodes('//ap:SubTopicShape', $ns) | ForEach-Object { $_.SubTopicShape })
          foreach ($s in 'Diamond', 'Data', 'Database', 'PredefinedProcess', 'Document', 'Octagon', 'Circle') {
            if ($shapes -contains ($RefUrn + $s)) { Ok "Form $s" } else { Fail "Form $s fehlt" }
          }
          $freeImg = @($doc.AllFloatingTopics | Where-Object { $_.HasImage -and $_.Text -eq '' })
          if ($freeImg.Count -ge 1) { Ok 'Freies Bild' } else { Fail 'Freies Bild fehlt' }
          $legend = @($doc.AllFloatingTopics | Where-Object { $_.Text -eq 'Legende' })
          if ($legend.Count -eq 1) { Ok "Legende ($($legend[0].AllSubTopics.Count) Gruppen)" } else { Fail 'Legende fehlt' }
        }
        'gestaltung_wasserzeichen' {
          $bgi = $xml.SelectSingleNode('//ap:StyleGroup/ap:BackgroundImageData', $ns)
          if ($bgi.ImageTileOption -eq ($RefUrn + 'Watermark')) { Ok 'Wasserzeichen' } else { Fail "Wasserzeichen: $($bgi.ImageTileOption)" }
        }
        default { Ok "$name geöffnet" }
      }
      $doc.SaveAs([string](Join-Path $out "$name.ref.mmap"))
    } catch {
      Fail "${name}: $($_.Exception.Message)"
    } finally {
      try { $doc.Close() } catch { }
      [void][Runtime.InteropServices.Marshal]::ReleaseComObject($doc)
    }
  }
  foreach ($f in Get-ChildItem $Dir -File -Filter '*.mmas') {
    $copy = Join-Path $work $f.Name
    Copy-Item -LiteralPath $f.FullName -Destination $copy
    $doc = $app.AllDocuments.Add($false)
    try {
      $doc.CentralTopic.Text = 'Design aus Areole'
      [void]$doc.CentralTopic.AddSubTopic('Hauptzweig')
      $doc.AssignStyle([string]$copy)
      $doc.GraphicExport.ExportZoomed([string](Join-Path $out "$($f.BaseName)_mmas.png"), 3, [single]1.5, $true, 20000, 20000)
      $xml = [xml]$doc.Xml
      $ns = New-Object Xml.XmlNamespaceManager($xml.NameTable)
      $ns.AddNamespace('ap', $RefNsAp)
      $main = $xml.SelectSingleNode("//ap:StyleGroup/ap:RootSubTopicDefaultsGroup[@Level='0']/ap:DefaultColor", $ns)
      if ($main.FillColor -eq 'ffffcccc') { Ok "$($f.Name) zugewiesen (Hauptzweig $($main.FillColor))" } else { Fail "$($f.Name): Hauptzweig $($main.FillColor)" }
    } catch {
      Fail "$($f.Name): $($_.Exception.Message)"
    } finally {
      try { $doc.Close() } catch { }
      [void][Runtime.InteropServices.Marshal]::ReleaseComObject($doc)
    }
  }
} finally {
  [void][Runtime.InteropServices.Marshal]::ReleaseComObject($app)
  [GC]::Collect(); [GC]::WaitForPendingFinalizers()
  for ($w = 0; $w -lt 20 -and @(Get-Process -Id $refPids -ErrorAction SilentlyContinue).Count -gt 0; $w++) { Start-Sleep -Milliseconds 500 }
  Get-Process -Id $refPids -ErrorAction SilentlyContinue | Stop-Process -Force
  Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
}
if ($failed -gt 0) { Write-Host "$failed Fehler" -ForegroundColor Red; exit 1 }
Write-Host 'Alles ok.'
