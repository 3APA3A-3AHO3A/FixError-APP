; Установщик FixError для Windows (Inno Setup 6).
; Собирается в CI после `flutter build windows`:
;   iscc /DAppVersion=0.1.0 /DAppBuild=123 /DSourceDir=..\..\build\windows\x64\runner\Release windows\installer\fixerror.iss
; Тихое обновление из приложения: FixError-Setup.exe /VERYSILENT /SUPPRESSMSGBOXES /NORESTART /FXRUN
; (/FXRUN — запустить приложение после установки).

#ifndef AppVersion
  #define AppVersion "0.1.0"
#endif
#ifndef AppBuild
  #define AppBuild "0"
#endif
#ifndef SourceDir
  #define SourceDir "..\..\build\windows\x64\runner\Release"
#endif
#ifndef OutputDir
  #define OutputDir "..\..\build\installer"
#endif

[Setup]
AppId={{E08DE80D-1F91-4069-83BC-244D4E39C5BE}
AppName=FixError
AppVersion={#AppVersion}
AppVerName=FixError {#AppVersion} ({#AppBuild})
VersionInfoVersion={#AppVersion}.{#AppBuild}
AppPublisher=FixError
AppPublisherURL=https://github.com/3APA3A-3AHO3A/FixError-releases
AppSupportURL=https://fixerror-app.gitbook.io/docs
AppUpdatesURL=https://github.com/3APA3A-3AHO3A/FixError-releases/releases
DefaultDirName={autopf}\FixError
DefaultGroupName=FixError
DisableProgramGroupPage=yes
DisableDirPage=auto
DisableReadyPage=yes
; Ядро ставит TUN-адаптер и маршруты — приложению нужны права администратора.
PrivilegesRequired=admin
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.17763
WizardStyle=modern
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\fixerror.exe
UninstallDisplayName=FixError
OutputDir={#OutputDir}
OutputBaseFilename=FixError-Setup
Compression=lzma2/ultra64
SolidCompression=yes
; Запущенные FixError и ядро закрываются перед заменой файлов.
CloseApplications=force
CloseApplicationsFilter=fixerror.exe,prizrak.exe
RestartApplications=no
ChangesAssociations=yes

[Languages]
Name: "ru"; MessagesFile: "compiler:Languages\Russian.isl"
Name: "en"; MessagesFile: "compiler:Default.isl"

[CustomMessages]
ru.DesktopIcon=Значок на рабочем столе
en.DesktopIcon=Desktop shortcut
ru.ClashLinks=Открывать ссылки clash:// и mihomo:// в FixError
en.ClashLinks=Open clash:// and mihomo:// links in FixError
ru.Extra=Дополнительно:
en.Extra=Additional:
ru.Launch=Запустить FixError
en.Launch=Launch FixError

[Tasks]
Name: "desktopicon"; Description: "{cm:DesktopIcon}"; GroupDescription: "{cm:Extra}"
; Выключено по умолчанию: эти ссылки могут быть заняты другим клиентом.
Name: "clashlinks"; Description: "{cm:ClashLinks}"; GroupDescription: "{cm:Extra}"; Flags: unchecked

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\FixError"; Filename: "{app}\fixerror.exe"
Name: "{autodesktop}\FixError"; Filename: "{app}\fixerror.exe"; Tasks: desktopicon

[Registry]
; Ссылки fixerror://install-config?url=… открывают приложение (второй запуск
; передаёт ссылку уже открытому окну).
Root: HKA; Subkey: "Software\Classes\fixerror"; ValueType: string; ValueName: ""; ValueData: "URL:FixError"; Flags: uninsdeletekey
Root: HKA; Subkey: "Software\Classes\fixerror"; ValueType: string; ValueName: "URL Protocol"; ValueData: ""
Root: HKA; Subkey: "Software\Classes\fixerror\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: """{app}\fixerror.exe"",0"
Root: HKA; Subkey: "Software\Classes\fixerror\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\fixerror.exe"" ""%1"""
Root: HKA; Subkey: "Software\Classes\clash"; ValueType: string; ValueName: ""; ValueData: "URL:Clash"; Flags: uninsdeletekey; Tasks: clashlinks
Root: HKA; Subkey: "Software\Classes\clash"; ValueType: string; ValueName: "URL Protocol"; ValueData: ""; Tasks: clashlinks
Root: HKA; Subkey: "Software\Classes\clash\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\fixerror.exe"" ""%1"""; Tasks: clashlinks
Root: HKA; Subkey: "Software\Classes\mihomo"; ValueType: string; ValueName: ""; ValueData: "URL:mihomo"; Flags: uninsdeletekey; Tasks: clashlinks
Root: HKA; Subkey: "Software\Classes\mihomo"; ValueType: string; ValueName: "URL Protocol"; ValueData: ""; Tasks: clashlinks
Root: HKA; Subkey: "Software\Classes\mihomo\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\fixerror.exe"" ""%1"""; Tasks: clashlinks

[Run]
Filename: "{app}\fixerror.exe"; Description: "{cm:Launch}"; Flags: nowait postinstall skipifsilent
; Тихое обновление из приложения: запустить новую версию.
Filename: "{app}\fixerror.exe"; Flags: nowait; Check: IsFxRun

[UninstallRun]
Filename: "{sys}\schtasks.exe"; Parameters: "/Delete /TN FixError /F"; Flags: runhidden; RunOnceId: "DelTask"

[Code]
function IsFxRun: Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 1 to ParamCount do
    if CompareText(ParamStr(I), '/FXRUN') = 0 then
      Result := True;
end;

// Остановить FixError и его ядро — только из папки установки (prizrak.exe
// может быть и у другой программы). Restart Manager ядро с правами
// администратора может не закрыть, и тогда файл не заменится.
procedure StopOurProcesses(App: Boolean);
var
  Code: Integer;
  Names: String;
begin
  Names := '''prizrak''';
  if App then
    Names := '''prizrak'',''fixerror''';
  Exec(ExpandConstant('{sys}\WindowsPowerShell\v1.0\powershell.exe'),
    '-NoProfile -NonInteractive -Command "Get-Process -Name ' + Names + ' -ErrorAction SilentlyContinue | ' +
    'Where-Object { $_.Path -like ''' + ExpandConstant('{app}') + '\*'' } | Stop-Process -Force"',
    '', SW_HIDE, ewWaitUntilTerminated, Code);
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  StopOurProcesses(False);
  Result := '';
end;

// Системный прокси, включённый FixError, выключаем: без ядра он оставил бы
// браузеры без интернета.
procedure ClearOurProxy;
var
  Mark: AnsiString;
  Ours, Cur, Key: String;
begin
  Key := 'Software\Microsoft\Windows\CurrentVersion\Internet Settings';
  if LoadStringFromFile(ExpandConstant('{localappdata}\FixError\sysproxy'), Mark) then
  begin
    Ours := Trim(String(Mark));
    if RegQueryStringValue(HKCU, Key, 'ProxyServer', Cur) and (Cur = Ours) then
      RegWriteDWordValue(HKCU, Key, 'ProxyEnable', 0);
    DeleteFile(ExpandConstant('{localappdata}\FixError\sysproxy'));
  end;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if CurUninstallStep = usUninstall then
  begin
    StopOurProcesses(True);
    ClearOurProxy;
  end;
end;
