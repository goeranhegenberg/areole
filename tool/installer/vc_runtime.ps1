<#
.SYNOPSIS
  Hilfen fuer die VC++-Laufzeit neben areole.exe (Installer und ZIP).

.DESCRIPTION
  areole.exe und die Plugin-DLLs importieren msvcp140.dll, vcruntime140.dll und
  vcruntime140_1.dll. Ohne installiertes VC++-Redistributable startet Areole
  sonst nicht. Die drei DLLs kommen app-lokal mit (Flutter-Doku; vc_redist.exe
  braeuchte Admin). Quelle ist der Redist-Ordner der Visual-Studio-Installation,
  mit der auch flutter build windows baut:
    <VS>\VC\Redist\MSVC\<version>\x64\Microsoft.VC143.CRT\
  Die DLLs liegen nicht im Git, sie werden bei jedem Bau frisch kopiert (neueste
  Version = aktuelle Sicherheitsupdates).

  Per Punkt-Aufruf einbinden:  . (Join-Path $PSScriptRoot 'installer\vc_runtime.ps1')
#>

$script:VcRuntimeDlls = 'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll'

# Ordner mit den drei DLLs: $env:AREOLE_VC_DIR oder der neueste VS-Redist-Ordner.
function Find-VcRuntimeDir {
  $candidates = @()
  if ($env:AREOLE_VC_DIR) { $candidates += Get-Item -LiteralPath $env:AREOLE_VC_DIR -ErrorAction SilentlyContinue }
  foreach ($root in @($env:ProgramFiles, ${env:ProgramFiles(x86)}) | Where-Object { $_ }) {
    $candidates += Get-ChildItem -Path (Join-Path $root 'Microsoft Visual Studio\*\*\VC\Redist\MSVC\*\x64\Microsoft.VC14*.CRT') -Directory -ErrorAction SilentlyContinue |
      Where-Object { $_.Parent.Parent.Name -match '^\d+\.\d+\.\d+$' } |
      Sort-Object { [version]$_.Parent.Parent.Name } -Descending
  }
  foreach ($dir in $candidates) {
    if (-not ($script:VcRuntimeDlls | Where-Object { -not (Test-Path (Join-Path $dir.FullName $_)) })) { return $dir.FullName }
  }
  throw ("VC++-Laufzeit nicht gefunden ($($script:VcRuntimeDlls -join ', ')). Erwartet unter " +
    "'C:\Program Files\Microsoft Visual Studio\<Jahr>\<Edition>\VC\Redist\MSVC\<version>\x64\Microsoft.VC143.CRT'. " +
    "Visual Studio mit 'Desktopentwicklung mit C++' ist fuer flutter build windows ohnehin noetig; " +
    "sonst den Ordner mit den drei DLLs in `$env:AREOLE_VC_DIR angeben.")
}

# Kopiert die drei DLLs neben areole.exe in $dest.
function Copy-VcRuntime([string]$vcDir, [string]$dest) {
  foreach ($dll in $script:VcRuntimeDlls) { Copy-Item -LiteralPath (Join-Path $vcDir $dll) -Destination $dest -Force }
}

# Abhaengigkeitsanalyse per dumpbin /dependents: jede importierte DLL muss neben
# areole.exe liegen oder zu Windows gehoeren. VC++-Laufzeit-DLLs zaehlen NICHT als
# Windows-Bestandteil, auch wenn sie auf diesem PC in System32 liegen (frisches
# Windows hat sie nicht). Gibt die Liste der Probleme zurueck (leer = alles da).
function Test-AreoleDependencies([string]$appDir, [string[]]$extraDirs = @()) {
  $dumpbin = @($env:ProgramFiles, ${env:ProgramFiles(x86)}) | Where-Object { $_ } | ForEach-Object {
    Get-ChildItem -Path (Join-Path $_ 'Microsoft Visual Studio\*\*\VC\Tools\MSVC\*\bin\Hostx64\x64\dumpbin.exe') -ErrorAction SilentlyContinue
  } | Sort-Object { [version]$_.Directory.Parent.Parent.Parent.Name } -Descending | Select-Object -First 1
  if (-not $dumpbin) { Write-Warning 'dumpbin.exe nicht gefunden - Abhaengigkeiten nicht geprueft.'; return @() }
  # dartjni.dll (FFI-Plugin "jni", nur fuer Android gebraucht) importiert jvm.dll.
  # areole.exe und die anderen DLLs laden sie unter Windows nie.
  $ignore = @{ 'dartjni.dll' = @('jvm.dll') }
  $local = @(Get-ChildItem -LiteralPath $appDir -File | ForEach-Object { $_.Name.ToLower() })
  foreach ($d in $extraDirs) { $local += Get-ChildItem -LiteralPath $d -File | ForEach-Object { $_.Name.ToLower() } }
  $sys = Join-Path $env:WINDIR 'System32'
  $problems = @()
  foreach ($pe in Get-ChildItem -LiteralPath $appDir -File | Where-Object { $_.Extension -in '.exe', '.dll' }) {
    $deps = & $dumpbin.FullName /nologo /dependents $pe.FullName | Where-Object { $_ -match '^\s+(\S+\.dll)\s*$' } | ForEach-Object { $Matches[1].ToLower() }
    foreach ($dep in $deps) {
      if ($local -contains $dep) { continue }
      if ($ignore[$pe.Name.ToLower()] -contains $dep) { continue }
      if ($dep -like 'api-ms-win-*' -or $dep -like 'ext-ms-*') { continue }
      $vcRuntime = $dep -match '^(msvcp140.*|vcruntime140.*|concrt140|vccorlib140|vcomp140)\.dll$'
      if (-not $vcRuntime -and (Test-Path (Join-Path $sys $dep))) { continue }
      $problems += "$($pe.Name) -> $dep"
    }
  }
  return $problems
}
