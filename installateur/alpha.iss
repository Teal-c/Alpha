; The Windows installer of Alpha, for the open Windows account only: nothing
; asks for an administrator, neither now nor for the updates.
; Compiled by scripts/compiler-installateur.sh, which gives Version, Source
; and Output.
;
; It has two lives:
;   opened by a person: the usual pages;
;   started by an installed Alpha with /SILENT /MISEAJOUR: an update.

#define Program "alpha.exe"
#ifdef Trial
  ; Everything in one folder, without a trace in Windows.
  #define Home Trial + "\local\Alpha"
  #define Target Trial + "\programme"
#else
  #define Home "{localappdata}\Alpha"
  #define Target "{autopf}\Alpha"
#endif

[Setup]
#ifdef Trial
AppId=AlphaEssai
Uninstallable=no
#else
AppId={{FE3211FE-E48C-4D79-A7C6-F0AAB3D5B60B}
#endif
AppName=Alpha
AppVersion={#Version}
AppVerName=Alpha {#Version}
AppPublisher=Alpha
VersionInfoVersion={#Version}
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
DefaultDirName={#Target}
UsePreviousAppDir=no
DisableDirPage=yes
DisableProgramGroupPage=yes
DisableReadyPage=yes
; It guards installers that have more rights than the person. This one has not,
; and Alpha, started from here, would inherit its limits.
RedirectionGuard=no
ShowLanguageDialog=no
WizardStyle=modern dark
SetupIconFile=..\app\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#Program}
UninstallDisplayName=Alpha
CloseApplications=yes
RestartApplications=no
Compression=lzma2/max
SolidCompression=yes
OutputDir={#Output}
OutputBaseFilename=alpha-windows-{#Version}

[Languages]
Name: "fr"; MessagesFile: "compiler:Languages\French.isl"

[Tasks]
Name: "bureau"; Description: "Ajouter une icône sur le Bureau"; Flags: unchecked

[Files]
Source: "{#Source}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

#ifndef Trial
[Icons]
Name: "{autoprograms}\Alpha"; Filename: "{app}\{#Program}"; WorkingDir: "{app}"
Name: "{autodesktop}\Alpha"; Filename: "{app}\{#Program}"; WorkingDir: "{app}"; Tasks: bureau
#endif

[Run]
Filename: "{app}\{#Program}"; WorkingDir: "{app}"; Description: "Ouvrir Alpha"; Flags: nowait postinstall skipifsilent
Filename: "{app}\{#Program}"; WorkingDir: "{app}"; Flags: nowait; Check: IsSilentUpdate

[UninstallDelete]
Type: filesandordirs; Name: "{#Home}\mise-a-jour"

[Code]
const
  { Said to the version that stays when it could not be replaced: see
    app/lib/core/update/windows_installer.dart. }
  FailedFlag = '--mise-a-jour-impossible';
  Patience = 300; { fifths of a second }

var
  Installed: Boolean;

function HasParameter(const Name: String): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 1 to ParamCount do
    if CompareText(ParamStr(I), Name) = 0 then
      Result := True;
end;

{ An Alpha has started this and closes. }
function IsUpdate: Boolean;
begin
  Result := HasParameter('/MISEAJOUR');
end;

{ Without a last page to open Alpha from. }
function IsSilentUpdate: Boolean;
begin
  Result := IsUpdate and WizardSilent;
end;

{ The application that an update takes the place of. }
function Replaced: String;
begin
  Result := ExpandConstant('{#Target}') + '\{#Program}';
end;

function DataFolder: String;
begin
  Result := ExpandConstant('{#Home}\donnees');
end;

{ Windows refuses to open for writing a program that runs. }
function IsRunning(const Name: String): Boolean;
var
  Opened: TFileStream;
begin
  Result := False;
  if not FileExists(Name) then
    Exit;
  try
    Opened := TFileStream.Create(Name, fmOpenReadWrite or fmShareDenyNone);
    Opened.Free;
  except
    Result := True;
  end;
end;

{ The version that started this may still be closing. }
function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  I: Integer;
begin
  Result := '';
  if not IsUpdate then
    Exit;
  for I := 1 to Patience do
  begin
    if not IsRunning(Replaced) then
      Exit;
    Sleep(200);
  end;
  Result := 'Alpha est encore ouverte. Fermez-la, puis recommencez.';
end;

procedure CurStepChanged(Step: TSetupStep);
begin
  if Step = ssPostInstall then
    Installed := True;
end;

{ An update that failed gives the person their Alpha back. }
procedure DeinitializeSetup;
var
  Code: Integer;
begin
  if IsUpdate and not Installed and not IsRunning(Replaced) then
    Exec(Replaced, FailedFlag, ExtractFileDir(Replaced), SW_SHOWNORMAL, ewNoWait, Code);
end;

#ifndef Trial
function InitializeUninstall: Boolean;
begin
  Result := True;
  while Result and IsRunning(ExpandConstant('{app}\{#Program}')) do
  begin
    if UninstallSilent then
      Result := False
    else
      Result := MsgBox('Alpha est ouverte. Fermez-la, puis choisissez Réessayer.', mbError, MB_RETRYCANCEL) = IDRETRY;
  end;
end;

{ Never without asking, and No is already chosen. }
procedure CurUninstallStepChanged(Step: TUninstallStep);
begin
  if (Step = usPostUninstall) and not UninstallSilent and DirExists(DataFolder) then
    if MsgBox('Effacer aussi vos données sur cet ordinateur (sources, réglages, images gardées) ?' + #13#10 +
      'Ce qui est dans votre compte Alpha y reste.', mbConfirmation, MB_YESNO or MB_DEFBUTTON2) = IDYES then
      DelTree(DataFolder, True, True, True);
end;
#endif
