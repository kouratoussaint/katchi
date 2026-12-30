# Installe KATCHI comme une personne, l'ouvre, le met à jour, puis l'enlève.
param([Parameter(Mandatory)] [string] $Installateur)
$ErrorActionPreference = 'Stop'
$dossier = "$env:LOCALAPPDATA\Programs\KATCHI"
$menu = "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\KATCHI.lnk"
New-Item -ItemType Directory -Force captures | Out-Null

function Capturer($nom) {
  Add-Type -AssemblyName System.Windows.Forms, System.Drawing
  $ecran = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
  $image = New-Object System.Drawing.Bitmap $ecran.Width, $ecran.Height
  [System.Drawing.Graphics]::FromImage($image).CopyFromScreen(0, 0, 0, 0, $image.Size)
  $image.Save("$PWD\captures\$nom.png")
}
function Verifier($condition, $texte) {
  if (-not $condition) { throw "ÉCHEC : $texte" }
  Write-Host "OK : $texte"
}
function Installer() {
  $p = Start-Process $Installateur '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /LANG=fr /LOG=installation.log' -Wait -PassThru
  if ($p.ExitCode -ne 0) { Get-Content installation.log -Tail 40 }
  Verifier ($p.ExitCode -eq 0) "installation terminée (code $($p.ExitCode))"
}
function Ouvrir() {
  $p = Start-Process "$dossier\katchi.exe" -PassThru
  Start-Sleep 12
  $p.Refresh()
  Verifier (-not $p.HasExited) 'KATCHI reste ouvert'
  Verifier ($p.MainWindowHandle -ne 0) 'sa fenêtre est affichée'
  return $p
}

# L'assistant, page par page, pour le regarder.
$assistant = Start-Process $Installateur '/LANG=fr' -PassThru
Start-Sleep 6
Capturer '1-bienvenue'
$clavier = New-Object -ComObject WScript.Shell
foreach ($page in '2-dossier', '3-raccourci') {
  $clavier.AppActivate('Installation') | Out-Null
  $clavier.SendKeys('{ENTER}')
  Start-Sleep 2
  Capturer $page
}
Get-Process | Where-Object { $_.ProcessName -like 'KATCHI-Windows*' } | Stop-Process -Force
Start-Sleep 2

Installer
Verifier (Test-Path "$dossier\katchi.exe") 'KATCHI est en place'
Verifier (Test-Path $menu) 'raccourci dans le menu Démarrer'
Verifier (Test-Path "$([Environment]::GetFolderPath('Desktop'))\KATCHI.lnk") 'raccourci sur le Bureau'
# Ces composants doivent venir avec KATCHI : tous les PC ne les ont pas.
foreach ($dll in 'msvcp140', 'vcruntime140', 'vcruntime140_1') {
  Verifier (Test-Path "$dossier\$dll.dll") "$dll.dll est fourni"
}
$katchi = Ouvrir
Capturer '4-katchi'
$charges = $katchi.Modules | Where-Object { $_.ModuleName -like 'vcruntime140*' } | ForEach-Object FileName
Write-Host "composants utilisés : $charges"

# Mise à jour par-dessus, KATCHI encore ouvert.
Set-Content "$dossier\data\reste.txt" 'ancienne version'
Installer
Verifier (-not (Test-Path "$dossier\data\reste.txt")) 'aucun reste de la version précédente'
Get-Process katchi -ErrorAction SilentlyContinue | Stop-Process -Force
$katchi = Ouvrir
$katchi | Stop-Process -Force
Start-Sleep 2

$fiche = Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*' | Where-Object DisplayName -eq 'KATCHI'
Verifier (@($fiche).Count -eq 1) "une seule fiche dans les applications installées, version $($fiche.DisplayVersion)"
Start-Process ($fiche.UninstallString.Trim('"')) '/VERYSILENT /SUPPRESSMSGBOXES' -Wait
Start-Sleep 4
Verifier (-not (Test-Path "$dossier\katchi.exe")) 'KATCHI est enlevé'
Verifier (-not (Test-Path $menu)) 'son raccourci aussi'
