<#
.SYNOPSIS
  Referenz-Abnahme der Eingabe-Elemente (mehrere Links, Beschriftung,
  Kommentar, Erinnerung, aufgeteilter Zweig) - unsichtbar per COM, mit Runde
  Areole -> Referenz -> Areole.

.DESCRIPTION
  1. `flutter test test/input/ref_check_eingabe_test.dart` schreibt die
     Prüf-Map in einen Temp-Ordner.
  2. Die Referenz 17 öffnet sie unsichtbar und liest über das Objektmodell
     Links (Hyperlinks.Count/Address), Beschriftung (TopicLabel) und
     Kommentare (ReviewComments) zurück, prüft das XML ihres Modells
     (HyperlinkGroup, Bookmark, Comments, Areole-Erinnerung) und speichert
     eine Kopie (`eingabe_ref_saved.mmap`).
  3. Derselbe Test liest diese Kopie in Areole zurück.
  Läuft das Referenzprogramm bereits (der Nutzer arbeitet damit), bricht das Skript ab.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tool\ref_check_eingabe.ps1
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
  $OutDir = Join-Path ([IO.Path]::GetTempPath()) ('areole_ref_eingabe_' + (Get-Date -Format 'yyyyMMdd_HHmmss'))
}
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

function Run-DartCheck([string]$Name) {
  $env:AREOLE_REF_CHECK_DIR = $OutDir
  Push-Location $repo
  try {
    & $Flutter test test/input/ref_check_eingabe_test.dart --plain-name $Name | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "flutter test ist fehlgeschlagen (Exit $LASTEXITCODE)." }
  } finally {
    Pop-Location
    Remove-Item Env:\AREOLE_REF_CHECK_DIR -ErrorAction SilentlyContinue
  }
}

Run-DartCheck 'schreiben'
$path = [string](Join-Path $OutDir 'eingabe_check.mmap')
$saved = [string](Join-Path $OutDir 'eingabe_ref_saved.mmap')
$ids = Get-Content (Join-Path $OutDir 'eingabe_ids.txt')
$fail = New-Object System.Collections.Generic.List[string]
function Check([bool]$ok, [string]$what) {
  if ($ok) { Write-Host "  ok  $what" } else { $fail.Add($what); Write-Host "  FEHLER: $what" -ForegroundColor Red }
}

# Typisierte Eigenschaften (TopicLabel, ReviewComments) gehen aus PowerShell
# nicht über IDispatch – in C# casten.
$interop = [Reflection.Assembly]::LoadWithPartialName($RefInterop)
if (-not $interop) { throw "$RefInterop nicht gefunden - ist das Referenzprogramm (17) installiert?" }
Add-Type -ReferencedAssemblies $interop.Location -TypeDefinition (Expand-RefIds @'
using {{REF_INTEROP}};
public static class RefEingabe {
  public static string Label(object t) { return ((Topic)t).TopicLabel; }
  public static int Comments(object t) { return ((Topic)t).ReviewComments.Count; }
  public static string CommentText(object t) { return ((Topic)t).ReviewComments[1].Text; }
}
'@)

$app = New-Object -ComObject $RefProgId
$refPids = @(Get-RefProcess | ForEach-Object Id)
try {
  $app.Visible = $false
  Write-Host "Referenz $($app.Version): öffne $path"
  $doc = $app.AllDocuments.Open($path, '', $false)
  $byGuid = @{}
  foreach ($t in $doc.Range(2, $true)) { $byGuid[$t.Guid] = $t }
  $links = $byGuid[$ids[0]]; $ziel = $byGuid[$ids[1]]
  Check ($null -ne $links -and $null -ne $ziel) 'Zweige per OId gefunden'
  Check ($links.Hyperlinks.Count -eq 3) "Drei Links an einem Zweig ($($links.Hyperlinks.Count))"
  $addr = @(); foreach ($h in $links.Hyperlinks) { $addr += $h.Address }
  Check ($addr -contains 'https://example.org/zwei' -and $addr -contains 'mailto:a@example.org') "Link-Ziele: $($addr -join ', ')"
  Check ([RefEingabe]::Label($ziel) -eq 'Mein_Anker') "Beschriftung: $([RefEingabe]::Label($ziel))"
  Check ([RefEingabe]::Comments($ziel) -eq 1 -and [RefEingabe]::CommentText($ziel) -eq 'Bitte prüfen') 'Kommentar'
  $names = @(); foreach ($t in $doc.Range(2, $true)) { $names += $t.Text }
  Check ($names -contains 'Zelt' -and $names -contains 'Plane' -and $names -contains 'Heringe') 'Aufgeteilter Zweig'

  $xml = $doc.Xml
  Check ($xml -match '<ap:IndexedHyperlink [^>]*Url="https://example.org/zwei"') 'HyperlinkGroup im Referenz-XML'
  Check ($xml -match '<ap:Bookmark [^>]*Name="Mein_Anker"') 'Bookmark im Referenz-XML'
  Check ($xml -match 'Areole/Reminder/2026') 'Areole-Erinnerung (cor:Custom) bleibt im Modell'
  $doc.SaveAs($saved)
  try { $doc.Close() } catch { }
  [void][Runtime.InteropServices.Marshal]::ReleaseComObject($doc)
} finally {
  [void][Runtime.InteropServices.Marshal]::ReleaseComObject($app)
  [GC]::Collect(); [GC]::WaitForPendingFinalizers()
  for ($w = 0; $w -lt 20 -and @(Get-Process -Id $refPids -ErrorAction SilentlyContinue).Count -gt 0; $w++) { Start-Sleep -Milliseconds 500 }
  Get-Process -Id $refPids -ErrorAction SilentlyContinue | Stop-Process -Force
}

Write-Host 'Runde zurück: Areole liest die Kopie der Referenz'
Run-DartCheck 'zurücklesen'

if ($fail.Count -gt 0) { Write-Host "$($fail.Count) Fehler." -ForegroundColor Red; exit 1 }
Write-Host 'Referenz-Abnahme Eingabe: alles ok.' -ForegroundColor Green
