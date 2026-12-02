; Areole Mindmap - Installer für Windows (pro Benutzer, ohne Administratorrechte).
; Inno Setup 6.7 portabel unter P:\programs\innosetup (siehe CLAUDE.md §6).
;
; Bauen (normal über tool\build_installer.ps1):
;   ISCC.exe /DAppVersion=1.0.0 /DVcDir="<...\Microsoft.VC143.CRT>" tool\installer\areole.iss
; Weitere Schalter:
;   /DReleaseDir=<Ordner>  Release-Build (Standard build\windows\x64\runner\Release)
;   /DOutputDir=<Ordner>   Ausgabe (Standard build\installer)
;   /DTestRoot=<Ordner>    Testfassung: eigene AppId, eigener Mutex, Registry unter
;                          HKCU\Software\AreoleInstallerTestInno, Startmenü/Desktop/
;                          Nutzerdaten unter <Ordner>. Fasst die echte Installation nie an.
;
; Gleiche Pfade und Registry wie tool\install_windows.ps1, damit eine Skript-
; Installation nahtlos übernommen wird (alter Eintrag unter "Apps & Features"
; wird entfernt, Einstellungen und Sicherungen bleiben).

#ifndef AppVersion
  #error AppVersion fehlt (/DAppVersion=1.2.3). Bitte über tool\build_installer.ps1 bauen.
#endif
#ifndef VcDir
  #error VcDir fehlt: Ordner mit msvcp140.dll, vcruntime140.dll, vcruntime140_1.dll (/DVcDir=...). Bitte über tool\build_installer.ps1 bauen.
#endif
#ifndef ReleaseDir
  #define ReleaseDir AddBackslash(SourcePath) + "..\..\build\windows\x64\runner\Release"
#endif
#ifndef OutputDir
  #define OutputDir AddBackslash(SourcePath) + "..\..\build\installer"
#endif

#define AppName      "Areole Mindmap"
#define AppExe       "areole.exe"
#define AppUserModel "INTSODE.AreoleMindmap"
#define ProgId       "Areole.mmap"
; Eigenes Format .areole: Areole ist Standard-App (Dateisymbol = Symbol 1 in areole.exe)
#define OwnProgId    "Areole.areole"

#ifdef TestRoot
  ; --- Testfassung: alles umgelenkt, eigene Kennungen
  #define AppGuid      "2A558363-1C11-4102-81A6-535A822925BB"
  #define DisplayName  AppName + " (Installer-Test)"
  #define AppMutexName "Local\IntsodeAreoleMindmapInstallerTest"
  #define WindowClass  "AREOLE_MINDMAP_INSTALLER_TEST"
  #define RegBase      "Software\AreoleInstallerTestInno"
  #define DefaultDir   TestRoot + "\Programs\Areole"
  #define StartMenuDir TestRoot + "\Startmenue"
  #define DesktopDir   TestRoot + "\Desktop"
  #define UserDataDir  TestRoot + "\AppData\INTSODE\Areole Mindmap"
  #define OutputName   "Areole-Setup-" + AppVersion + "-test"
#else
  ; --- echte Fassung. AppGuid NIE ändern (Update-Erkennung, Uninstall-Schlüssel).
  #define AppGuid      "E87AA876-4913-48C1-B65E-DABDC5116CB4"
  #define DisplayName  AppName
  #define AppMutexName "Local\IntsodeAreoleMindmap"
  #define WindowClass  "AREOLE_MINDMAP_WINDOW"
  #define RegBase      "Software"
  #define DefaultDir   "{autopf}\Areole"
  #define StartMenuDir "{autoprograms}"
  #define DesktopDir   "{autodesktop}"
  #define UserDataDir  "{userappdata}\INTSODE\Areole Mindmap"
  #define OutputName   "Areole-Setup-" + AppVersion
#endif

[Setup]
AppId={{{#AppGuid}}
AppName={#DisplayName}
AppVersion={#AppVersion}
AppVerName={#DisplayName} {#AppVersion}
AppPublisher=INTSODE
AppPublisherURL=https://areole.intsode.com
AppSupportURL=https://areole.intsode.com
AppUpdatesURL=https://areole.intsode.com/#download
AppCopyright=Copyright (C) 2026 INTSODE, Göran Hegenberg
VersionInfoVersion={#AppVersion}
VersionInfoProductVersion={#AppVersion}
VersionInfoProductName={#AppName}
VersionInfoCompany=INTSODE
VersionInfoDescription={#AppName} Setup
VersionInfoCopyright=Copyright (C) 2026 INTSODE
; --- pro Benutzer, ohne Admin: {autopf} = %LOCALAPPDATA%\Programs
PrivilegesRequired=lowest
DefaultDirName={#DefaultDir}
DisableDirPage=yes
DisableProgramGroupPage=yes
UsePreviousAppDir=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.17763
; --- laufende Areole: erkennen und freundlich bitten, NIE hart beenden.
; Kein Restart Manager (der schickt WM_ENDSESSION, Areole soll aber nachfragen);
; die Prüfung über den Mutex steht im [Code]-Teil.
CloseApplications=no
RestartApplications=no
; --- Explorer über "Öffnen mit" informieren (Standard-App bleibt unberührt)
ChangesAssociations=yes
; --- Aussehen und Ausgabe
WizardStyle=modern
SetupIconFile=..\..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#AppExe}
UninstallDisplayName={#DisplayName}
OutputDir={#OutputDir}
OutputBaseFilename={#OutputName}
Compression=lzma2/ultra64
SolidCompression=yes
LZMAUseSeparateProcess=yes
ShowLanguageDialog=no
; --- Signieren, erst mit Zertifikat (CLAUDE.md §6): in ISCC /Sareole="signtool sign ... $f"
; SignTool=areole $f
; SignedUninstaller=yes

[Languages]
Name: "de"; MessagesFile: "compiler:Languages\German.isl"

[CustomMessages]
de.AskCloseAreole=Areole Mindmap ist geöffnet und muss dafür geschlossen werden.%n%nSoll Areole jetzt geschlossen werden? Bei ungespeicherten Änderungen fragt Areole vorher nach, ob gespeichert werden soll.%n%n"Nein" bricht ab. Sie können Areole auch selbst schließen und es danach erneut versuchen.
de.AreoleStillOpen=Areole Mindmap ist noch geöffnet (eventuell wartet die Frage "Änderungen speichern?"). Bitte Areole schließen und es danach erneut versuchen.
de.AskRemoveUserData=Sollen auch die Einstellungen und Sicherungen von Areole gelöscht werden?%n%n%1%n%nIhre Map-Dateien bleiben in jedem Fall erhalten.
de.FileTypeName=Mindmap (.mmap)
de.OwnTypeName=Areole-Mindmap (.areole)
de.ShortcutComment=Areole Mindmap - die offene Mindmap-App

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[InstallDelete]
; Reste der Skript-Installation und alte Flutter-Assets (wie robocopy /MIR)
Type: files;          Name: "{app}\uninstall_windows.ps1"
Type: filesandordirs; Name: "{app}\data"

[UninstallDelete]
; Nach einer Übernahme gehört der Programmordner nicht dem Installer (er stammt
; vom Skript) und bliebe sonst leer zurück.
Type: dirifempty; Name: "{app}"

[Files]
; Bei Signatur zusätzlich Flag "signonce" (signiert areole.exe und DLLs vor dem Packen).
Source: "{#ReleaseDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
; VC++-Laufzeit app-lokal (Flutter-Doku; vc_redist bräuchte Admin). Herkunft: CLAUDE.md §6.
Source: "{#VcDir}\msvcp140.dll";       DestDir: "{app}"; Flags: ignoreversion
Source: "{#VcDir}\vcruntime140.dll";   DestDir: "{app}"; Flags: ignoreversion
Source: "{#VcDir}\vcruntime140_1.dll"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{#StartMenuDir}\{#AppName}"; Filename: "{app}\{#AppExe}"; WorkingDir: "{app}"; \
  Comment: "{cm:ShortcutComment}"; AppUserModelID: "{#AppUserModel}"
Name: "{#DesktopDir}\{#AppName}"; Filename: "{app}\{#AppExe}"; WorkingDir: "{app}"; \
  Comment: "{cm:ShortcutComment}"; AppUserModelID: "{#AppUserModel}"; Tasks: desktopicon

[Registry]
; HKA = HKCU bei PrivilegesRequired=lowest. Gleiche Schlüssel wie install_windows.ps1.
; --- Übernahme: alter "Apps & Features"-Eintrag der Skript-Installation
Root: HKA; Subkey: "{#RegBase}\Microsoft\Windows\CurrentVersion\Uninstall\Areole"; Flags: deletekey dontcreatekey
; --- ProgID
Root: HKA; Subkey: "{#RegBase}\Classes\{#ProgId}"; ValueType: string; ValueName: ""; ValueData: "Mindmap (Areole)"; Flags: uninsdeletekey
Root: HKA; Subkey: "{#RegBase}\Classes\{#ProgId}"; ValueType: string; ValueName: "FriendlyTypeName"; ValueData: "{cm:FileTypeName}"
Root: HKA; Subkey: "{#RegBase}\Classes\{#ProgId}\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: "{app}\{#AppExe},0"
Root: HKA; Subkey: "{#RegBase}\Classes\{#ProgId}\shell\open"; ValueType: string; ValueName: "FriendlyAppName"; ValueData: "{#AppName}"
Root: HKA; Subkey: "{#RegBase}\Classes\{#ProgId}\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\{#AppExe}"" ""%1"""
; --- eigenes Format .areole (gleiche Schlüssel wie install_windows.ps1)
Root: HKA; Subkey: "{#RegBase}\Classes\{#OwnProgId}"; ValueType: string; ValueName: ""; ValueData: "Areole-Mindmap"; Flags: uninsdeletekey
Root: HKA; Subkey: "{#RegBase}\Classes\{#OwnProgId}"; ValueType: string; ValueName: "FriendlyTypeName"; ValueData: "{cm:OwnTypeName}"
Root: HKA; Subkey: "{#RegBase}\Classes\{#OwnProgId}\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: "{app}\{#AppExe},1"
Root: HKA; Subkey: "{#RegBase}\Classes\{#OwnProgId}\shell\open"; ValueType: string; ValueName: "FriendlyAppName"; ValueData: "{#AppName}"
Root: HKA; Subkey: "{#RegBase}\Classes\{#OwnProgId}\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\{#AppExe}"" ""%1"""
Root: HKA; Subkey: "{#RegBase}\Classes\.areole"; ValueType: string; ValueName: ""; ValueData: "{#OwnProgId}"; Flags: uninsdeletevalue uninsdeletekeyifempty
Root: HKA; Subkey: "{#RegBase}\Classes\.areole"; ValueType: string; ValueName: "Content Type"; ValueData: "application/vnd.intsode.areole+zip"; Flags: uninsdeletevalue
Root: HKA; Subkey: "{#RegBase}\Classes\.areole"; ValueType: string; ValueName: "PerceivedType"; ValueData: "document"; Flags: uninsdeletevalue
Root: HKA; Subkey: "{#RegBase}\Classes\.areole\OpenWithProgids"; ValueType: string; ValueName: "{#OwnProgId}"; ValueData: ""; Flags: uninsdeletevalue uninsdeletekeyifempty
; --- nur in die "Öffnen mit"-Liste; (Standard) dieser Endungen wird NICHT angefasst
; (gleiche Liste wie install_windows.ps1 und AndroidManifest.xml)
Root: HKA; Subkey: "{#RegBase}\Classes\.mmap\OpenWithProgids"; ValueType: string; ValueName: "{#ProgId}"; ValueData: ""; Flags: uninsdeletevalue
Root: HKA; Subkey: "{#RegBase}\Classes\.mmat\OpenWithProgids"; ValueType: string; ValueName: "{#ProgId}"; ValueData: ""; Flags: uninsdeletevalue
Root: HKA; Subkey: "{#RegBase}\Classes\.opml\OpenWithProgids"; ValueType: string; ValueName: "{#ProgId}"; ValueData: ""; Flags: uninsdeletevalue
Root: HKA; Subkey: "{#RegBase}\Classes\.md\OpenWithProgids"; ValueType: string; ValueName: "{#ProgId}"; ValueData: ""; Flags: uninsdeletevalue
Root: HKA; Subkey: "{#RegBase}\Classes\.xmind\OpenWithProgids"; ValueType: string; ValueName: "{#ProgId}"; ValueData: ""; Flags: uninsdeletevalue
Root: HKA; Subkey: "{#RegBase}\Classes\.mm\OpenWithProgids"; ValueType: string; ValueName: "{#ProgId}"; ValueData: ""; Flags: uninsdeletevalue
Root: HKA; Subkey: "{#RegBase}\Classes\.smmx\OpenWithProgids"; ValueType: string; ValueName: "{#ProgId}"; ValueData: ""; Flags: uninsdeletevalue
Root: HKA; Subkey: "{#RegBase}\Classes\.canvas\OpenWithProgids"; ValueType: string; ValueName: "{#ProgId}"; ValueData: ""; Flags: uninsdeletevalue
Root: HKA; Subkey: "{#RegBase}\Classes\.mmd\OpenWithProgids"; ValueType: string; ValueName: "{#ProgId}"; ValueData: ""; Flags: uninsdeletevalue
Root: HKA; Subkey: "{#RegBase}\Classes\.puml\OpenWithProgids"; ValueType: string; ValueName: "{#ProgId}"; ValueData: ""; Flags: uninsdeletevalue
; --- Anwendung selbst (Name im Dialog, unterstützte Typen)
Root: HKA; Subkey: "{#RegBase}\Classes\Applications\{#AppExe}"; ValueType: string; ValueName: "FriendlyAppName"; ValueData: "{#AppName}"; Flags: uninsdeletekey
Root: HKA; Subkey: "{#RegBase}\Classes\Applications\{#AppExe}"; ValueType: string; ValueName: "ApplicationCompany"; ValueData: "INTSODE"
Root: HKA; Subkey: "{#RegBase}\Classes\Applications\{#AppExe}\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: "{app}\{#AppExe},0"
Root: HKA; Subkey: "{#RegBase}\Classes\Applications\{#AppExe}\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\{#AppExe}"" ""%1"""
Root: HKA; Subkey: "{#RegBase}\Classes\Applications\{#AppExe}\SupportedTypes"; ValueType: string; ValueName: ".areole"; ValueData: ""
Root: HKA; Subkey: "{#RegBase}\Classes\Applications\{#AppExe}\SupportedTypes"; ValueType: string; ValueName: ".mmap"; ValueData: ""
Root: HKA; Subkey: "{#RegBase}\Classes\Applications\{#AppExe}\SupportedTypes"; ValueType: string; ValueName: ".mmat"; ValueData: ""
Root: HKA; Subkey: "{#RegBase}\Classes\Applications\{#AppExe}\SupportedTypes"; ValueType: string; ValueName: ".opml"; ValueData: ""
Root: HKA; Subkey: "{#RegBase}\Classes\Applications\{#AppExe}\SupportedTypes"; ValueType: string; ValueName: ".md"; ValueData: ""
Root: HKA; Subkey: "{#RegBase}\Classes\Applications\{#AppExe}\SupportedTypes"; ValueType: string; ValueName: ".xmind"; ValueData: ""
Root: HKA; Subkey: "{#RegBase}\Classes\Applications\{#AppExe}\SupportedTypes"; ValueType: string; ValueName: ".mm"; ValueData: ""
Root: HKA; Subkey: "{#RegBase}\Classes\Applications\{#AppExe}\SupportedTypes"; ValueType: string; ValueName: ".smmx"; ValueData: ""
Root: HKA; Subkey: "{#RegBase}\Classes\Applications\{#AppExe}\SupportedTypes"; ValueType: string; ValueName: ".canvas"; ValueData: ""
Root: HKA; Subkey: "{#RegBase}\Classes\Applications\{#AppExe}\SupportedTypes"; ValueType: string; ValueName: ".mmd"; ValueData: ""
Root: HKA; Subkey: "{#RegBase}\Classes\Applications\{#AppExe}\SupportedTypes"; ValueType: string; ValueName: ".puml"; ValueData: ""
; --- gemerkte Fensterposition beim Deinstallieren entfernen
Root: HKA; Subkey: "{#RegBase}\INTSODE\Areole"; Flags: uninsdeletekey dontcreatekey
Root: HKA; Subkey: "{#RegBase}\INTSODE"; Flags: uninsdeletekeyifempty dontcreatekey

[Run]
Filename: "{app}\{#AppExe}"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent

[Code]
const
  WM_CLOSE = $0010;

function AreoleRunning(): Boolean;
begin
  Result := CheckForMutexes('{#AppMutexName}');
end;

{ Läuft Areole, wird freundlich gefragt. Nur mit "Ja" bekommt Areole WM_CLOSE
  (das löst die eigene Frage "Speichern?" aus), danach bis 60 s warten.
  Nie hart beenden. Ohne Rückfrage (/SUPPRESSMSGBOXES) gilt "Nein".
  Ergebnis True = Areole läuft nicht (mehr). }
function CloseAreoleNicely(): Boolean;
var
  Wnd: HWND;
  I: Integer;
begin
  Result := not AreoleRunning();
  if Result then Exit;
  if SuppressibleMsgBox(CustomMessage('AskCloseAreole'), mbConfirmation, MB_YESNO, IDNO) <> IDYES then Exit;
  Wnd := FindWindowByClassName('{#WindowClass}');
  if Wnd <> 0 then PostMessage(Wnd, WM_CLOSE, 0, 0);
  for I := 1 to 120 do
  begin
    if not AreoleRunning() then Break;
    Sleep(500);
  end;
  Result := not AreoleRunning();
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  Result := '';
  if not CloseAreoleNicely() then
    Result := CustomMessage('AreoleStillOpen');
end;

function InitializeUninstall(): Boolean;
begin
  Result := CloseAreoleNicely();
  if not Result then
    SuppressibleMsgBox(CustomMessage('AreoleStillOpen'), mbError, MB_OK, IDOK);
end;

{ Einstellungen und Sicherungen nur auf ausdrückliche Nachfrage löschen (Standard: Nein). }
procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  Dir: String;
begin
  if CurUninstallStep = usPostUninstall then
  begin
    Dir := ExpandConstant('{#UserDataDir}');
    if DirExists(Dir) and
       (SuppressibleMsgBox(FmtMessage(CustomMessage('AskRemoveUserData'), [Dir]),
                           mbConfirmation, MB_YESNO or MB_DEFBUTTON2, IDNO) = IDYES) then
      DelTree(Dir, True, True, True);
  end;
end;
