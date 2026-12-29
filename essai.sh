p=com.fasosoft.katchi
for v in ancienne nouvelle; do for abi in arm64-v8a armeabi-v7a; do
  adb uninstall $p >/dev/null 2>&1
  adb install --abi $abi $v/app-release.apk >/dev/null 2>&1 || { echo "RES $v $abi : non installable"; continue; }
  adb logcat -c; adb shell monkey -p $p -c android.intent.category.LAUNCHER 1 >/dev/null; sleep 30
  if adb shell pidof $p >/dev/null; then echo "RES $v $abi : demarre"; else echo "RES $v $abi : arret"; adb logcat -d | grep "Fatal signal\|DEBUG.*#0[0-3]" | head -5 | sed 's/^/RES /'; fi
done; done
exit 0
