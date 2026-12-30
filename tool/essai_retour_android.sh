#!/usr/bin/env bash
# Vrai bouton retour d'Android, sur la version livrée. Les captures montrent
# l'écran après chaque étape.
set -uo pipefail
mkdir -p retour
paquet=com.fasosoft.katchi
adb install -r "essai-release.apk" || exit 1

lecture=$(adb shell wm size | grep -oE '[0-9]+x[0-9]+' | tail -1)
largeur=${lecture%x*}
hauteur=${lecture#*x}
densite=$(adb shell wm density | grep -oE '[0-9]+' | tail -1)

ouverte() {
  adb shell dumpsys activity activities | grep -E 'ResumedActivity' |
    head -1 | grep -q "$paquet"
}
photo() { adb exec-out screencap -p > "retour/$1.png"; }
section() { # numéro de 0 à 4 dans la barre du bas
  adb shell input tap $((largeur * (2 * $1 + 1) / 10)) \
    $((hauteur - 74 * densite / 160))
  sleep 2
}
retour() { adb shell input keyevent KEYCODE_BACK; }
attendre() { # ouverte ou fermée, puis ce qu'on vérifie
  local vu=fermée
  ouverte && vu=ouverte
  if [ "$vu" != "$1" ]; then
    echo "ÉCHEC : $2 (application $vu)"
    photo echec
    exit 1
  fi
  echo "ok : $2"
}

adb shell am start -W -n "$paquet/.MainActivity"
sleep 12
# Première ouverture : KATCHI demande le prénom. Retour ferme le clavier, puis
# la question.
prenom() {
  adb shell uiautomator dump /sdcard/ecran.xml > /dev/null 2>&1
  adb shell cat /sdcard/ecran.xml | grep -q 'Plus tard'
}
photo 0-prenom
vu=non
for _ in 1 2 3; do
  prenom || break
  vu=oui
  retour
  sleep 2
done
echo "question du prénom : $vu"
sleep 3
photo 0-accueil
attendre ouverte 'démarrage'
section 1 && photo 1-envoyer
section 4 && photo 2-reglages
retour && sleep 2 && photo 3-retour-envoyer
attendre ouverte 'retour vers la section précédente'
retour && sleep 2 && photo 4-retour-accueil
attendre ouverte 'retour vers l’accueil'
retour && sleep 1 && photo 5-message
attendre ouverte 'un seul appui ne quitte pas'
sleep 5
retour && sleep 1
attendre ouverte 'deux appuis éloignés ne quittent pas'
sleep 5
retour && retour && sleep 3 && photo 6-quittee
attendre fermée 'deux appuis rapprochés quittent'
adb shell am start -W -n "$paquet/.MainActivity"
sleep 6
photo 7-rouverte
section 1
retour && sleep 2
attendre ouverte 'après réouverture, le retour marche encore'
