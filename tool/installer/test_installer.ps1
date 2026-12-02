<#
.SYNOPSIS
  Probelauf des Inno-Installers mit umgelenkten Zielen (aendert nichts an der
  echten Areole-Installation).

.DESCRIPTION
  1. Testfassung bauen (tool\build_installer.ps1 -SkipBuild -TestRoot <tmp>):
     eigene AppId, eigener Mutex, Registry unter HKCU\Software\AreoleInstallerTestInno,
     Startmenue/Desktop/Nutzerdaten unter <tmp>
  2. Skript-Installation (install_windows.ps1) in dieselben Testziele legen
  3. Setup /VERYSILENT /CURRENTUSER /DIR=<tmp>: Uebernahme pruefen (alter
     Apps-&-Features-Eintrag weg, gleiche Registry, Nutzerdaten bleiben, VC-DLLs da)
  4. "Laufende Areole" (Test-Mutex aus einem Hilfsprozess): Setup und Deinstallation
     brechen ohne Rueckfrage ab, nichts wird geschlossen
  5. Update mit Desktop-Verknuepfung, dann stille Deinstallation: alles weg,
     Einstellungen/Sicherungen bleiben (Standard "Nein")
  Vorher/nachher wird der Stand der echten Installation verglichen.

  Braucht einen Release-Build (build\windows\x64\runner\Release) und
  P:\programs\innosetup\ISCC.exe. Exit 0 = alles gut.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tool\installer\test_installer.ps1
#>
[CmdletBinding()]
param(
  [string]$ReleaseDir = '',
  [string]$Iscc = 'P:\programs\innosetup\ISCC.exe',
  # Fertige Testfassung nehmen statt neu zu bauen (nur zusammen mit -TestRoot).
  [string]$Setup = '',
  [string]$TestRoot = ''
)

$ErrorActionPreference = 'Stop'
$tool = Split-Path -Parent $PSScriptRoot
$repo = Split-Path -Parent $tool
if (-not $ReleaseDir) { $ReleaseDir = Join-Path $repo 'build\windows\x64\runner\Release' }
$ownRoot = -not $TestRoot
if ($ownRoot) { $TestRoot = Join-Path ([IO.Path]::GetTempPath()) ("areole_inno_" + [guid]::NewGuid().ToString('N').Substring(0, 8)) }
$appDir = Join-Path $TestRoot 'Programs\Areole'
$startDir = Join-Path $TestRoot 'Startmenue'
$desktopDir = Join-Path $TestRoot 'Desktop'
$userData = Join-Path $TestRoot 'AppData\INTSODE\Areole Mindmap'
# Muss zu areole.iss (Testfassung) passen.
$regRoot = 'HKCU:\Software\AreoleInstallerTestInno'
$testGuid = '{2A558363-1C11-4102-81A6-535A822925BB}'
$innoKey = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\${testGuid}_is1"
$testMutex = 'Local\IntsodeAreoleMindmapInstallerTest'

$failures = New-Object System.Collections.Generic.List[string]
function Check([bool]$ok, [string]$what) {
  if ($ok) { Write-Host "  ok    $what" -ForegroundColor Green }
  else { Write-Host "  FEHLER $what" -ForegroundColor Red; $failures.Add($what) }
}
function Step([string]$text) { Write-Host "==> $text" -ForegroundColor Cyan }
function RegValue([string]$key, [string]$name) {
  if (-not (Test-Path $key)) { return $null }
  return (Get-Item $key).GetValue($name)
}
function LinkAppId([string]$lnk) {
  $sh = New-Object -ComObject Shell.Application
  $item = $sh.NameSpace((Split-Path $lnk)).ParseName((Split-Path $lnk -Leaf))
  if (-not $item) { return $null }
  return $item.ExtendedProperty('System.AppUserModel.ID')
}
function Run-Setup([string[]]$extra) {
  $log = Join-Path $TestRoot ("setup_{0}.log" -f [DateTime]::Now.Ticks)
  $argList = @('/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/CURRENTUSER', "/DIR=`"$appDir`"", "/LOG=`"$log`"") + $extra
  $p = Start-Process -FilePath $Setup -ArgumentList $argList -Wait -PassThru
  return @{ Code = $p.ExitCode; Log = $log }
}
function Run-Uninstall {
  $un = Join-Path $appDir 'unins000.exe'
  $p = Start-Process -FilePath $un -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART' -Wait -PassThru
  return $p.ExitCode
}
function Wait-Until([scriptblock]$cond, [int]$seconds = 60) {
  for ($i = 0; $i -lt $seconds * 4; $i++) { if (& $cond) { return $true }; Start-Sleep -Milliseconds 250 }
  return [bool](& $cond)
}

# Stand der echten Installation (darf sich nicht aendern).
function Real-State {
  $classes = 'HKCU:\Software\Classes'
  $lnk = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Areole Mindmap.lnk'
  $exe = Join-Path $env:LOCALAPPDATA 'Programs\Areole\areole.exe'
  $owp = "$classes\.mmap\OpenWithProgids"
  [ordered]@{
    progIdCommand = RegValue "$classes\Areole.mmap\shell\open\command" ''
    appCommand    = RegValue "$classes\Applications\areole.exe\shell\open\command" ''
    mmapDefault   = RegValue "$classes\.mmap" ''
    openWith      = if (Test-Path $owp) { ((Get-Item $owp).GetValueNames() | Sort-Object) -join ',' } else { '' }
    userChoice    = RegValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\FileExts\.mmap\UserChoice' 'ProgId'
    scriptEntry   = RegValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\Areole' 'DisplayVersion'
    realInno      = Test-Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\{E87AA876-4913-48C1-B65E-DABDC5116CB4}_is1'
    windowPlace   = Test-Path 'HKCU:\Software\INTSODE\Areole'
    startLink     = if (Test-Path $lnk) { (Get-Item $lnk).LastWriteTimeUtc.Ticks } else { 0 }
    programExe    = if (Test-Path $exe) { (Get-Item $exe).LastWriteTimeUtc.Ticks } else { 0 }
    userDataReal  = Test-Path (Join-Path $env:APPDATA 'INTSODE\Areole Mindmap')
  }
}

$helper = $null
$before = Real-State
try {
  New-Item -ItemType Directory -Force -Path $TestRoot | Out-Null
  if (-not $Setup) {
    Step 'Testfassung bauen'
    $Setup = & (Join-Path $tool 'build_installer.ps1') -SkipBuild -ReleaseDir $ReleaseDir -Iscc $Iscc -TestRoot $TestRoot -OutputDir (Join-Path $TestRoot 'out') | Select-Object -Last 1
  }
  if (-not (Test-Path $Setup)) { throw "Setup fehlt: $Setup" }

  Step 'Skript-Installation in die Testziele (Ausgangslage der Uebernahme)'
  & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $tool 'install_windows.ps1') -SkipBuild -SourceDir $ReleaseDir -InstallDir $appDir -StartMenuDir $startDir -RegistryRoot $regRoot | Out-Null
  if ($LASTEXITCODE -ne 0) { throw "install_windows.ps1 (Testziel) fehlgeschlagen (Exit $LASTEXITCODE)." }
  Check (Test-Path "$regRoot\Microsoft\Windows\CurrentVersion\Uninstall\Areole") 'Skript-Eintrag "Apps & Features" (Test) vorhanden'
  New-Item -ItemType Directory -Force -Path (Join-Path $userData 'Sicherungen') | Out-Null
  Set-Content -Path (Join-Path $userData 'shared_preferences.json') -Value '{"probe":1}'
  Set-Content -Path (Join-Path $userData 'Sicherungen\probe.mmap') -Value 'x'
  New-Item -Path "$regRoot\INTSODE\Areole" -Force | Out-Null
  New-ItemProperty -Path "$regRoot\INTSODE\Areole" -Name WindowPlacement -Value 'probe' -Force | Out-Null

  Step 'Stille Installation ueber die Skript-Installation'
  $r = Run-Setup @()
  Check ($r.Code -eq 0) "Setup Exit 0 (ist $($r.Code), Log $($r.Log))"
  foreach ($f in 'areole.exe', 'flutter_windows.dll', 'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll', 'data\flutter_assets\AssetManifest.bin', 'unins000.exe') {
    Check (Test-Path (Join-Path $appDir $f)) "Datei $f"
  }
  Check (-not (Test-Path (Join-Path $appDir 'uninstall_windows.ps1'))) 'uninstall_windows.ps1 der Skript-Installation entfernt'
  Check (-not (Test-Path "$regRoot\Microsoft\Windows\CurrentVersion\Uninstall\Areole")) 'alter Eintrag "Apps & Features" entfernt (kein doppelter Eintrag)'
  Check ((RegValue $innoKey 'DisplayName') -eq 'Areole Mindmap (Installer-Test)') 'neuer Eintrag "Apps & Features"'
  Check ((RegValue $innoKey 'DisplayVersion') -match '^\d+\.\d+\.\d+$') 'DisplayVersion'
  Check ((RegValue $innoKey 'Publisher') -eq 'INTSODE') 'Publisher INTSODE'
  $lnk = Join-Path $startDir 'Areole Mindmap.lnk'
  Check (Test-Path $lnk) 'Startmenue-Verknuepfung'
  Check ((LinkAppId $lnk) -eq 'INTSODE.AreoleMindmap') 'AppUserModelID an der Verknuepfung'
  Check (-not (Test-Path (Join-Path $desktopDir 'Areole Mindmap.lnk'))) 'keine Desktop-Verknuepfung (Standard aus)'
  $exe = Join-Path $appDir 'areole.exe'
  Check ((RegValue "$regRoot\Classes\Areole.mmap\shell\open\command" '') -eq "`"$exe`" `"%1`"") 'ProgID-Befehl'
  Check ((RegValue "$regRoot\Classes\Areole.mmap" 'FriendlyTypeName') -eq 'Mindmap (.mmap)') 'FriendlyTypeName (Umlaute/Encoding)'
  Check (((Get-Item "$regRoot\Classes\.mmap\OpenWithProgids").GetValueNames()) -contains 'Areole.mmap') 'OpenWithProgids'
  Check ([string]::IsNullOrEmpty((RegValue "$regRoot\Classes\.mmap" ''))) 'Standard-App von .mmap nicht gesetzt'
  Check ((RegValue "$regRoot\Classes\.areole" '') -eq 'Areole.areole') 'Standard-App von .areole = Areole'
  Check ((RegValue "$regRoot\Classes\Areole.areole\DefaultIcon" '') -eq "$exe,1") 'Dateisymbol .areole (Symbol 1)'
  Check ((RegValue "$regRoot\Classes\Areole.areole" 'FriendlyTypeName') -eq 'Areole-Mindmap (.areole)') 'FriendlyTypeName .areole'
  Check (((Get-Item "$regRoot\Classes\.xmind\OpenWithProgids").GetValueNames()) -contains 'Areole.mmap') 'OpenWithProgids .xmind'
  Check ((RegValue "$regRoot\Classes\Applications\areole.exe\shell\open\command" '') -eq "`"$exe`" `"%1`"") 'Applications\areole.exe'
  $types = (Get-Item "$regRoot\Classes\Applications\areole.exe\SupportedTypes").GetValueNames()
  Check (($types -contains '.mmap') -and ($types -contains '.mmat') -and ($types -contains '.opml') -and ($types -contains '.areole')) 'SupportedTypes .areole .mmap .mmat .opml'
  Check (Test-Path (Join-Path $userData 'Sicherungen\probe.mmap')) 'Sicherungen bleiben bei der Uebernahme'

  Step 'Laufende Areole (Test-Mutex): Setup und Deinstallation brechen ab'
  $code = "`$m = New-Object Threading.Mutex(`$false, '$testMutex'); Start-Sleep -Seconds 300"
  $helper = Start-Process powershell.exe -ArgumentList '-NoProfile', '-Command', $code -WindowStyle Hidden -PassThru
  $held = Wait-Until { try { $m = [Threading.Mutex]::OpenExisting($testMutex); $m.Dispose(); $true } catch { $false } } 20
  Check $held 'Test-Mutex gesetzt'
  $stamp = (Get-Item $exe).LastWriteTimeUtc
  $r = Run-Setup @()
  Check ($r.Code -ne 0) "Setup bricht bei laufender Areole ab (Exit $($r.Code))"
  Check ((Get-Content $r.Log -Raw -Encoding UTF8) -match 'noch ge.{1,2}ffnet') 'Log nennt den Grund'
  Check ((Get-Item $exe).LastWriteTimeUtc -eq $stamp) 'nichts ueberschrieben'
  $u = Run-Uninstall
  Check ($u -ne 0) "Deinstallation bricht bei laufender Areole ab (Exit $u)"
  Check (Test-Path $exe) 'Programm noch da'
  Check (-not $helper.HasExited) 'Hilfsprozess (Test-Mutex) wurde nicht beendet'
  Stop-Process -Id $helper.Id -Force; $helper = $null

  Step 'Update mit Desktop-Verknuepfung'
  $r = Run-Setup @('/TASKS="desktopicon"')
  Check ($r.Code -eq 0) "Update Exit 0 (ist $($r.Code))"
  Check (Test-Path (Join-Path $desktopDir 'Areole Mindmap.lnk')) 'Desktop-Verknuepfung mit Haekchen'
  Check ((Get-ChildItem "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall" | Where-Object { (RegValue $_.PSPath 'DisplayName') -eq 'Areole Mindmap (Installer-Test)' }).Count -eq 1) 'genau ein Eintrag nach dem Update'

  Step 'Stille Deinstallation'
  $u = Run-Uninstall
  Check ($u -eq 0) "Deinstallation Exit 0 (ist $u)"
  Check (Wait-Until { -not (Test-Path $innoKey) }) 'Eintrag "Apps & Features" entfernt'
  Check (Wait-Until { -not (Test-Path $exe) }) 'Programmdateien entfernt'
  Check (Wait-Until { -not (Test-Path $appDir) }) 'Programmordner entfernt'
  Check (-not (Test-Path $lnk)) 'Startmenue-Verknuepfung entfernt'
  Check (-not (Test-Path (Join-Path $desktopDir 'Areole Mindmap.lnk'))) 'Desktop-Verknuepfung entfernt'
  Check (-not (Test-Path "$regRoot\Classes\Areole.mmap")) 'ProgID entfernt'
  Check (-not (Test-Path "$regRoot\Classes\Areole.areole")) 'ProgID .areole entfernt'
  Check ([string]::IsNullOrEmpty((RegValue "$regRoot\Classes\.areole" ''))) 'Zuordnung .areole entfernt'
  Check (-not (Test-Path "$regRoot\Classes\Applications\areole.exe")) 'Applications\areole.exe entfernt'
  $owp = "$regRoot\Classes\.mmap\OpenWithProgids"
  Check (-not ((Test-Path $owp) -and ((Get-Item $owp).GetValueNames() -contains 'Areole.mmap'))) 'OpenWithProgids-Wert entfernt'
  Check (-not (Test-Path "$regRoot\INTSODE\Areole")) 'Fensterposition entfernt'
  Check (Test-Path (Join-Path $userData 'shared_preferences.json')) 'Einstellungen bleiben (Standard "Nein")'
  Check (Test-Path (Join-Path $userData 'Sicherungen\probe.mmap')) 'Sicherungen bleiben (Standard "Nein")'
} finally {
  if ($helper -and -not $helper.HasExited) { Stop-Process -Id $helper.Id -Force }
  # Aufraeumen, auch nach Fehlern (nur Testziele).
  if (Test-Path (Join-Path $appDir 'unins000.exe')) { $null = Run-Uninstall; $null = Wait-Until { -not (Test-Path $innoKey) } 30 }
  if (Test-Path $innoKey) { Remove-Item $innoKey -Recurse -Force }
  if (Test-Path $regRoot) { Remove-Item $regRoot -Recurse -Force }
  if ($ownRoot -and (Test-Path $TestRoot)) { Remove-Item -LiteralPath $TestRoot -Recurse -Force -ErrorAction SilentlyContinue }
}

Step 'Echte Installation unveraendert?'
$after = Real-State
foreach ($k in $before.Keys) { Check ("$($before[$k])" -eq "$($after[$k])") "echt: $k unveraendert" }

if ($failures.Count) { Write-Host "$($failures.Count) Pruefung(en) fehlgeschlagen." -ForegroundColor Red; exit 1 }
Write-Host 'Alle Pruefungen bestanden.' -ForegroundColor Green
exit 0
