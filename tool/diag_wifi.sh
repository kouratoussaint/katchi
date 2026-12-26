(for _ in $(seq 1 400); do
  adb shell pm grant com.fasosoft.katchi android.permission.NEARBY_WIFI_DEVICES >/dev/null 2>&1
  adb shell pm grant com.fasosoft.katchi android.permission.POST_NOTIFICATIONS >/dev/null 2>&1
  echo "ETAT $(date -u +%T) $(adb shell "ip -o -4 addr | grep -v ' lo ' | tr -s ' ' | cut -d' ' -f2-4 | tr '\n' ';'; dumpsys wifi | grep -iE 'mSoftApState|mWifiApState|mLohsState|curState=Started|ActiveModeManagers|LocalOnlyHotspot' | head -6 | tr '\n' '|'" 2>/dev/null)"
  sleep 3
done) &
flutter test integration_test/wifi_test.dart -d emulator-5554 --reporter expanded
