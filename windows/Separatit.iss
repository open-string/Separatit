[Setup]
AppId=Openstring.Separatit
AppName=Separatit
AppVersion={#AppVersion}
VersionInfoVersion={#AppFileVersion}
AppPublisher=Openstring
DefaultDirName={localappdata}\Programs\Separatit
DisableProgramGroupPage=yes
DisableWelcomePage=no
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.17763
OutputDir={#OutputDir}
OutputBaseFilename=Separatit-Windows-x64-Setup
SetupIconFile=Separatit\Assets\Separatit.ico
UninstallDisplayIcon={app}\Separatit.exe
UninstallDisplayName=Separatit
Compression=lzma2/fast
SolidCompression=yes
WizardStyle=modern
CloseApplications=yes
RestartApplications=no

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
#if FileExists(AddBackslash(CompilerPath) + "Languages\ChineseSimplified.isl")
Name: "chinesesimplified"; MessagesFile: "compiler:Languages\ChineseSimplified.isl"
#endif

[Files]
Source: "{#StageDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{userprograms}\Separatit"; Filename: "{app}\Separatit.exe"; WorkingDir: "{app}"
Name: "{userdesktop}\Separatit"; Filename: "{app}\Separatit.exe"; WorkingDir: "{app}"; Tasks: desktopicon

[Tasks]
Name: desktopicon; Description: "{cm:CreateDesktopIcon}"; Flags: unchecked

[Run]
Filename: "{app}\Separatit.exe"; Description: "{cm:LaunchProgram,Separatit}"; Flags: nowait postinstall skipifsilent
