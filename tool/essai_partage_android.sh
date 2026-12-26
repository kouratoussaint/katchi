#!/usr/bin/env bash
# Menu « Partager » d'Android, sur la version livrée : KATCHI y figure, lit les
# fichiers sans autre autorisation, et reste une seule fenêtre.
set -uo pipefail
mkdir -p retour
paquet=com.fasosoft.katchi
echec() { echo "ÉCHEC : $1"; adb exec-out screencap -p > retour/partage-echec.png; exit 1; }
photo() { adb exec-out screencap -p > "retour/$1.png"; }

for genre in image/png video/mp4 audio/mpeg application/pdf; do
  adb shell cmd package query-activities --brief -a android.intent.action.SEND \
    -c android.intent.category.DEFAULT -t "$genre" | grep -q "$paquet/.ShareActivity" ||
    echec "absente du menu pour $genre"
done
adb shell cmd package query-activities --brief -a android.intent.action.SEND \
  -c android.intent.category.DEFAULT -t text/plain | grep -q "$paquet" &&
  echec 'proposée pour un texte seul'
echo 'ok : présente dans le menu Partager'

# Deux vraies images, connues du téléphone mais pas encore de KATCHI.
for n in 1 2; do
  adb shell "screencap -p /sdcard/Pictures/Partage$n.png"
  adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE \
    -d "file:///sdcard/Pictures/Partage$n.png" > /dev/null
done
sleep 6
adresse() { # numéro de l'image
  local id
  id=$(adb shell "content query --uri content://media/external/images/media \
    --projection _id:_display_name" | grep "Partage$1.png" |
    grep -oE '_id=[0-9]+' | head -1 | cut -d= -f2)
  [ -n "$id" ] && echo "content://media/external/images/media/$id"
}
partager() { # adresse
  adb shell am start -W --grant-read-uri-permission \
    -n "$paquet/.ShareActivity" -a android.intent.action.SEND \
    -d "$1" -t image/png --eu android.intent.extra.STREAM "$1" 2>&1
}
fenetres() {
  adb shell dumpsys activity activities | grep -E '\* Hist' |
    grep -c "$paquet/.MainActivity"
}
visible() { # texte attendu à l'écran, décrit par KATCHI aux lecteurs d'écran
  for _ in 1 2 3 4; do
    adb shell uiautomator dump /sdcard/ecran.xml > /dev/null 2>&1
    adb shell cat /sdcard/ecran.xml | grep -q "$1" && return 0
    sleep 1
  done
  return 1
}

un=$(adresse 1) && deux=$(adresse 2)
[ -n "$un" ] && [ -n "$deux" ] || echec "images introuvables ($un, $deux)"
adb shell am force-stop "$paquet"
partager "$un"
sleep 12
photo 10-partage-fermee
visible 'Votre sacoche' || echec 'KATCHI fermée : la sacoche ne s’ouvre pas'
visible 'Partage1.png' || echec 'KATCHI fermée : fichier absent'
echo 'ok : partagé vers KATCHI fermée'

adb shell input keyevent KEYCODE_HOME
sleep 2
partager "$deux"
sleep 5
photo 11-partage-ouverte
visible 'Partage1.png' && visible 'Partage2.png' || echec 'KATCHI ouverte : fichiers absents'
[ "$(fenetres)" = 1 ] || echec "plusieurs fenêtres ($(fenetres))"
echo 'ok : partagé vers KATCHI ouverte, une seule fenêtre'

# Une application malveillante essaie de faire envoyer un fichier privé de
# KATCHI, puis d'ouvrir une page à sa place.
prive="content://$paquet.recus/recus/secret.png"
adb shell am start -W -n "$paquet/.ShareActivity" -a android.intent.action.SEND \
  -t image/png --eu android.intent.extra.STREAM "$prive" > /dev/null 2>&1
sleep 4
visible 'secret' && echec 'fichier privé accepté'
visible 'Partage1.png' || echec 'la sacoche a changé'
echo 'ok : les fichiers privés de KATCHI sont refusés'
adb shell am start -W -n "$paquet/.MainActivity" -d "$prive" > /dev/null 2>&1
sleep 4
visible 'secret' && echec 'page ouverte par une autre application'
visible 'Partage1.png' || echec 'page inattendue'
echo 'ok : aucune autre application ne choisit la page'
