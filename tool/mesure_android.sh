#!/usr/bin/env bash
# Mesure l'ancien et le nouveau moteur en alternance, sur le même émulateur.
for passe in 1 2 3; do
  for moteur in ancien nouveau nouveau-dart; do
    adb uninstall com.fasosoft.katchi >/dev/null 2>&1
    adb install "$moteur.apk" >/dev/null
    sleep 5
    adb logcat -c
    adb shell monkey -p com.fasosoft.katchi -c android.intent.category.LAUNCHER 1 >/dev/null
    for _ in $(seq 60); do
      sleep 3
      adb logcat -d | grep -q "MESURE fin" && break
    done
    adb logcat -d | grep -a "MESURE.*:" | sed "s/^.*MESURE/MESURE $moteur/"
  done
done
exit 0
