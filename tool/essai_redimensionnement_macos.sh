#!/bin/bash
# Ouvre l'application et alterne la taille de sa fenêtre, comme dans le
# plantage du 25/12/2026 (flutter/flutter#185394).
#
# Usage : essai_redimensionnement_macos.sh KATCHI.app [temoin]
# Avec « temoin », réactive Impeller sur une copie : l'arrêt de cette copie
# montre que la machine reproduit bien le bug.
set -u
APP="$1"
NOM="Version livrée"
if [ "${2:-}" = "temoin" ]; then
  NOM="Témoin avec Impeller"
  COPIE="$(mktemp -d)/KATCHI.app"
  cp -R "$APP" "$COPIE"
  /usr/libexec/PlistBuddy -c "Set :FLTEnableImpeller true" "$COPIE/Contents/Info.plist"
  codesign --force --sign - --preserve-metadata=entitlements "$COPIE"
  APP="$COPIE"
fi

open -n "$APP" || exit 1
sleep 10
PID=$(pgrep -x KATCHI | head -1)
if [ -z "$PID" ]; then echo "$NOM : l'application ne démarre pas"; exit 1; fi

osascript <<'APPLESCRIPT'
tell application "System Events" to tell process "KATCHI"
  set frontmost to true
  repeat with i from 1 to 100
    set size of window 1 to {900 + (i mod 7) * 40, 640}
    set size of window 1 to {1000 + (i mod 5) * 30, 720}
    set size of window 1 to {900 + (i mod 7) * 40, 640}
    delay 0.05
  end repeat
  set finalSize to size of window 1
  return "taille finale : " & (item 1 of finalSize) & " x " & (item 2 of finalSize)
end tell
APPLESCRIPT
PILOTAGE=$?
sleep 3
if ! kill -0 "$PID" 2>/dev/null; then echo "$NOM : PLANTAGE"; exit 1; fi
kill "$PID"
if [ $PILOTAGE -ne 0 ]; then echo "$NOM : fenêtre non pilotable"; exit 2; fi
echo "$NOM : 300 redimensionnements, aucun plantage"
