; The installer of File Syncer for Windows, for Inno Setup 6.
; tool\package_windows.ps1 runs it and gives AppVersion and RuntimeDir.
;
; It installs for the current user only, and offers the folder that
; tool\install_windows.ps1 uses, so no administrator rights are needed and
; a copy installed by that script is updated in place. A first install
; asks where to put the app; a later one goes where the app already is.

#ifndef AppVersion
  #error AppVersion is not given: run tool\package_windows.ps1
#endif
#ifndef RuntimeDir
  #error RuntimeDir is not given: run tool\package_windows.ps1
#endif

#define AppName "File Syncer"
#define AppExe "screensync.exe"
; The name of the mutex the running app holds (app\windows\runner\main.cpp).
#define AppMutex "Local\dev.screensync.file-syncer"

[Setup]
; Never change this: it is how Windows knows a later version is the same
; program.
AppId={{6E0C3B5A-2F4D-4B8E-9C17-4A5D0E8B7F21}
AppName={#AppName}
AppVersion={#AppVersion}
AppPublisher={#AppName}
AppPublisherURL=https://github.com/Amsterdamys/file-syncer
AppSupportURL=https://github.com/Amsterdamys/file-syncer
DefaultDirName={localappdata}\Programs\{#AppName}
; "auto": the folder is asked on a first install only. Over an installed
; copy the page is left out, so that no second copy is made elsewhere.
DisableDirPage=auto
; The offered folder is the user's own, so the warning about a folder
; that exists already would come at every install over install_windows.ps1.
DirExistsWarning=no
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
OutputDir=..\..\dist
OutputBaseFilename=FileSyncer-windows-setup
SetupIconFile=..\..\app\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#AppExe}
UninstallDisplayName={#AppName}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
; The app is asked to quit in its own way (see [Code]): its close button
; only hides the window, so the usual "close the application" would not
; end it.
CloseApplications=no

[Languages]
Name: "en"; MessagesFile: "compiler:Default.isl"
Name: "ru"; MessagesFile: "compiler:Languages\Russian.isl"
; Inno Setup does not ship Serbian: the file beside this one is its
; unofficial translation (jrsoftware/issrc, Files\Languages\Unofficial).
Name: "sr"; MessagesFile: "SerbianLatin.isl"

[Tasks]
; Ticked unless the user unticks it; a later install remembers the choice.
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "..\..\app\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion
; The C++ runtime the app needs. A PC without Visual Studio may not have
; it, so the three files travel with the app.
Source: "{#RuntimeDir}\msvcp140.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#RuntimeDir}\vcruntime140.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#RuntimeDir}\vcruntime140_1.dll"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExe}"; WorkingDir: "{app}"
; Not when the app updates itself: an update must not put an icon on the
; desktop of somebody who never saw the question.
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; WorkingDir: "{app}"; Tasks: desktopicon; Check: not StartedByTheApp
; "Send to" of the right-click menu in Explorer: files sent there open in
; the app, which lists them for sending.
Name: "{usersendto}\{#AppName}"; Filename: "{app}\{#AppExe}"; WorkingDir: "{app}"

[Registry]
; "Start at login" is the app's own switch and writes this value. Taking
; the app away takes the value away; installing does not make it.
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: none; ValueName: "{#AppName}"; Flags: dontcreatekey uninsdeletevalue

[Run]
Filename: "{app}\{#AppExe}"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent
; The app updating itself runs this installer without its windows and
; with /RELAUNCH=1: the app, which the installer asked to quit, is then
; started again.
Filename: "{app}\{#AppExe}"; Flags: nowait; Check: StartedByTheApp

[Code]
// Whether the app itself started this installer, to update itself.
function StartedByTheApp: Boolean;
begin
  Result := ExpandConstant('{param:RELAUNCH|0}') = '1';
end;

// Asks a running copy to quit as its own Quit button does, so that it
// stops announcing itself to the other devices first, and waits until it
// is gone. Only a copy that does not go is ended by force.
procedure StopRunningCopy();
var
  Exe: String;
  ResultCode, I: Integer;
begin
  if not CheckForMutexes('{#AppMutex}') then
    Exit;
  Exe := ExpandConstant('{app}\{#AppExe}');
  if FileExists(Exe) then
    Exec(Exe, '--quit', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
  for I := 1 to 40 do
  begin
    if not CheckForMutexes('{#AppMutex}') then
      Exit;
    Sleep(250);
  end;
  Exec(ExpandConstant('{sys}\taskkill.exe'), '/IM {#AppExe} /F', '', SW_HIDE,
    ewWaitUntilTerminated, ResultCode);
  Sleep(1000);
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  StopRunningCopy();
  Result := '';
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if CurUninstallStep = usUninstall then
    StopRunningCopy();
end;
