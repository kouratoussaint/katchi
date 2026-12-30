; Installateur Windows de KATCHI (Inno Setup 6).
; iscc /DVersion=0.16.0 windows\installateur\katchi.iss
; Sans droits d'administrateur : KATCHI s'installe pour la personne connectée.

#ifndef Version
  #error Indiquer la version : /DVersion=x.y.z
#endif
#define Racine "..\.."
#define Application Racine + "\build\windows\x64\runner\Release"

[Setup]
; Ne jamais changer : c'est ce qui permet la mise à jour par-dessus.
AppId={{6E0C5C0B-6B0B-4C53-9C39-0B7B8C7D51A4}
AppName=KATCHI
AppVersion={#Version}
AppVerName=KATCHI {#Version}
AppPublisher=FasoSoft
AppCopyright=Copyright (C) 2026 FasoSoft
VersionInfoVersion={#Version}
VersionInfoDescription=Installation de KATCHI
DefaultDirName={autopf}\KATCHI
PrivilegesRequired=lowest
MinVersion=10.0
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
DisableWelcomePage=no
DisableDirPage=auto
DisableProgramGroupPage=yes
DisableReadyPage=yes
; KATCHI ouvert pendant une mise à jour : proposer de le fermer.
CloseApplications=yes
RestartApplications=no
UninstallDisplayIcon={app}\katchi.exe
UninstallDisplayName=KATCHI
SetupIconFile={#Racine}\windows\runner\resources\app_icon.ico
WizardStyle=modern
WizardImageFile=cote-100.bmp,cote-150.bmp,cote-200.bmp
WizardSmallImageFile=coin-100.bmp,coin-150.bmp,coin-200.bmp
Compression=lzma2/max
SolidCompression=yes
OutputDir={#Racine}\build\installateur
OutputBaseFilename=KATCHI-Windows
ShowLanguageDialog=no

[Languages]
; La première sert quand la langue de Windows n'est pas dans la liste.
Name: "fr"; MessagesFile: "compiler:Languages\French.isl"
Name: "en"; MessagesFile: "compiler:Default.isl"

[Messages]
fr.WelcomeLabel1=Bienvenue dans KATCHI
fr.WelcomeLabel2=Le transfert de fichiers sans frontières.%n%nCet assistant installe [name/ver] sur votre ordinateur. Cela prend moins d'une minute.%n%nVos partages passent d'un appareil à l'autre, sans Internet et sans compte.
fr.WizardSelectTasks=Retrouver KATCHI
fr.SelectTasksDesc=KATCHI sera dans le menu Démarrer.
fr.SelectTasksLabel2=Voulez-vous aussi une icône sur le Bureau ? Cliquez ensuite sur Suivant pour installer KATCHI.
en.WelcomeLabel1=Welcome to KATCHI
en.WelcomeLabel2=This wizard installs [name/ver] on your computer. It takes less than a minute.%n%nYour files go straight from one device to the other, without Internet and without an account.
en.WizardSelectTasks=Finding KATCHI
en.SelectTasksDesc=KATCHI will be in the Start menu.
en.SelectTasksLabel2=Would you also like an icon on the desktop? Then click Next to install KATCHI.

[Tasks]
Name: "bureau"; Description: "{cm:CreateDesktopIcon}"

[InstallDelete]
; Une mise à jour ne laisse aucun reste de la version d'avant.
Type: filesandordirs; Name: "{app}\data"
Type: files; Name: "{app}\*.dll"

[Files]
Source: "{#Application}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\KATCHI"; Filename: "{app}\katchi.exe"
Name: "{autodesktop}\KATCHI"; Filename: "{app}\katchi.exe"; Tasks: bureau

[Run]
Filename: "{app}\katchi.exe"; Description: "{cm:LaunchProgram,KATCHI}"; Flags: nowait postinstall skipifsilent
