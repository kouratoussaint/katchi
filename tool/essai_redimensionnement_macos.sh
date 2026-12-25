#!/bin/bash
# Ouvre l'application et alterne rapidement la taille de sa fenêtre, comme dans
# le plantage du 25/12/2026 (flutter/flutter#185394).
#
# Usage : essai_redimensionnement_macos.sh KATCHI.app
# L'essai échoue si l'application s'arrête. Le témoin, avec Impeller activé,
# est donné pour information : il montre si la machine reproduit le bug.
set -u
APP="$1"

essai() {
  local app="$1" nom="$2"
  open -n "$app" || return 1
  sleep 10
  local pid
  pid=$(pgrep -x KATCHI | head -1)
  if [ -z "$pid" ]; then echo "$nom : l'application ne démarre pas"; return 1; fi
  osascript <<'APPLESCRIPT'
tell application "System Events" to tell process "KATCHI"
  set frontmost to true
  repeat with i from 1 to 300
    set size of window 1 to {900 + (i mod 7) * 40, 640}
    set size of window 1 to {1000 + (i mod 5) * 30, 720}
    set size of window 1 to {900 + (i mod 7) * 40, 640}
  end repeat
  return "taille finale : " & (item 1 of (get size of window 1)) & " x " & (item 2 of (get size of window 1))
end tell
APPLESCRIPT
  local pilotage=$?
  sleep 3
  if ! kill -0 "$pid" 2>/dev/null; then echo "$nom : PLANTAGE"; return 1; fi
  kill "$pid"; sleep 2
  if [ $pilotage -ne 0 ]; then echo "$nom : fenêtre non pilotable"; return 2; fi
  echo "$nom : 900 redimensionnements, aucun plantage"
}

TEMOIN="$(mktemp -d)/KATCHI.app"
cp -R "$APP" "$TEMOIN"
/usr/libexec/PlistBuddy -c "Set :FLTEnableImpeller true" "$TEMOIN/Contents/Info.plist"
codesign --force --sign - --preserve-metadata=entitlements "$TEMOIN"
essai "$TEMOIN" "Témoin avec Impeller" || true

essai "$APP" "Version livrée"
