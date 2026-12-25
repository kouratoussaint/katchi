#!/usr/bin/env bash
# Répond « oui » aux autorisations demandées pendant les essais sur émulateur,
# dès que l'application est installée.
# Une image et un son pour l'essai de la galerie.
# Le stockage n'est pas prêt dès le démarrage de l'émulateur.
for _ in $(seq 1 60); do
  adb push assets/branding/katchi_symbole.png /sdcard/Pictures/essai.png &&
    adb push assets/sons/arrive.wav /sdcard/Music/essai.wav && break
  sleep 2
done
adb shell content call --method scan_volume --uri content://media \
  --arg external_primary

# Une petite application en deux morceaux, comme celles du Play Store.
bash tool/creer_application_essai.sh

for _ in $(seq 1 300); do
  adb shell appops set com.fasosoft.katchi REQUEST_INSTALL_PACKAGES allow \
    > /dev/null 2>&1
  # Touche « Installer » dans la question posée par Android.
  if adb shell dumpsys activity activities 2> /dev/null |
    grep -q 'ResumedActivity.*packageinstaller'; then
    adb shell uiautomator dump /sdcard/ecran.xml > /dev/null 2>&1
    place=$(adb shell cat /sdcard/ecran.xml |
      grep -oE 'text="(Install|Update|Reinstall)"[^>]*bounds="[^"]*"' |
      grep -oE '\[[0-9]+,[0-9]+\]' | head -1 | tr -d '[]' | tr ',' ' ')
    [ -n "$place" ] && read -r x y <<< "$place" &&
      adb shell input tap $((x + 20)) $((y + 20))
  fi
  for permission in POST_NOTIFICATIONS NEARBY_WIFI_DEVICES BLUETOOTH_SCAN \
    BLUETOOTH_CONNECT BLUETOOTH_ADVERTISE READ_MEDIA_IMAGES READ_MEDIA_VIDEO \
    READ_MEDIA_AUDIO; do
    adb shell pm grant com.fasosoft.katchi "android.permission.$permission" \
      > /dev/null 2>&1
  done
  sleep 2
done
