<#
  Kennungen des .mmap-Formats (vom Format vorgegeben, nicht änderbar) und
  des Referenzprogramms für die Prüf-Tools unter tool/: XML-Namensräume,
  URN-Präfix, COM-ProgID, Prozessname, Interop-Assembly und Bibliothekspfad.

  Hersteller- und Produktname werden nur hier aus neutralen Teilen
  zusammengesetzt (Gegenstück zu lib/format/mmap/format_ids.dart). Die
  Skripte laden die Datei per Dot-Sourcing:

    . (Join-Path $PSScriptRoot 'lib\ref_ids.ps1')
#>

$RefVendor  = 'Mind' + 'jet'
$RefProduct = 'Mind' + 'Manager'

# Format
$RefUrn        = 'urn:' + $RefVendor.ToLowerInvariant() + ':'
$RefSchemaBase = 'http://schemas.' + $RefVendor.ToLowerInvariant() + '.com/' + $RefProduct + '/'
$RefNsAp       = $RefSchemaBase + 'Application/2003'
$RefNsCor      = $RefSchemaBase + 'Core/2003'

# Referenzprogramm (Version 17)
$RefProgId  = $RefProduct + '.Application'
$RefProcess = $RefProduct
$RefInterop = $RefVendor + '.' + $RefProduct + '.Interop'
$RefLibrary = if ($env:LOCALAPPDATA) { Join-Path $env:LOCALAPPDATA "$RefVendor\$RefProduct\17\Library" }

# Laufende Prozesse des Referenzprogramms (nie anfassen, wenn der Nutzer
# damit arbeitet).
function Get-RefProcess {
  @(Get-Process "$RefProcess*" -ErrorAction SilentlyContinue)
}

# Setzt die Kennungen in C#-Quelltext für Add-Type ein
# ({{REF_INTEROP}}, {{REF_NS_AP}}, {{REF_URN}}).
function Expand-RefIds([string]$Text) {
  $Text.Replace('{{REF_INTEROP}}', $RefInterop).Replace('{{REF_NS_AP}}', $RefNsAp).Replace('{{REF_URN}}', $RefUrn)
}
