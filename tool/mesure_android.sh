#!/usr/bin/env bash
# Lance la mesure de vitesse dans l'émulateur et affiche ses résultats.
adb install build/app/outputs/flutter-apk/app-release.apk
adb logcat -c
adb shell monkey -p com.fasosoft.katchi -c android.intent.category.LAUNCHER 1 >/dev/null
for _ in $(seq 60); do
  sleep 5
  adb logcat -d | grep -q "MESURE fin" && break
done
adb logcat -d | grep "MESURE"
