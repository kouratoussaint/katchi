#!/bin/bash
# KATCHI dans la barre du haut du Mac : raccourcis, fenêtre fermée puis
# rouverte, et vraie sortie. Usage : essai_barre_macos.sh KATCHI.app
set -u
mkdir -p barre
open -n "$1" || exit 1
sleep 12
PID=$(pgrep -x KATCHI | head -1)
[ -n "$PID" ] || { echo "l'application ne démarre pas"; exit 1; }

pilote() { # instructions exécutées dans le processus KATCHI
  osascript -e "tell application \"System Events\" to tell process \"KATCHI\"" \
    -e "$1" -e "end tell" 2>&1
}
fenetres() { pilote 'return count of windows'; }
raccourci() { # nom exact d'une ligne du menu
  pilote 'click menu bar item 1 of menu bar 2' > /dev/null
  sleep 1
  pilote "click menu item \"$1\" of menu 1 of menu bar item 1 of menu bar 2"
  sleep 3
}
echec() { echo "ÉCHEC : $1"; screencapture -x barre/echec.png; kill "$PID"; exit 1; }
verifie() { # valeur obtenue, valeur attendue, sujet
  [ "$1" = "$2" ] && echo "ok : $3" || echec "$3 (obtenu : $1)"
}

pilote 'click menu bar item 1 of menu bar 2' > /dev/null
sleep 1
screencapture -x barre/1-menu.png
MENU=$(pilote 'return name of menu items of menu 1 of menu bar item 1 of menu bar 2')
echo "menu : $MENU"
pilote 'key code 53' > /dev/null
case "$MENU" in
  *"Envoyer des fichiers…"*"Recevoir des fichiers"*"Transferts"*"Quitter KATCHI"*)
    echo "ok : raccourcis présents" ;;
  *) echec "raccourcis absents" ;;
esac

verifie "$(fenetres)" 1 'fenêtre ouverte au départ'
pilote 'click (first button of window 1 whose subrole is "AXCloseButton")' > /dev/null
sleep 2
verifie "$(fenetres)" 0 'fenêtre fermée'
kill -0 "$PID" 2>/dev/null && echo 'ok : KATCHI reste ouverte' || echec 'KATCHI a quitté'
screencapture -x barre/2-fermee.png

raccourci 'Recevoir des fichiers'
verifie "$(fenetres)" 1 'le raccourci Recevoir rouvre la fenêtre'
screencapture -x barre/3-recevoir.png
raccourci 'Transferts'
screencapture -x barre/4-transferts.png

pilote 'click (first button of window 1 whose subrole is "AXCloseButton")' > /dev/null
sleep 2
# « Ouvrir avec », fenêtre fermée : elle se rouvre avec le fichier.
echo essai > "Partage du Finder.txt"
open -a "$(cd "$1" && pwd)" "Partage du Finder.txt"
sleep 5
verifie "$(fenetres)" 1 '« Ouvrir avec » rouvre la fenêtre'
verifie "$(pgrep -x KATCHI | wc -l | tr -d ' ')" 1 'une seule KATCHI ouverte'
screencapture -x barre/5-ouvrir-avec.png
pilote 'click (first button of window 1 whose subrole is "AXCloseButton")' > /dev/null
sleep 2
raccourci 'Ouvrir KATCHI'
verifie "$(fenetres)" 1 'Ouvrir KATCHI rouvre la fenêtre'
raccourci 'Quitter KATCHI'
sleep 3
kill -0 "$PID" 2>/dev/null && echec 'KATCHI n’a pas quitté' || echo 'ok : Quitter ferme vraiment KATCHI'
