#ifndef MyAppVersion
  #define MyAppVersion "1.0.0"
#endif

[Setup]
AppId={{8D6E7B9C-4A2F-4E91-9A3B-5C1F7E2D8A40}
AppName=PDF Karuvi
AppVersion={#MyAppVersion}
AppPublisher=PDF Karuvi
AppPublisherURL=https://github.com/Varunesh07/PDFKaruvi
AppSupportURL=https://github.com/Varunesh07/PDFKaruvi/issues
DefaultDirName={autopf}\PDF Karuvi
DefaultGroupName=PDF Karuvi
OutputDir=..\dist
OutputBaseFilename=PDF-Karuvi-setup
SetupIconFile=..\windows\runner\resources\app_icon.ico
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=lowest
UninstallDisplayIcon={app}\pdf_karuvi.exe
LicenseFile=..\LICENSE

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\PDF Karuvi"; Filename: "{app}\pdf_karuvi.exe"
Name: "{group}\{cm:UninstallProgram,PDF Karuvi}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\PDF Karuvi"; Filename: "{app}\pdf_karuvi.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\pdf_karuvi.exe"; Description: "{cm:LaunchProgram,PDF Karuvi}"; Flags: nowait postinstall skipifsilent
