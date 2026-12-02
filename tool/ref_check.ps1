<#
.SYNOPSIS
  Echte Abnahme der Areole-Datei-Schicht mit Referenz 17 - unsichtbar per COM.

.DESCRIPTION
  1. Erzeugt per `flutter test test/format/ref_check_export_test.dart`
     in einem Temp-Ordner: alle 50 Packlisten nach Round-Trip, eine bearbeitete
     Packliste, eine neue Map mit allen Feldern, eine Map ohne Vorlage und
     expected.json (was das Referenzprogramm lesen muss).
  2. Validiert jedes Document.xml gegen die mitgelieferten XSDs (.NET) und
     vergleicht mit der Validierung des Originals (Areole darf keine neuen
     Fehler einführen).
  3. Öffnet jede Datei unsichtbar in Referenz 17 (COM, Visible = $false),
     liest Themen, Texte, Icons, Fortschritt, Tags, Notizen, Links, Bilder,
     Anhänge, Callouts, freie Themen, Beziehungen und Umrandungen aus und
     vergleicht mit expected.json. Danach wird die Instanz des Referenzprogramms beendet.

  Läuft das Referenzprogramm bereits (der Nutzer arbeitet damit), wird Schritt 3
  übersprungen - dessen Instanz wird nie benutzt.

.PARAMETER OutDir
  Arbeitsordner (Standard: neuer Ordner unter %TEMP%).
.PARAMETER SkipGenerate
  Dateien nicht neu erzeugen (OutDir muss sie schon enthalten).
.PARAMETER SkipRef
  Nur erzeugen und XSD-validieren, Referenzprogramm nicht starten.
.PARAMETER Trace
  Zeitstempel je COM-Schritt ausgeben (Fehlersuche).
.PARAMETER Flutter
  Pfad zu flutter.bat.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tool\ref_check.ps1
#>
param(
  [string]$OutDir,
  [switch]$SkipGenerate,
  [switch]$SkipRef,
  [switch]$Trace,
  [string]$Flutter = 'P:\programs\flutter\bin\flutter.bat'
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib\ref_ids.ps1')
$repo = Split-Path -Parent $PSScriptRoot
if (-not $OutDir) {
  $OutDir = Join-Path ([IO.Path]::GetTempPath()) ('areole_ref_check_' + (Get-Date -Format 'yyyyMMdd_HHmmss'))
}
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$failures = New-Object System.Collections.Generic.List[string]
$clock = [Diagnostics.Stopwatch]::StartNew()
function Step([string]$msg) { if ($Trace) { Write-Host ("    [{0,6:N1} s] {1}" -f $clock.Elapsed.TotalSeconds, $msg) } }
function Fail([string]$msg) { $failures.Add($msg); Write-Host "  FEHLER: $msg" -ForegroundColor Red }

# ---------------------------------------------------------------------------
# 1. Dateien erzeugen
# ---------------------------------------------------------------------------
if (-not $SkipGenerate) {
  Write-Host "1) Erzeuge Prüfdateien in $OutDir"
  $env:AREOLE_REF_CHECK_DIR = $OutDir
  Push-Location $repo
  try {
    & $Flutter test test/format/ref_check_export_test.dart | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "flutter test ist fehlgeschlagen (Exit $LASTEXITCODE)." }
  } finally {
    Pop-Location
    Remove-Item Env:\AREOLE_REF_CHECK_DIR -ErrorAction SilentlyContinue
  }
}
$expectedPath = Join-Path $OutDir 'expected.json'
if (-not (Test-Path $expectedPath)) { throw "expected.json fehlt in $OutDir - ohne -SkipGenerate starten." }
$expected = Get-Content -Raw -Encoding UTF8 $expectedPath | ConvertFrom-Json
# Bearbeitete und neue Maps zuerst, danach die Round-Trip-Packlisten.
$expected = @($expected | Where-Object { $_.file -notlike 'rt_*' }) + @($expected | Where-Object { $_.file -like 'rt_*' })

# ---------------------------------------------------------------------------
# 2. XSD-Validierung
# ---------------------------------------------------------------------------
Add-Type -AssemblyName System.IO.Compression
function Get-XsdErrors([string]$mmapPath) {
  # Aus dem Speicher lesen: kein offener Datei-Handle, der das Referenzprogramm später
  # beim Öffnen blockiert (es wartet dann unsichtbar auf einen Dialog).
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
    $settings.ValidationFlags = [Xml.Schema.XmlSchemaValidationFlags]::ReportValidationWarnings
    $errors = New-Object System.Collections.Generic.List[string]
    $settings.add_ValidationEventHandler({ param($s, $a) if ($a.Severity -eq 'Error') { $errors.Add("Zeile $($a.Exception.LineNumber): $($a.Message)") } })
    $doc = $zip.Entries | Where-Object { $_.FullName -eq 'Document.xml' }
    $reader = [Xml.XmlReader]::Create($doc.Open(), $settings)
    try { while ($reader.Read()) { } } finally { $reader.Close() }
    return , $errors
  } finally { $zip.Dispose() }
}

Write-Host '2) XSD-Validierung'
$fixtureDir = Join-Path $repo 'test\fixtures\packlisten'
foreach ($e in $expected) {
  $file = Join-Path $OutDir $e.file
  $errs = Get-XsdErrors $file
  $origErrs = @()
  if ($e.file -like 'rt_*') {
    $orig = Join-Path $fixtureDir ($e.file.Substring(3))
    $origErrs = Get-XsdErrors $orig
  } elseif ($e.file -eq 'edited_packliste.mmap') {
    $origErrs = Get-XsdErrors (Join-Path $fixtureDir '2026_Winter_Silvester_Tschechien.mmap')
  }
  $new = @($errs | Where-Object { $origErrs -notcontains $_ })
  if ($new.Count -gt 0) {
    Fail "$($e.file): $($new.Count) neue XSD-Fehler, z. B. $($new[0])"
  } else {
    Write-Host ("  ok  {0} ({1} XSD-Meldungen, alle schon im Original)" -f $e.file, $errs.Count)
  }
}

# ---------------------------------------------------------------------------
# 3. Referenz 17 per COM (unsichtbar)
# ---------------------------------------------------------------------------
Write-Host '3) Referenz 17 (COM, unsichtbar)'
$running = Get-RefProcess
if ($SkipRef) {
  Write-Host '  übersprungen (-SkipRef)'
  $comSkipped = $true
} elseif ($running.Count -gt 0) {
  Write-Warning 'Das Referenzprogramm ist bereits geöffnet - COM-Abnahme übersprungen, um die Instanz des Nutzers nicht anzufassen.'
  $comSkipped = $true
} else {
  $comSkipped = $false
  # Durchlauf und Vergleich kompiliert in C#: PowerShell-Schleifen und
  # einzelne COM-Aufrufe aus PowerShell sind viel zu langsam (Minuten je Map).
  $interop = [Reflection.Assembly]::LoadWithPartialName($RefInterop)
  if (-not $interop) { throw "$RefInterop nicht gefunden - ist das Referenzprogramm (17) installiert?" }
  Add-Type -ReferencedAssemblies $interop.Location, 'System.Xml' -TypeDefinition (Expand-RefIds @'
using System;
using System.Collections.Generic;
using System.Text.RegularExpressions;
using System.Xml;
using {{REF_INTEROP}};

public static class RefCheck {
  const string Ap = "{{REF_NS_AP}}";
  const string Xsi = "http://www.w3.org/2001/XMLSchema-instance";

  // Vergleichszeile wie topicSignature() im Dart-Export.
  static string Sig(string text, IEnumerable<string> icons, int complete, IEnumerable<string> labels,
      string notes, string link, bool image, int attachments, int subtopics, int callouts) {
    return string.Join("\t", new string[] {
      text, string.Join(",", icons), complete.ToString(), string.Join(",", labels),
      Regex.Replace(notes ?? "", @"\s+", ""), link ?? "", image ? "1" : "0",
      attachments.ToString(), subtopics.ToString(), callouts.ToString() });
  }

  // --- Serialisiertes Modell der Referenz (Document.Xml, ein COM-Aufruf) ---
  public static List<string> FromXml(string xml) {
    var doc = new XmlDocument();
    doc.LoadXml(xml);
    var ns = new XmlNamespaceManager(doc.NameTable);
    ns.AddNamespace("ap", Ap);
    var list = new List<string>();
    var root = (XmlElement)doc.SelectSingleNode("/*/ap:OneTopic/ap:Topic", ns);
    VisitXml(root, true, ns, list);
    foreach (XmlElement f in root.SelectNodes("ap:FloatingTopics/ap:Topic", ns)) VisitXml(f, false, ns, list);
    return list;
  }

  static void VisitXml(XmlElement t, bool isRoot, XmlNamespaceManager ns, List<string> list) {
    var text = t.SelectSingleNode("ap:Text", ns) as XmlElement;
    var icons = new List<string>();
    foreach (XmlElement i in t.SelectNodes("ap:IconsGroup/ap:Icons/ap:Icon", ns))
      if (i.GetAttribute("type", Xsi).EndsWith("StockIcon")) icons.Add(i.GetAttribute("IconType").Replace("{{REF_URN}}", ""));
    var task = t.SelectSingleNode("ap:Task", ns) as XmlElement;
    int complete = -1;
    if (task != null && task.HasAttribute("TaskPercentage")) complete = int.Parse(task.GetAttribute("TaskPercentage"));
    var labels = new List<string>();
    foreach (XmlElement l in t.SelectNodes("ap:TextLabels/ap:TextLabel", ns)) labels.Add(l.GetAttribute("TextLabelName"));
    var notes = t.SelectSingleNode("ap:NotesGroup/ap:NotesXhtmlData", ns);
    var link = t.SelectSingleNode("ap:Hyperlink", ns) as XmlElement;
    var subs = t.SelectNodes("ap:SubTopics/ap:Topic", ns);
    var calls = isRoot ? null : t.SelectNodes("ap:FloatingTopics/ap:Topic", ns);
    list.Add(Sig(text == null ? "" : text.GetAttribute("PlainText"), icons, complete, labels,
      notes == null ? "" : notes.InnerText, link == null ? "" : link.GetAttribute("Url"),
      t.SelectSingleNode("ap:OneImage/ap:Image", ns) != null,
      t.SelectNodes("ap:AttachmentGroup/ap:AttachmentData", ns).Count,
      subs.Count, calls == null ? 0 : calls.Count));
    foreach (XmlElement c in subs) VisitXml(c, false, ns, list);
    if (calls != null) foreach (XmlElement c in calls) VisitXml(c, false, ns, list);
  }

  // --- Objektmodell Thema für Thema (langsam, nur für kleine Maps) ---
  // Parameter als object: PowerShell kann __ComObject nicht direkt in den
  // Interop-Typ umwandeln, der Cast in C# (QueryInterface) klappt.
  // Unfiltered*: Filter sollen nichts verstecken; Topic.CalloutTopics wirft
  // in Referenz 17 "Feature not implemented".
  public static List<string> FromObjectModel(object o) {
    var doc = (Document)o;
    var list = new List<string>();
    VisitOm(doc.CentralTopic, list);
    foreach (Topic f in doc.UnfilteredFloatingTopics) VisitOm(f, list);
    return list;
  }

  static void VisitOm(Topic t, List<string> list) {
    var icons = new List<string>();
    foreach (Icon i in t.Icons)
      if (i.Type == MmIconType.mmIconTypeStock) icons.Add(i.StockIcon.ToString().Replace("mmStockIcon", ""));
    var labels = new List<string>();
    foreach (TextLabel l in t.TextLabels) labels.Add(l.Name);
    var subs = SubTopicsOf(t);
    var calls = CalloutsOf(t);
    list.Add(Sig(t.Text, icons, Convert.ToInt32(t.Task.Complete), labels, t.Notes.Text,
      t.HasHyperlink ? t.Hyperlink.Address : "", t.HasImage, t.Attachments.Count, subs.Count, calls.Count));
    foreach (Topic c in subs) VisitOm(c, list);
    foreach (Topic c in calls) VisitOm(c, list);
  }

  // Manche Sammlungen wirft Referenz 17 je nach Thema mit
  // "Feature not implemented" (z. B. Callouts am Zentralthema).
  static List<Topic> SubTopicsOf(Topic t) {
    var r = new List<Topic>();
    Topics src;
    try { src = t.UnfilteredSubTopics; } catch (NotImplementedException) { src = t.SubTopics; }
    foreach (Topic c in src) r.Add(c);
    return r;
  }

  static List<Topic> CalloutsOf(Topic t) {
    var r = new List<Topic>();
    if (t.IsCentralTopic) return r;
    try { foreach (Topic c in t.UnfilteredCalloutTopics) r.Add(c); }
    catch (NotImplementedException) { }
    return r;
  }

  // Erste Abweichungen zwischen gelesenen und erwarteten Zeilen.
  public static List<string> Diff(List<string> got, object[] expected, string source) {
    var problems = new List<string>();
    if (got.Count != expected.Length)
      problems.Add(source + ": " + got.Count + " Themen, erwartet " + expected.Length);
    int n = Math.Min(got.Count, expected.Length);
    for (int i = 0; i < n && problems.Count < 5; i++) {
      string e = Convert.ToString(expected[i]);
      if (got[i] != e) problems.Add(source + " Thema " + i + ": '" + got[i].Replace("\t", " | ") + "' statt '" + e.Replace("\t", " | ") + "'");
    }
    return problems;
  }
}
'@)

  $app = New-Object -ComObject $RefProgId
  $refPids = @(Get-RefProcess | ForEach-Object Id)
  try {
    $app.Visible = $false
    Write-Host "  Referenz $($app.Version), Fenster sichtbar: $($app.Visible)"
    foreach ($e in $expected) {
      $path = Join-Path $OutDir $e.file
      $doc = $null
      try {
        $started = Get-Date
        Step "öffne $($e.file)"
        # [string]: Join-Path liefert ein PSObject - das ginge per COM als
        # IDispatch an das Referenzprogramm, das dann endlos zurückfragt (hängt).
        $doc = $app.AllDocuments.Open([string]$path, '', $false)
        Step 'Document.Xml'
        $xmlText = $doc.Xml
        Step 'vergleiche'
        $expectedSig = [object[]]@($e.sig)
        $problems = [RefCheck]::Diff([RefCheck]::FromXml($xmlText), $expectedSig, 'Document.Xml')
        Step 'Range'
        $topicCount = $doc.Range(2, $true).Count
        $rels = $doc.Range(4, $true).Count
        $bounds = $doc.Range(3, $true).Count
        if ($rels -ne $e.relationships) { $problems.Add("Beziehungen: $rels statt $($e.relationships)") }
        if ($bounds -ne $e.boundaries) { $problems.Add("Umrandungen: $bounds statt $($e.boundaries)") }
        # Range zählt auch Beschriftungen von Beziehungen als Themen.
        if ($topicCount -lt $expectedSig.Count) { $problems.Add("Objektmodell: nur $topicCount Themen statt $($expectedSig.Count)") }
        $mode = 'XML'
        if ($e.file -notlike 'rt_*') {
          # Bearbeitete/neue Maps zusätzlich Thema für Thema über das Objektmodell.
          Step 'Objektmodell'
          foreach ($p in [RefCheck]::Diff([RefCheck]::FromObjectModel($doc), $expectedSig, 'Objektmodell')) { $problems.Add($p) }
          $mode = 'XML + Objektmodell'
        }
        if ($doc.IsModified) { Write-Host "  Hinweis: $($e.file) gilt in der Referenz nach dem Öffnen als geändert" -ForegroundColor Yellow }
        if ($problems.Count -gt 0) {
          Fail "$($e.file): $($problems -join ' | ')"
        } else {
          Write-Host ("  ok  {0}: {1} Themen, {2} Beziehungen, {3} Umrandungen [{4}, {5:N1} s]" -f $e.file, $expectedSig.Count, $rels, $bounds, $mode, ((Get-Date) - $started).TotalSeconds)
        }
      } catch {
        Fail "$($e.file): Das Referenzprogramm konnte die Datei nicht öffnen/lesen: $($_.Exception.Message)"
      } finally {
        if ($null -ne $doc) {
          # Geänderte Dokumente erst speichern (Temp-Kopie), damit kein Dialog hängt.
          try { if ($doc.IsModified) { $doc.Save() } } catch { }
          try { $doc.Close() } catch { }
          [void][Runtime.InteropServices.Marshal]::ReleaseComObject($doc)
        }
      }
    }
  } finally {
    [void][Runtime.InteropServices.Marshal]::ReleaseComObject($app)
    [GC]::Collect(); [GC]::WaitForPendingFinalizers()
    # Nur die selbst gestartete Instanz beenden, falls sie hängen bleibt.
    for ($w = 0; $w -lt 20 -and @(Get-Process -Id $refPids -ErrorAction SilentlyContinue).Count -gt 0; $w++) { Start-Sleep -Milliseconds 500 }
    Get-Process -Id $refPids -ErrorAction SilentlyContinue | Stop-Process -Force
  }
}

# ---------------------------------------------------------------------------
Write-Host ''
if ($failures.Count -eq 0) {
  $suffix = if ($comSkipped) { ' (ohne Referenz-Teil)' } else { '' }
  Write-Host "Abnahme bestanden${suffix}: $($expected.Count) Dateien in $OutDir" -ForegroundColor Green
  exit 0
} else {
  Write-Host "Abnahme mit $($failures.Count) Fehler(n) - Dateien in $OutDir" -ForegroundColor Red
  exit 1
}
