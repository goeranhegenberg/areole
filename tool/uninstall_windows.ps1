<#
.SYNOPSIS
  Entfernt Areole Mindmap (Gegenstueck zu tool\install_windows.ps1).

.DESCRIPTION
  Beendet laufende Areole, loescht Programmordner, Startmenue-Verknuepfung,
  "Apps & Features"-Eintrag, Dateizuordnung von .areole, "Oeffnen mit"-
  Registrierung (.mmap und weitere Formate) und die gemerkte Fensterposition.
  Die bisherige Standard-App fuer .mmap usw. bleibt unberuehrt. Eine Installation per Installer (Areole-Setup-<v>.exe) entfernt man
  besser ueber "Apps & Features"; dieses Skript loescht dann auch dessen Eintrag.
  Maps, Sicherungen und Einstellungen bleiben erhalten, ausser mit -RemoveUserData.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File "%LOCALAPPDATA%\Programs\Areole\uninstall_windows.ps1"
  powershell -ExecutionPolicy Bypass -File tool\uninstall_windows.ps1 -WhatIf
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
  [string]$InstallDir = (Join-Path $env:LOCALAPPDATA 'Programs\Areole'),
  [string]$StartMenuDir = (Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs'),
  [string]$RegistryRoot = 'HKCU:\Software',
  # Auch Sicherungen/Einstellungen (%APPDATA%\INTSODE\Areole Mindmap) loeschen.
  [switch]$RemoveUserData,
  # Ohne Abschlussmeldung (Apps & Features "Deinstallieren").
  [switch]$Quiet
)

$ErrorActionPreference = 'Stop'
$exeName = 'areole.exe'
$classes = "$RegistryRoot\Classes"

function Remove-IfExists([string]$path, [string]$what) {
  if (Test-Path -LiteralPath $path) {
    if ($PSCmdlet.ShouldProcess($path, "entfernen ($what)")) {
      Remove-Item -LiteralPath $path -Recurse -Force
    }
  }
}

# Laufende Areole aus dem Installationsordner beenden.
Get-Process -Name 'areole' -ErrorAction SilentlyContinue | Where-Object {
  try { $_.Path -and ($_.Path -like "$InstallDir\*") } catch { $false }
} | ForEach-Object {
  if ($PSCmdlet.ShouldProcess("areole.exe (PID $($_.Id))", 'beenden')) {
    # Nie hart beenden: Areole fragt bei ungespeicherten Aenderungen nach.
    $null = $_.CloseMainWindow()
    if (-not $_.WaitForExit(20000)) {
      throw "Areole ist noch geoeffnet (evtl. wartet die Frage 'Aenderungen speichern?'). Bitte Areole schliessen und das Skript erneut starten."
    }
  }
}

Remove-IfExists (Join-Path $StartMenuDir 'Areole Mindmap.lnk') 'Startmenue'
Remove-IfExists "$RegistryRoot\Microsoft\Windows\CurrentVersion\Uninstall\Areole" 'Apps & Features'
# Eintrag des Inno-Installers (AppId aus tool\installer\areole.iss).
Remove-IfExists "$RegistryRoot\Microsoft\Windows\CurrentVersion\Uninstall\{E87AA876-4913-48C1-B65E-DABDC5116CB4}_is1" 'Apps & Features (Installer)'
Remove-IfExists "$classes\Areole.mmap" 'ProgID'
Remove-IfExists "$classes\Areole.areole" 'ProgID .areole'
Remove-IfExists "$classes\Applications\$exeName" 'Oeffnen mit'
# .areole gehoert Areole: Schluessel nur entfernen, wenn er noch auf uns zeigt.
$own = "$classes\.areole"
if ((Test-Path $own) -and ((Get-Item $own).GetValue('') -eq 'Areole.areole')) {
  Remove-IfExists $own 'Dateizuordnung .areole'
}
# Gleiche Liste wie in install_windows.ps1.
foreach ($ext in '.mmap', '.mmat', '.opml', '.md', '.xmind', '.mm', '.smmx', '.canvas', '.mmd', '.puml') {
  $owp = "$classes\$ext\OpenWithProgids"
  if ((Test-Path $owp) -and ((Get-Item $owp).GetValueNames() -contains 'Areole.mmap')) {
    if ($PSCmdlet.ShouldProcess("$owp\Areole.mmap", 'entfernen')) {
      Remove-ItemProperty -Path $owp -Name 'Areole.mmap'
    }
  }
}
Remove-IfExists "$RegistryRoot\INTSODE\Areole" 'Fensterposition'
if ($RemoveUserData) {
  Remove-IfExists (Join-Path $env:APPDATA 'INTSODE\Areole Mindmap') 'Sicherungen/Einstellungen'
}

# Programmordner: dieses Skript liegt evtl. darin - erst alles andere loeschen,
# dann den Ordner nach Skriptende per cmd entfernen lassen.
if (Test-Path -LiteralPath $InstallDir) {
  if ($PSCmdlet.ShouldProcess($InstallDir, 'Programmordner entfernen')) {
    $self = $MyInvocation.MyCommand.Path
    Get-ChildItem -LiteralPath $InstallDir -Force | Where-Object { $_.FullName -ne $self } |
      Remove-Item -Recurse -Force
    if ($self -and ($self -like "$InstallDir\*")) {
      Start-Process -WindowStyle Hidden -FilePath cmd.exe -ArgumentList "/c ping -n 3 127.0.0.1 >nul & rmdir /s /q `"$InstallDir`""
    } else {
      Remove-Item -LiteralPath $InstallDir -Recurse -Force
    }
  }
}

if (-not ('AreoleNative.ShellNotify' -as [type])) {
  Add-Type -Namespace AreoleNative -Name ShellNotify -MemberDefinition '[DllImport("shell32.dll")] public static extern void SHChangeNotify(int e, uint f, System.IntPtr a, System.IntPtr b);'
}
if (-not $WhatIfPreference) { [AreoleNative.ShellNotify]::SHChangeNotify(0x08000000, 0, [IntPtr]::Zero, [IntPtr]::Zero) }
if (-not $Quiet) { Write-Host 'Areole Mindmap wurde entfernt.' }
