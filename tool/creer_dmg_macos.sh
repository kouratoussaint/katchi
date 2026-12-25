#!/bin/bash
# Crée l'image disque de KATCHI : l'application et un raccourci Applications.
# Usage : creer_dmg_macos.sh KATCHI.app KATCHI-macOS.dmg
set -euo pipefail
APP="$1"
DMG="$2"
DOSSIER="$(mktemp -d)"
ditto "$APP" "$DOSSIER/KATCHI.app"
ln -s /Applications "$DOSSIER/Applications"

# hdiutil échoue parfois si le système lit encore le volume : réessayer.
for essai in 1 2 3 4 5; do
  if hdiutil create -volname KATCHI -srcfolder "$DOSSIER" -fs HFS+ -format UDZO -ov "$DMG"; then break; fi
  [ "$essai" = 5 ] && exit 1
  sleep 5
done

# Contrôle : l'application contenue dans l'image est intacte.
hdiutil verify "$DMG"
VOLUME="$(mktemp -d)"
hdiutil attach "$DMG" -nobrowse -readonly -mountpoint "$VOLUME"
codesign --verify --deep --strict --verbose=2 "$VOLUME/KATCHI.app"
ls -la "$VOLUME"
hdiutil detach "$VOLUME" || hdiutil detach "$VOLUME" -force
