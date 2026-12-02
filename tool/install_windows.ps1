<#
.SYNOPSIS
  Baut Areole Mindmap und installiert es fuer den aktuellen Benutzer (ohne Admin).

.DESCRIPTION
  1. flutter build windows --release (unter der Build-Sperre P:\tmp\areole-heavy.lock)
  2. laufende Areole beenden, Release-Ordner nach %LOCALAPPDATA%\Programs\Areole kopieren
  3. Startmenue-Verknuepfung "Areole Mindmap" (mit Icon und AppUserModelID)
  4. Eintrag unter "Apps & Features" (HKCU ...\Uninstall\Areole)
  5. Eigenes Format .areole: Standard-App ist Areole (mit Dateisymbol)
  6. "Oeffnen mit" fuer .mmap und die anderen Mindmap-Formate - deren bisherige
     Standard-App bleibt (nur OpenWithProgids)

  Aus einem entpackten Download-ZIP (areole.exe liegt neben diesem Skript)
  wird nichts gebaut: das Skript installiert den Inhalt des ZIP-Ordners
  (wie -SourceDir <Ordner>). Dafuer sind weder Flutter noch das Repo noetig.

  Aktualisieren = dasselbe Skript noch einmal ausfuehren. Ist Areole schon mit dem
  Installer (Areole-Setup-<v>.exe) installiert, aktualisiert das Skript nur die
  Dateien; der Eintrag unter "Apps & Features" bleibt der des Installers.
  Entfernen: tool\uninstall_windows.ps1 oder "Apps & Features" -> Areole Mindmap.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tool\install_windows.ps1
  powershell -ExecutionPolicy Bypass -File tool\install_windows.ps1 -WhatIf
  powershell -ExecutionPolicy Bypass -File tool\install_windows.ps1 -SkipBuild
  powershell -ExecutionPolicy Bypass -File .\install_windows.ps1   (im entpackten ZIP)
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
  # Vorhandenen Release-Build nehmen (kein flutter build).
  [switch]$SkipBuild,
  # Ordner mit areole.exe (z. B. entpacktes ZIP); leer = neben dem Skript,
  # sonst der Release-Build des Repos. Mit Quellordner wird nie gebaut.
  [string]$SourceDir = '',
  # Zielordner der Installation.
  [string]$InstallDir = (Join-Path $env:LOCALAPPDATA 'Programs\Areole'),
  # Flutter-Aufruf.
  [string]$Flutter = 'P:\programs\flutter\bin\flutter.bat',
  # Build-Sperre (mkdir-Mutex mit anderen Agenten/Builds); leer = keine.
  [string]$HeavyLock = 'P:\tmp\areole-heavy.lock',
  # Startmenue-Ordner (fuer Tests umlenkbar).
  [string]$StartMenuDir = (Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs'),
  # Registry-Wurzel unter HKCU (fuer Tests umlenkbar).
  [string]$RegistryRoot = 'HKCU:\Software'
)

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$exeName = 'areole.exe'
$releaseDir = Join-Path $repo 'build\windows\x64\runner\Release'
# Entpacktes ZIP: die Programmdateien liegen neben dem Skript.
$packaged = $false
if ($SourceDir) { $releaseDir = $SourceDir; $packaged = $true }
elseif (Test-Path (Join-Path $PSScriptRoot $exeName)) { $releaseDir = $PSScriptRoot; $packaged = $true }
if ($packaged) { $SkipBuild = $true }
$appName = 'Areole Mindmap'
$appId = 'INTSODE.AreoleMindmap'
$progId = 'Areole.mmap'
# Eigenes Format: Areole ist Standard-App (Dateisymbol = Symbol 1 in areole.exe).
$ownProgId = 'Areole.areole'
$ownExt = '.areole'
$ownMime = 'application/vnd.intsode.areole+zip'
# Weitere Formate nur fuer "Oeffnen mit" (gleiche Liste in tool\installer\areole.iss,
# android/app/src/main/AndroidManifest.xml; Test test/tool/file_types_test.dart).
$openWithTypes = '.mmap', '.mmat', '.opml', '.md', '.xmind', '.mm', '.smmx', '.canvas', '.mmd', '.puml'
$exe = Join-Path $InstallDir $exeName
$shortcut = Join-Path $StartMenuDir "$appName.lnk"
$classes = "$RegistryRoot\Classes"
$uninstallKey = "$RegistryRoot\Microsoft\Windows\CurrentVersion\Uninstall\Areole"
# Eintrag des Inno-Installers (AppId aus tool\installer\areole.iss).
$innoKey = "$RegistryRoot\Microsoft\Windows\CurrentVersion\Uninstall\{E87AA876-4913-48C1-B65E-DABDC5116CB4}_is1"
$viaInstaller = Test-Path $innoKey

function Step([string]$text) { Write-Host "==> $text" -ForegroundColor Cyan }

# Version aus pubspec.yaml (version: 1.2.3+4), im ZIP aus areole.exe
$version = '1.0.0'
$pubspecFile = Join-Path $repo 'pubspec.yaml'
if (-not $packaged -and (Test-Path $pubspecFile)) {
  $pubspec = Get-Content $pubspecFile | Where-Object { $_ -match '^version:\s*([0-9.]+)' } | Select-Object -First 1
  if ($pubspec -match '^version:\s*([0-9.]+)') { $version = $Matches[1] }
} elseif (Test-Path (Join-Path $releaseDir $exeName)) {
  $pv = (Get-Item (Join-Path $releaseDir $exeName)).VersionInfo.ProductVersion
  if ($pv -match '^([0-9]+(\.[0-9]+){0,2})') { $version = $Matches[1] }
}

# ------------------------------------------------------------ 1. Build
if (-not $SkipBuild) {
  Step "Baue Release (flutter build windows --release)"
  if ($PSCmdlet.ShouldProcess($repo, 'flutter build windows --release')) {
    $locked = $false
    if ($HeavyLock -and (Test-Path (Split-Path -Parent $HeavyLock))) {
      $waited = 0
      while ($true) {
        try { New-Item -ItemType Directory -Path $HeavyLock -ErrorAction Stop | Out-Null; $locked = $true; break }
        catch {
          if ($waited -eq 0) { Write-Host "    warte auf Build-Sperre $HeavyLock ..." }
          Start-Sleep -Seconds 15; $waited += 15
          if ($waited -ge 1800) { throw "Build-Sperre $HeavyLock seit 30 min belegt. Laeuft noch ein Build? Sonst Ordner loeschen und erneut starten." }
        }
      }
    }
    try {
      Push-Location $repo
      & $Flutter build windows --release
      if ($LASTEXITCODE -ne 0) { throw "flutter build windows ist fehlgeschlagen (Exit $LASTEXITCODE). Ausgabe oben pruefen, dann erneut starten." }
    } finally {
      Pop-Location
      if ($locked) { Remove-Item $HeavyLock -Force -ErrorAction SilentlyContinue }
    }
  }
}
if (-not (Test-Path (Join-Path $releaseDir $exeName))) {
  if ($WhatIfPreference) { Write-Host "    (WhatIf) Release-Build fehlt noch: $releaseDir" }
  else { throw "Kein Release-Build unter $releaseDir. Ohne -SkipBuild starten oder 'flutter build windows --release' ausfuehren." }
}

# ------------------------------------------------------------ 2. Kopieren
Step "Installiere nach $InstallDir"
$running = Get-Process -Name 'areole' -ErrorAction SilentlyContinue | Where-Object {
  try { $_.Path -and ($_.Path -like "$InstallDir\*") } catch { $false }
}
foreach ($p in $running) {
  if ($PSCmdlet.ShouldProcess("areole.exe (PID $($p.Id))", 'beenden')) {
    # Nie hart beenden: Areole fragt bei ungespeicherten Aenderungen nach.
    $null = $p.CloseMainWindow()
    if (-not $p.WaitForExit(20000)) {
      throw "Areole ist noch geoeffnet (evtl. wartet die Frage 'Aenderungen speichern?'). Bitte Areole schliessen und das Skript erneut starten."
    }
  }
}
if ($PSCmdlet.ShouldProcess($InstallDir, "Release-Dateien kopieren")) {
  New-Item -ItemType Directory -Force -Path $InstallDir | Out-Null
  # /MIR: alte Dateien einer frueheren Version verschwinden; Uninstaller (Skript und
  # Inno unins000.*) bleiben per /XF. Aus dem ZIP: die Installationshilfen gehoeren
  # nicht in den Programmordner.
  & robocopy $releaseDir $InstallDir /MIR /NFL /NDL /NJH /NJS /NP /XF uninstall_windows.ps1 install_windows.ps1 'Areole installieren.cmd' LIESMICH.txt unins*.exe unins*.dat | Out-Null
  if ($LASTEXITCODE -ge 8) { throw "Kopieren nach $InstallDir fehlgeschlagen (robocopy $LASTEXITCODE). Ist Areole noch geoeffnet?" }
  # robocopy meldet 1-7 bei Erfolg (Dateien kopiert); nicht als Exit-Code des Skripts weiterreichen.
  $global:LASTEXITCODE = 0
  # Aus dem Repo: VC++-Laufzeit neben areole.exe wie im Installer/ZIP (dort liegt sie schon im Ordner).
  $vcHelper = Join-Path $PSScriptRoot 'installer\vc_runtime.ps1'
  if (-not $packaged -and (Test-Path $vcHelper)) {
    . $vcHelper
    try { Copy-VcRuntime (Find-VcRuntimeDir) $InstallDir }
    catch { Write-Warning "VC++-Laufzeit nicht mitkopiert: $($_.Exception.Message)" }
  }
  if (-not $viaInstaller) { Copy-Item (Join-Path $PSScriptRoot 'uninstall_windows.ps1') (Join-Path $InstallDir 'uninstall_windows.ps1') -Force }
  # Heruntergeladene Dateien tragen die Internet-Markierung (SmartScreen-Rueckfrage).
  if ($packaged) { Get-ChildItem -LiteralPath $InstallDir -Recurse -File | Unblock-File }
}

# ------------------------------------------------------------ 3. Startmenue
Step "Startmenue-Verknuepfung $shortcut"
if ($PSCmdlet.ShouldProcess($shortcut, 'Verknuepfung anlegen')) {
  New-Item -ItemType Directory -Force -Path $StartMenuDir | Out-Null
  $shell = New-Object -ComObject WScript.Shell
  $lnk = $shell.CreateShortcut($shortcut)
  $lnk.TargetPath = $exe
  $lnk.WorkingDirectory = $InstallDir
  $lnk.IconLocation = "$exe,0"
  $lnk.Description = 'Areole Mindmap - die offene Mindmap-App'
  $lnk.Save()
  [void][Runtime.InteropServices.Marshal]::ReleaseComObject($shell)

  # AppUserModelID in die Verknuepfung schreiben (gleiche ID setzt areole.exe).
  if (-not ('AreoleLnk' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class AreoleLnk {
  [ComImport, Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IPropertyStore {
    int GetCount(out uint c); int GetAt(uint i, out PropertyKey k);
    int GetValue(ref PropertyKey k, [Out] PropVariant v);
    int SetValue(ref PropertyKey k, [In] PropVariant v); int Commit();
  }
  [ComImport, Guid("0000010b-0000-0000-C000-000000000046"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IPersistFile {
    int GetClassID(out Guid g); [PreserveSig] int IsDirty();
    void Load([MarshalAs(UnmanagedType.LPWStr)] string f, uint m);
    void Save([MarshalAs(UnmanagedType.LPWStr)] string f, bool r);
    void SaveCompleted([MarshalAs(UnmanagedType.LPWStr)] string f);
    void GetCurFile([MarshalAs(UnmanagedType.LPWStr)] out string f);
  }
  [StructLayout(LayoutKind.Sequential, Pack = 4)]
  public struct PropertyKey { public Guid fmtid; public uint pid; }
  [StructLayout(LayoutKind.Sequential)]
  public class PropVariant { public ushort vt; ushort r1, r2, r3; public IntPtr p; int p2; }
  [ComImport, Guid("00021401-0000-0000-C000-000000000046")] class ShellLink {}
  public static void SetAppId(string lnkPath, string appId) {
    object link = new ShellLink();
    ((IPersistFile)link).Load(lnkPath, 2);
    var store = (IPropertyStore)link;
    var key = new PropertyKey { fmtid = new Guid("9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3"), pid = 5 };
    var v = new PropVariant { vt = 31, p = Marshal.StringToCoTaskMemUni(appId) };
    try { store.SetValue(ref key, v); store.Commit(); ((IPersistFile)link).Save(lnkPath, true); }
    finally { Marshal.FreeCoTaskMem(v.p); Marshal.ReleaseComObject(link); }
  }
}
'@
  }
  [AreoleLnk]::SetAppId($shortcut, $appId)
}

# ------------------------------------------------------------ 4. Apps & Features
Step "Eintrag unter Apps & Features"
if ($viaInstaller) {
  # Mit dem Installer installiert: dessen Eintrag behalten (kein doppelter Eintrag).
  Write-Host "    Installer-Eintrag vorhanden - nur die Version wird aktualisiert"
  if ($PSCmdlet.ShouldProcess($innoKey, 'DisplayVersion setzen')) {
    New-ItemProperty -Path $innoKey -Name DisplayVersion -Value $version -PropertyType String -Force | Out-Null
  }
} elseif ($PSCmdlet.ShouldProcess($uninstallKey, 'Registry schreiben')) {
  New-Item -Path $uninstallKey -Force | Out-Null
  $sizeKb = 0
  if (Test-Path $InstallDir) {
    $sizeKb = [int]((Get-ChildItem $InstallDir -Recurse -File | Measure-Object Length -Sum).Sum / 1KB)
  }
  $uninstallCmd = "powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$InstallDir\uninstall_windows.ps1`""
  $values = @{
    DisplayName     = $appName
    DisplayVersion  = $version
    Publisher       = 'INTSODE'
    DisplayIcon     = "$exe,0"
    InstallLocation = $InstallDir
    UninstallString = $uninstallCmd
    QuietUninstallString = "$uninstallCmd -Quiet"
    URLInfoAbout    = 'https://intsode.com'
    InstallDate     = (Get-Date -Format 'yyyyMMdd')
  }
  foreach ($k in $values.Keys) { New-ItemProperty -Path $uninstallKey -Name $k -Value $values[$k] -PropertyType String -Force | Out-Null }
  New-ItemProperty -Path $uninstallKey -Name EstimatedSize -Value $sizeKb -PropertyType DWord -Force | Out-Null
  New-ItemProperty -Path $uninstallKey -Name NoModify -Value 1 -PropertyType DWord -Force | Out-Null
  New-ItemProperty -Path $uninstallKey -Name NoRepair -Value 1 -PropertyType DWord -Force | Out-Null
}

# ------------------------------------------------------------ 5. Eigenes Format
Step "Dateizuordnung $ownExt (Areole ist Standard-App)"
if ($PSCmdlet.ShouldProcess("$classes\$ownProgId, $classes\$ownExt", 'Registry schreiben')) {
  $open = "`"$exe`" `"%1`""
  New-Item -Path "$classes\$ownProgId\DefaultIcon" -Force | Out-Null
  New-Item -Path "$classes\$ownProgId\shell\open\command" -Force | Out-Null
  Set-Item -Path "$classes\$ownProgId" -Value 'Areole-Mindmap'
  New-ItemProperty -Path "$classes\$ownProgId" -Name FriendlyTypeName -Value 'Areole-Mindmap (.areole)' -PropertyType String -Force | Out-Null
  Set-Item -Path "$classes\$ownProgId\DefaultIcon" -Value "$exe,1"
  Set-Item -Path "$classes\$ownProgId\shell\open\command" -Value $open
  New-ItemProperty -Path "$classes\$ownProgId\shell\open" -Name FriendlyAppName -Value $appName -PropertyType String -Force | Out-Null
  New-Item -Path "$classes\$ownExt\OpenWithProgids" -Force | Out-Null
  Set-Item -Path "$classes\$ownExt" -Value $ownProgId
  New-ItemProperty -Path "$classes\$ownExt" -Name 'Content Type' -Value $ownMime -PropertyType String -Force | Out-Null
  New-ItemProperty -Path "$classes\$ownExt" -Name PerceivedType -Value 'document' -PropertyType String -Force | Out-Null
  New-ItemProperty -Path "$classes\$ownExt\OpenWithProgids" -Name $ownProgId -Value ([byte[]]@()) -PropertyType None -Force | Out-Null
}

# ------------------------------------------------------------ 6. Oeffnen mit
Step "Oeffnen mit fuer $($openWithTypes -join ' ') (Standard-App bleibt unveraendert)"
if ($PSCmdlet.ShouldProcess("$classes\$progId, OpenWithProgids, Applications\$exeName", 'Registry schreiben')) {
  $open = "`"$exe`" `"%1`""
  # ProgID
  New-Item -Path "$classes\$progId\DefaultIcon" -Force | Out-Null
  New-Item -Path "$classes\$progId\shell\open\command" -Force | Out-Null
  Set-Item -Path "$classes\$progId" -Value 'Mindmap (Areole)'
  New-ItemProperty -Path "$classes\$progId" -Name FriendlyTypeName -Value 'Mindmap (.mmap)' -PropertyType String -Force | Out-Null
  Set-Item -Path "$classes\$progId\DefaultIcon" -Value "$exe,0"
  Set-Item -Path "$classes\$progId\shell\open\command" -Value $open
  New-ItemProperty -Path "$classes\$progId\shell\open" -Name FriendlyAppName -Value $appName -PropertyType String -Force | Out-Null
  # Nur in die "Oeffnen mit"-Liste - (Standard) dieser Endungen wird NICHT angefasst.
  foreach ($ext in $openWithTypes) {
    New-Item -Path "$classes\$ext\OpenWithProgids" -Force | Out-Null
    New-ItemProperty -Path "$classes\$ext\OpenWithProgids" -Name $progId -Value ([byte[]]@()) -PropertyType None -Force | Out-Null
  }
  # Anwendung selbst (Name im Dialog, unterstuetzte Typen)
  $app = "$classes\Applications\$exeName"
  New-Item -Path "$app\shell\open\command" -Force | Out-Null
  New-Item -Path "$app\SupportedTypes" -Force | Out-Null
  New-Item -Path "$app\DefaultIcon" -Force | Out-Null
  New-ItemProperty -Path $app -Name FriendlyAppName -Value $appName -PropertyType String -Force | Out-Null
  New-ItemProperty -Path $app -Name ApplicationCompany -Value 'INTSODE' -PropertyType String -Force | Out-Null
  Set-Item -Path "$app\shell\open\command" -Value $open
  Set-Item -Path "$app\DefaultIcon" -Value "$exe,0"
  foreach ($ext in @($ownExt) + $openWithTypes) {
    New-ItemProperty -Path "$app\SupportedTypes" -Name $ext -Value '' -PropertyType String -Force | Out-Null
  }
  # Explorer ueber geaenderte Zuordnungen informieren.
  if (-not ('AreoleNative.ShellNotify' -as [type])) {
    Add-Type -Namespace AreoleNative -Name ShellNotify -MemberDefinition '[DllImport("shell32.dll")] public static extern void SHChangeNotify(int e, uint f, System.IntPtr a, System.IntPtr b);'
  }
  [AreoleNative.ShellNotify]::SHChangeNotify(0x08000000, 0, [IntPtr]::Zero, [IntPtr]::Zero)
}

Step "Fertig: $appName $version"
Write-Host "    Programm:   $exe"
Write-Host "    Startmenue: $shortcut"
if ($viaInstaller) { Write-Host "    Entfernen:  Apps & Features -> $appName" }
else { Write-Host "    Entfernen:  Apps & Features -> $appName  (oder $InstallDir\uninstall_windows.ps1)" }
