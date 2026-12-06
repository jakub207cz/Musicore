; Instalátor Musicore pro Windows (Inno Setup 6).
; Sestavení: flutter build windows --release, pak
;   iscc installer\windows\musicore.iss
; Výsledek: build\installer\Musicore-Setup-<verze>.exe

#define AppName "Musicore"
#ifndef AppVersion
  #define AppVersion "1.0.0"
#endif
#define Release "..\..\build\windows\x64\runner\Release"

[Setup]
AppId={{6F0C5B7E-4A8E-4C7C-9B0B-6D1A3E2C9F41}
AppName={#AppName}
AppVersion={#AppVersion}
AppPublisher=Musicore
DefaultDirName={localappdata}\Programs\{#AppName}
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
; Instalace jen pro aktuálního uživatele, bez práv správce.
PrivilegesRequired=lowest
OutputDir=..\..\build\installer
OutputBaseFilename=Musicore-Setup-{#AppVersion}
SetupIconFile=..\..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\musicore.exe
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
CloseApplications=yes

[Languages]
Name: "czech"; MessagesFile: "compiler:Languages\Czech.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "{#Release}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\{#AppName}"; Filename: "{app}\musicore.exe"
Name: "{group}\Odinstalovat {#AppName}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\musicore.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\musicore.exe"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent
; Aktualizace z appky běží s /SILENT: po instalaci appku rovnou spustí.
Filename: "{app}\musicore.exe"; Flags: nowait postinstall skipifnotsilent
