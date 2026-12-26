#!/usr/bin/env bash
# Fabrique et installe sur l'émulateur une application vide en deux morceaux,
# pour vérifier le partage d'applications. Sa clé ne vit que le temps de
# l'essai.
set -euo pipefail

outils=$(ls -d "$ANDROID_HOME"/build-tools/* | sort -V | tail -1)
plateforme=$(ls -d "$ANDROID_HOME"/platforms/android-* | sort -V | tail -1)
travail=$(mktemp -d)
mkdir -p "$travail/res/drawable"
cp assets/branding/katchi_symbole.png "$travail/res/drawable/icone.png"

cat > "$travail/base.xml" << 'XML'
<manifest xmlns:android="http://schemas.android.com/apk/res/android"
    package="com.fasosoft.essai" android:versionCode="1" android:versionName="1">
  <uses-sdk android:minSdkVersion="24" android:targetSdkVersion="34" />
  <application android:label="Essai KATCHI" android:icon="@drawable/icone"
      android:hasCode="false">
    <activity android:name="android.app.Activity" android:exported="true">
      <intent-filter>
        <action android:name="android.intent.action.MAIN" />
        <category android:name="android.intent.category.LAUNCHER" />
      </intent-filter>
    </activity>
  </application>
</manifest>
XML
cat > "$travail/morceau.xml" << 'XML'
<manifest xmlns:android="http://schemas.android.com/apk/res/android"
    package="com.fasosoft.essai" split="config.fr" android:versionCode="1">
  <uses-sdk android:minSdkVersion="24" android:targetSdkVersion="34" />
  <application android:hasCode="false" />
</manifest>
XML

"$outils/aapt2" compile --dir "$travail/res" -o "$travail/res.zip"
"$outils/aapt2" link -I "$plateforme/android.jar" \
  --manifest "$travail/base.xml" -o "$travail/base.apk" "$travail/res.zip"
"$outils/aapt2" link -I "$plateforme/android.jar" \
  --manifest "$travail/morceau.xml" -o "$travail/morceau.apk"

keytool -genkeypair -keystore "$travail/cle" -storepass essaiessai \
  -alias essai -keyalg RSA -dname CN=essai > /dev/null 2>&1
for apk in base morceau; do
  "$outils/zipalign" 4 "$travail/$apk.apk" "$travail/$apk-pret.apk"
  "$outils/apksigner" sign --ks "$travail/cle" --ks-pass pass:essaiessai \
    "$travail/$apk-pret.apk"
done
adb install-multiple "$travail/base-pret.apk" "$travail/morceau-pret.apk"
rm -rf "$travail"
