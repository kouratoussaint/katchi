#!/bin/bash
# Pour information : la version des vrais téléphones démarre-t-elle ici ?
# Seuls certains émulateurs la traduisent ; ailleurs, on ne conclut rien.
paquet=com.fasosoft.katchi
adb shell getprop ro.product.cpu.abilist
adb uninstall "$paquet" > /dev/null
adb install livree/app-release.apk || { echo "Version livrée : non essayée ici"; exit 0; }
adb logcat -c
adb shell monkey -p "$paquet" -c android.intent.category.LAUNCHER 1 > /dev/null
sleep 40
adb exec-out screencap -p > retour/version-livree.png
if adb shell pidof "$paquet"; then
  echo "Version livrée : démarre"
else
  echo "Version livrée : ne démarre pas ici"
  adb logcat -d -t 300 | grep -i "$paquet\|dlopen\|FATAL" | tail -20
fi
exit 0
