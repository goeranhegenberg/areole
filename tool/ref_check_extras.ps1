<#
.SYNOPSIS
  Referenz-Abnahme der Extras (Formeln, Brainstorm-Ideen, Map-Teile) –
  unsichtbar per COM.

.DESCRIPTION
  1. Erzeugt per `flutter test test/extras/ref_check_extras_test.dart` im
     Temp-Ordner extras_check.mmap (Packliste mit Gewichten + Summen je Ebene,
     eine Summe absichtlich veraltet, Formel Preis*Menge, Ideen als freie
     Anmerkungen mit Glühbirne, eingefügter Map-Teil) und extras_part.mmmp.
  2. Validiert beide Document.xml gegen die mitgelieferten XSDs (.NET).
  3. Öffnet die Map unsichtbar in Referenz 17 und prüft über ihr
     eigenes Document.Xml: Formeln (ap:TopicFormulas) und berechnete Werte –
     auch, ob die Referenz die veraltete Summe beim Öffnen neu rechnet –,
     Ideen-Symbole und den eingefügten Map-Teil.
  Läuft das Referenzprogramm bereits (der Nutzer arbeitet damit), bricht das Skript ab.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tool\ref_check_extras.ps1
#>
param(
  [string]$OutDir,
  [string]$Flutter = 'P:\programs\flutter\bin\flutter.bat'
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib\ref_ids.ps1')
$repo = Split-Path -Parent $PSScriptRoot
if (Get-RefProcess) {
  Write-Host 'Referenzprogramm läuft – Abnahme übersprungen (Instanz des Nutzers wird nie benutzt).'
  exit 2
}
if (-not $OutDir) {
  $OutDir = Join-Path ([IO.Path]::GetTempPath()) ('areole_ref_extras_' + (Get-Date -Format 'yyyyMMdd_HHmmss'))
}
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

$env:AREOLE_REF_CHECK_DIR = $OutDir
Push-Location $repo
try {
  & $Flutter test test/extras/ref_check_extras_test.dart | Out-Host
  if ($LASTEXITCODE -ne 0) { throw "flutter test ist fehlgeschlagen (Exit $LASTEXITCODE)." }
} finally {
  Pop-Location
  Remove-Item Env:\AREOLE_REF_CHECK_DIR -ErrorAction SilentlyContinue
}

$fail = New-Object System.Collections.Generic.List[string]
function Check([bool]$ok, [string]$what) {
  if ($ok) { Write-Host "  ok  $what" } else { $fail.Add($what); Write-Host "  FEHLER: $what" -ForegroundColor Red }
}

function Get-XsdErrors([string]$path) {
  $bytes = [IO.File]::ReadAllBytes($path)
  Add-Type -AssemblyName System.IO.Compression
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

$path = [string](Join-Path $OutDir 'extras_check.mmap')
$part = [string](Join-Path $OutDir 'extras_part.mmmp')
$exp = @{}
foreach ($l in Get-Content (Join-Path $OutDir 'extras_expected.txt')) {
  $i = $l.IndexOf('='); $exp[$l.Substring(0, $i)] = $l.Substring($i + 1)
}

Write-Host '2) XSD-Validierung'
foreach ($f in @($path, $part)) {
  $errs = Get-XsdErrors $f
  Check ($errs.Count -eq 0) ("XSD {0}: {1} Fehler {2}" -f (Split-Path $f -Leaf), $errs.Count, ($errs | Select-Object -First 3) -join ' | ')
}

Write-Host '3) Referenzprogramm'
$app = New-Object -ComObject $RefProgId
$refPids = @(Get-RefProcess | ForEach-Object Id)
try {
  $app.Visible = $false
  Write-Host "Referenz $($app.Version): öffne $path"
  $doc = $app.AllDocuments.Open($path, '', $false)
  $xml = [xml]$doc.Xml
  $ns = New-Object Xml.XmlNamespaceManager($xml.NameTable)
  $ns.AddNamespace('ap', $RefNsAp)
  function TopicEl([string]$id) { $xml.SelectSingleNode("//ap:Topic[@OId='$id']", $ns) }
  function PropValue($topic, [string]$name) {
    $p = $topic.SelectSingleNode("ap:BusinessDataGroup/ap:CustomPropertiesBusinessData/ap:CustomPropertyGroup/ap:CustomProperty[@CustomPropertyName='$name']/ap:CustomPropertyValue", $ns)
    if ($null -eq $p) { return $null }
    return $p.GetAttribute('Number')
  }

  $branch = TopicEl $exp['branch']
  Check ($null -ne $branch) 'Zweig mit Summe gefunden'
  $f = $branch.SelectSingleNode('ap:TopicFormulas/ap:Formula', $ns)
  Check ($null -ne $f -and $f.GetAttribute('FormulaText') -eq '[Gewicht]=SUM(Children[Gewicht])') "Formel am Zweig: $($f.GetAttribute('FormulaText'))"
  $target = $branch.SelectSingleNode("ap:BusinessDataGroup/ap:CustomPropertiesBusinessData/ap:CustomPropertyGroup/ap:CustomProperty[@CustomPropertyName='Gewicht']", $ns)
  Check ($target.GetAttribute('IsFormulaTarget') -eq 'true') 'Gewicht ist Formelziel'
  $v = PropValue $branch 'Gewicht'
  $want = [double]::Parse($exp['total'], [Globalization.CultureInfo]::InvariantCulture)
  $got = if ($v) { [double]::Parse($v.TrimEnd('.'), [Globalization.CultureInfo]::InvariantCulture) } else { [double]::NaN }
  if ([math]::Abs($got - $want) -lt 0.0001) {
    Write-Host "  ok  die Referenz rechnet die veraltete Summe beim Öffnen neu ($got)"
  } else {
    Write-Host "  Hinweis: Die Referenz zeigt den gespeicherten Wert $got (erwartet $want) – rechnet erst bei Änderungen." -ForegroundColor Yellow
  }

  $other = TopicEl $exp['other']
  $gp = PropValue $other 'Gesamtpreis'
  Check ($gp -and [double]::Parse($gp.TrimEnd('.'), [Globalization.CultureInfo]::InvariantCulture) -eq [double]$exp['price']) "Gesamtpreis = $gp"

  $ideas = $xml.SelectNodes("//ap:Icon[@IconType='${RefUrn}Lightbulb']", $ns)
  Check ($ideas.Count -ge [int]$exp['ideas']) "Ideen mit Glühbirne: $($ideas.Count)"
  Check ($null -ne (TopicEl $exp['inserted'])) 'Eingefügter Map-Teil vorhanden'

  try { $doc.Close() } catch { }
  [void][Runtime.InteropServices.Marshal]::ReleaseComObject($doc)
} finally {
  [void][Runtime.InteropServices.Marshal]::ReleaseComObject($app)
  [GC]::Collect(); [GC]::WaitForPendingFinalizers()
  for ($w = 0; $w -lt 20 -and @(Get-Process -Id $refPids -ErrorAction SilentlyContinue).Count -gt 0; $w++) { Start-Sleep -Milliseconds 500 }
  Get-Process -Id $refPids -ErrorAction SilentlyContinue | Stop-Process -Force
}

if ($fail.Count -gt 0) { Write-Host "$($fail.Count) Fehler." -ForegroundColor Red; exit 1 }
Write-Host 'Referenz-Abnahme Extras: alles ok.' -ForegroundColor Green
