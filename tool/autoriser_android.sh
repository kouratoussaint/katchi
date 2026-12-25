#!/usr/bin/env bash
# Répond « oui » aux autorisations demandées pendant les essais sur émulateur,
# dès que l'application est installée.
for _ in $(seq 1 300); do
  for permission in POST_NOTIFICATIONS NEARBY_WIFI_DEVICES BLUETOOTH_SCAN \
    BLUETOOTH_CONNECT BLUETOOTH_ADVERTISE; do
    adb shell pm grant com.fasosoft.katchi "android.permission.$permission" \
      > /dev/null 2>&1
  done
  sleep 2
done
