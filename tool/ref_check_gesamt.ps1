<#
.SYNOPSIS
  Referenz-Gesamtabnahme: eine Map mit ALLEN Areole-Funktionen öffnet in
  Referenz 17 ohne Fehler und mit denselben Werten - unsichtbar per COM.

.DESCRIPTION
  1. Erzeugt per `flutter test test/acceptance/ref_gesamt_test.dart`
     in einem Temp-Ordner gesamt_neu.mmap (neue Map) und gesamt_packliste.mmap
     (Packlisten-Kopie, nie das Original) samt expected.json (XPath-Prüfungen).
  2. XSD-Validierung: gesamt_neu 0 Fehler, Packliste keine neuen Fehler.
  3. Öffnet beide unsichtbar in Referenz 17, wertet die XPath-Prüfungen auf
     ihrem Document.Xml aus (= was die Referenz geladen hat) und
     vergleicht mit dem Erwartungswert. Dann speichert die Referenz eine Kopie
     (ref_<datei>), die ebenfalls validiert wird (Referenz -> Areole prüft
     `flutter test ... AREOLE_REF_GESAMT_BACK`).
  Läuft das Referenzprogramm bereits, wird Schritt 3 übersprungen; beendet wird nur die
  selbst gestartete Instanz.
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
  $OutDir = Join-Path ([IO.Path]::GetTempPath()) ('areole_ref_gesamt_' + (Get-Date -Format 'yyyyMMdd_HHmmss'))
}
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$failures = New-Object System.Collections.Generic.List[string]
function Fail([string]$msg) { $failures.Add($msg); Write-Host "  FEHLER: $msg" -ForegroundColor Red }
function Ok([string]$msg) { Write-Host "  ok  $msg" }

if (-not $SkipGenerate) {
  Write-Host "1) Erzeuge Prüfdateien in $OutDir"
  $env:AREOLE_REF_GESAMT_DIR = $OutDir
  Push-Location $repo
  try {
    & $Flutter test test/acceptance/ref_gesamt_test.dart | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "flutter test ist fehlgeschlagen (Exit $LASTEXITCODE)." }
  } finally {
    Pop-Location
    Remove-Item Env:\AREOLE_REF_GESAMT_DIR -ErrorAction SilentlyContinue
  }
}
$expected = Get-Content -Raw -Encoding UTF8 (Join-Path $OutDir 'expected.json') | ConvertFrom-Json

Add-Type -AssemblyName System.IO.Compression
function Read-Entry([string]$mmapPath, [string]$name) {
  $bytes = [IO.File]::ReadAllBytes($mmapPath)
  $zip = New-Object IO.Compression.ZipArchive((New-Object IO.MemoryStream(, $bytes)), [IO.Compression.ZipArchiveMode]::Read)
  try {
    $e = $zip.Entries | Where-Object { $_.FullName -eq $name }
    $r = New-Object IO.StreamReader($e.Open(), [Text.Encoding]::UTF8)
    try { return $r.ReadToEnd() } finally { $r.Close() }
  } finally { $zip.Dispose() }
}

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

# XPath-Prüfungen auf einem Document.xml-Text; liefert Abweichungen.
function Test-Checks([string]$xmlText, $checks, [string]$source) {
  $xml = New-Object Xml.XmlDocument
  $xml.LoadXml($xmlText)
  $ns = New-Object Xml.XmlNamespaceManager($xml.NameTable)
  $ns.AddNamespace('ap', $RefNsAp)
  $ns.AddNamespace('cor', $RefNsCor)
  $nav = $xml.CreateNavigator()
  $problems = New-Object System.Collections.Generic.List[string]
  foreach ($c in $checks) {
    $v = $nav.Evaluate($c.xpath, $ns)
    $got = if ($v -is [double]) { [string]([math]::Round($v, 3)) } else { [string]$v }
    $exp = [string]$c.expect
    $same = $got -eq $exp
    if (-not $same) {
      $a = 0.0; $b = 0.0
      if ([double]::TryParse($got, [ref]$a) -and [double]::TryParse($exp, [ref]$b)) { $same = [math]::Abs($a - $b) -lt 0.01 }
    }
    if (-not $same) { $problems.Add("${source} $($c.name): '$got' statt '$exp'") }
  }
  return , $problems
}

Write-Host '2) XSD-Validierung und Areole-eigene Werte'
$fixture = Join-Path $repo 'test\fixtures\packlisten\2026_Winter_Silvester_Tschechien.mmap'
$origErrs = Get-XsdErrors $fixture
foreach ($e in $expected) {
  $file = Join-Path $OutDir $e.file
  $errs = Get-XsdErrors $file
  $new = if ($e.file -eq 'gesamt_packliste.mmap') { @($errs | Where-Object { $origErrs -notcontains $_ }) } else { @($errs) }
  if ($new.Count -gt 0) { Fail "$($e.file): $($new.Count) XSD-Fehler, z. B. $($new[0])" }
  else { Ok "$($e.file): 0 neue XSD-Fehler ($($errs.Count) Meldungen gesamt)" }
  $own = Test-Checks (Read-Entry $file 'Document.xml') $e.checks 'Areole'
  if ($own.Count -gt 0) { Fail ($own -join ' | ') } else { Ok "$($e.file): $(@($e.checks).Count) Prüfungen in Areoles Datei" }
}

Write-Host '3) Referenz 17 (COM, unsichtbar)'
if (Get-RefProcess.Count -gt 0) {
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
        $started = Get-Date
        $doc = $app.AllDocuments.Open([string](Join-Path $OutDir $e.file), '', $false)
        $problems = Test-Checks ([string]$doc.Xml) $e.checks 'Referenz'
        $rels = $doc.Range(4, $true).Count
        $bounds = $doc.Range(3, $true).Count
        Write-Host ("      Objektmodell: {0} Verbindungen, {1} Umrandungen" -f $rels, $bounds)
        if ($doc.IsModified) { Write-Host "  Hinweis: $($e.file) gilt in der Referenz nach dem Öffnen als geändert" -ForegroundColor Yellow }
        # Die Referenz speichert eine Kopie - für die Gegenrichtung (Areole liest sie).
        $copy = [string](Join-Path $OutDir ('ref_' + $e.file))
        $doc.SaveAs($copy)
        if ($problems.Count -gt 0) { Fail "$($e.file): $($problems -join ' | ')" }
        else { Ok ("{0}: {1} Prüfungen bestanden, Kopie gespeichert [{2:N1} s]" -f $e.file, @($e.checks).Count, ((Get-Date) - $started).TotalSeconds) }
      } catch {
        Fail "$($e.file): Das Referenzprogramm konnte die Datei nicht öffnen/lesen: $($_.Exception.Message)"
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
  # Von der Referenz gespeicherte Kopien: dieselben Prüfungen.
  foreach ($e in $expected) {
    $copy = Join-Path $OutDir ('ref_' + $e.file)
    if (-not (Test-Path $copy)) { continue }
    $p2 = Test-Checks (Read-Entry $copy 'Document.xml') $e.checks 'Referenz-Kopie'
    if ($p2.Count -gt 0) { Fail ($p2 -join ' | ') } else { Ok "ref_$($e.file): Werte nach Speichern in der Referenz erhalten" }
  }
}

Write-Host ''
if ($failures.Count -eq 0) {
  Write-Host "Gesamtabnahme bestanden: $(@($expected).Count) Dateien in $OutDir" -ForegroundColor Green
  exit 0
}
Write-Host "Gesamtabnahme mit $($failures.Count) Fehler(n) - Dateien in $OutDir" -ForegroundColor Red
exit 1
