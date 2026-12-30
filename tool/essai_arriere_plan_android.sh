#!/usr/bin/env bash
# KATCHI hors de l'écran, sur la version livrée : il reste joignable derrière
# sa notification s'il recevait, et s'arrête d'un appui.
set -uo pipefail
mkdir -p retour
paquet=com.fasosoft.katchi
echec() {
  echo "ÉCHEC : $1"
  adb exec-out screencap -p > retour/arriere-echec.png
  adb logcat -d -t 400 | grep -iE "$paquet|ForegroundService|FATAL" | tail -30
  exit 1
}
photo() { adb exec-out screencap -p > "retour/$1.png"; }
ecoute() {
  adb shell dumpsys activity services "$paquet" |
    grep -A25 'StandByService' | grep -q 'isForeground=true'
}
attend() { # commande, secondes
  for _ in $(seq 1 "$2"); do "$1" && return 0; sleep 1; done
  return 1
}
absente() { ! ecoute; }
toucher() { # texte affiché
  local place
  adb shell uiautomator dump /sdcard/ecran.xml > /dev/null 2>&1
  place=$(adb shell cat /sdcard/ecran.xml | tr '>' '\n' |
    grep -iE "(text|content-desc)=\"$1" |
    grep -oE '\[[0-9]+,[0-9]+\]' | head -2 | tr -d '[]' | tr '\n,' '  ')
  [ -n "$place" ] || return 1
  read -r a b c d <<< "$place"
  adb shell input tap $(((a + c) / 2)) $(((b + d) / 2))
}

adb shell pm grant "$paquet" android.permission.POST_NOTIFICATIONS 2> /dev/null
adb shell am force-stop "$paquet"
adb shell am start -W -n "$paquet/.MainActivity" > /dev/null
sleep 8
adb shell input keyevent KEYCODE_HOME
sleep 3
ecoute && echec 'écoute sans avoir reçu'
echo 'ok : rien ne tourne si la personne ne recevait pas'

adb shell am start -W -n "$paquet/.MainActivity" > /dev/null
sleep 3
toucher 'Recevoir' || echec 'bouton Recevoir introuvable'
sleep 6
photo 20-recevoir
adb shell input keyevent KEYCODE_HOME
attend ecoute 10 || echec 'pas d’écoute hors de l’écran'
echo 'ok : à l’écoute derrière une autre application'

adb shell input keyevent KEYCODE_SLEEP
sleep 45
ecoute || echec 'l’écoute s’arrête écran éteint'
echo 'ok : à l’écoute écran éteint'
adb shell input keyevent KEYCODE_WAKEUP
adb shell wm dismiss-keyguard
sleep 2

adb shell am start -W -n "$paquet/.MainActivity" > /dev/null
attend absente 10 || echec 'notification gardée au retour'
echo 'ok : la notification disparaît au retour'

# Deux appuis sur Retour depuis l'accueil : KATCHI passe derrière.
sleep 2
adb shell input keyevent KEYCODE_BACK
sleep 4
adb shell input keyevent KEYCODE_BACK
adb shell input keyevent KEYCODE_BACK
attend ecoute 10 || echec 'quitter arrête l’écoute'
echo 'ok : quitter laisse KATCHI à l’écoute'

adb shell cmd statusbar expand-notifications
sleep 3
photo 21-notification
# Repliée, la notification cache son bouton.
toucher 'Arr[êÊ]ter' || { toucher 'Expand' && sleep 2 && photo 22-depliee &&
  toucher 'Arr[êÊ]ter'; } || echec 'bouton Arrêter introuvable'
attend absente 10 || echec 'Arrêter n’arrête pas'
adb shell cmd statusbar collapse
echo 'ok : Arrêter, dans la notification'
