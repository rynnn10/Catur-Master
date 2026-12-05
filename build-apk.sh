#!/bin/sh
# Bangun aplikasi Android native tanpa Gradle, lalu pasang ke HP kalau ada. Jalankan di Git Bash: sh build-apk.sh
set -e
cd "$(dirname "$0")"
SDK="${ANDROID_SDK:-$(cygpath -m "$LOCALAPPDATA")/Android/Sdk}"
BT="$SDK/build-tools/35.0.0"
JAR="$SDK/platforms/android-34/android.jar"
OUT=android/build
# Kunci tanda tangan. HARUS sama selamanya, kalau beda HP lain menolak update. Cadangkan berkas ini.
KEY=android/catur.keystore
OLD_KEY="$(cygpath -m "$USERPROFILE")/.android/debug.keystore"

rm -rf "$OUT"
mkdir -p "$OUT/res/drawable" "$OUT/res/raw" "$OUT/gen" "$OUT/classes" "$OUT/test"

# tes aturan catur di PC sebelum membangun
javac -nowarn -d "$OUT/test" android/src/Chess.java android/src/Version.java android/ChessTest.java
java -cp "$OUT/test" com.riyan.caturmaster.ChessTest

cp android/res/drawable/*.xml "$OUT/res/drawable/"
cp assets/icon-512.png "$OUT/res/drawable/icon.png"
cp *.mp3 *.wav android/res/raw/*.txt "$OUT/res/raw/"
rm "$OUT/res/raw/gerak.mp3"

"$BT/aapt2" compile --dir "$OUT/res" -o "$OUT/res.zip"
"$BT/aapt2" link -o "$OUT/base.apk" -I "$JAR" --manifest android/AndroidManifest.xml --java "$OUT/gen" "$OUT/res.zip"
javac -nowarn -encoding UTF-8 --release 8 -classpath "$JAR" -d "$OUT/classes" android/src/*.java $(find "$OUT/gen" -name R.java)
java -cp "$BT/lib/d8.jar" com.android.tools.r8.D8 --release --min-api 24 --lib "$JAR" --output "$OUT" $(find "$OUT/classes" -name '*.class')
jar uf "$OUT/base.apk" -C "$OUT" classes.dex
"$BT/zipalign" -f -p 4 "$OUT/base.apk" "$OUT/aligned.apk"

if [ ! -f "$KEY" ] && [ -f "$OLD_KEY" ]; then cp "$OLD_KEY" "$KEY"; fi
if [ ! -f "$KEY" ]; then
  keytool -genkeypair -keystore "$KEY" -storepass android -keypass android -alias androiddebugkey \
    -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US"
fi
java -jar "$BT/lib/apksigner.jar" sign --ks "$KEY" --ks-pass pass:android --out CaturMaster.apk "$OUT/aligned.apk"
echo "APK jadi: CaturMaster.apk"

# pasang ke semua HP yang tercolok USB (emulator tidak dihitung)
if [ -z "$NO_INSTALL" ]; then
  for serial in $(adb devices | tr -d '\r' | awk '$2 == "device" && $1 !~ /^emulator-/ {print $1}'); do
    adb -s "$serial" install -r CaturMaster.apk
    adb -s "$serial" shell am start -n com.riyan.caturmaster/.MainActivity
  done
fi
