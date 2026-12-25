; 프리티풀 어드민 설치 파일(Windows) — 관리자 권한 없이 내 계정에만 깐다. 빌드: ISCC installer.iss /DOut=<나갈 폴더>
#define Name "프리티풀 어드민"
#define Exe "FreetifulAdmin.exe"
#define Ver Trim(FileRead(FileOpen("..\version.txt")))
#define Bin "bin\Release\net48"
#ifndef Out
  #define Out "bin"
#endif

[Setup]
AppId={{6B1E6F0C-6B1D-4B7C-9E53-4B0B0F5B3C11}
AppName={#Name}
AppVersion={#Ver}
AppVerName={#Name} {#Ver}
AppPublisher=프리티풀
AppPublisherURL=https://freetiful.com
VersionInfoVersion={#Ver}
VersionInfoDescription={#Name} 설치
DefaultDirName={localappdata}\Programs\FreetifulAdmin
PrivilegesRequired=lowest
MinVersion=10.0.17763
DisableDirPage=yes
DisableProgramGroupPage=yes
DisableReadyPage=yes
ShowLanguageDialog=no
WizardStyle=modern
SetupIconFile=app.ico
UninstallDisplayIcon={app}\{#Exe}
UninstallDisplayName={#Name}
OutputDir={#Out}
OutputBaseFilename=FreetifulAdmin-windows-{#Ver}
Compression=lzma2/max
SolidCompression=yes
; 켜져 있으면 아래 PrepareToInstall 이 먼저 조용히 끈다. 그래도 남아 있으면 윈도가 닫는다
CloseApplications=force
RestartApplications=no

[Languages]
#if FileExists(CompilerPath + "Languages\Korean.isl")
Name: "ko"; MessagesFile: "compiler:Languages\Korean.isl"
#else
Name: "ko"; MessagesFile: "compiler:Default.isl"
#endif

[Tasks]
Name: "desktop"; Description: "바탕 화면에 바로 가기 만들기"

[Files]
Source: "{#Bin}\{#Exe}"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Bin}\{#Exe}.config"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Bin}\Microsoft.Web.WebView2.Core.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Bin}\Microsoft.Web.WebView2.WinForms.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Bin}\runtimes\*"; DestDir: "{app}\runtimes"; Flags: ignoreversion recursesubdirs

[Icons]
Name: "{autoprograms}\{#Name}"; Filename: "{app}\{#Exe}"; AppUserModelID: "Freetiful.Desk"
Name: "{autodesktop}\{#Name}"; Filename: "{app}\{#Exe}"; AppUserModelID: "Freetiful.Desk"; Tasks: desktop

[Run]
Filename: "{app}\{#Exe}"; Description: "{#Name} 열기"; Flags: nowait postinstall skipifsilent
; 프로그램이 스스로 새 버전을 깔 때(조용한 설치) — 끝나면 다시 켠다
Filename: "{app}\{#Exe}"; Flags: nowait; Check: Updating

[UninstallDelete]
; 로그인·설정도 같이 지운다(이 컴퓨터에 남기지 않는다)
Type: filesandordirs; Name: "{localappdata}\Freetiful\Desk"
Type: dirifempty; Name: "{localappdata}\Freetiful"

[Code]
function Updating: Boolean;
begin
  Result := WizardSilent;
end;

{ 켜져 있는 프로그램에게 '꺼 줘' 라고 하고 다 꺼질 때까지 기다린다 }
procedure QuitRunning;
var
  Code: Integer;
  Exe: String;
begin
  Exe := ExpandConstant('{app}\{#Exe}');
  if FileExists(Exe) then
    Exec(Exe, '--quit', '', SW_HIDE, ewWaitUntilTerminated, Code);
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  QuitRunning;
  Result := '';
end;

function InitializeUninstall: Boolean;
begin
  QuitRunning;
  Sleep(1500);
  Result := True;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if CurUninstallStep = usUninstall then
    RegDeleteValue(HKEY_CURRENT_USER, 'Software\Microsoft\Windows\CurrentVersion\Run', 'FreetifulDesk');
end;
