#define AppName "ID Photo Batch Studio"
#define AppVersion "1.0.0"
[Setup]
AppId={{E5A2C31B-22A1-4C22-A4CE-8D62C88B9F12}
AppName={#AppName}
AppVersion={#AppVersion}
AppPublisher=shofyan173
DefaultDirName={autopf}\ID Photo Batch Studio
DefaultGroupName={#AppName}
OutputDir=dist
OutputBaseFilename=IDPhotoBatchStudio-Setup
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesInstallIn64BitMode=x64
PrivilegesRequired=lowest
UninstallDisplayIcon={app}\id_photo_batch_studio.exe
[Files]
Source: "build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
[Icons]
Name: "{group}\{#AppName}"; Filename: "{app}\id_photo_batch_studio.exe"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\id_photo_batch_studio.exe"; Tasks: desktopicon
[Tasks]
Name: "desktopicon"; Description: "Buat shortcut desktop"; GroupDescription: "Shortcut tambahan:"
