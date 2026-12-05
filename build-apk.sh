#!/bin/sh
# Bangun aplikasi Android native tanpa Gradle, lalu pasang ke HP kalau ada. Jalankan di Git Bash: sh build-apk.sh
set -e
cd "$(dirname "$0")"
if command -v cygpath >/dev/null 2>&1; then # Windows (Git Bash)
  SDK="${ANDROID_SDK:-$(cygpath -m "$LOCALAPPDATA")/Android/Sdk}"
  OLD_KEY="$(cygpath -m "$USERPROFILE")/.android/debug.keystore"
else # Linux (GitHub Actions)
  SDK="${ANDROID_SDK:-$ANDROID_HOME}"
  OLD_KEY="$HOME/.android/debug.keystore"
fi
BT="$SDK/build-tools/35.0.0"
JAR="$SDK/platforms/android-34/android.jar"
OUT=android/build
# Kunci tanda tangan. HARUS sama selamanya, kalau beda HP lain menolak update. Cadangkan berkas ini.
KEY=android/catur.keystore

# versi otomatis, sama di PC dan GitHub: <versionName di manifest>.<jumlah commit sampai perubahan aplikasi terakhir>
APP="android assets/icon-512.png *.mp3 *.wav build-apk.sh"
BASE=$(sed -n 's/.*android:versionName="\([0-9.]*\)".*/\1/p' android/AndroidManifest.xml)
set -f # pola *.mp3 diteruskan ke git apa adanya
COUNT=$(git rev-list --count "$(git log -1 --format=%H -- $APP)")
VERSION="$BASE.$COUNT"
HISTORY=$(git log --format='%H|%ad|%s' --date=short fcd4bb6..HEAD -- $APP | while IFS='|' read -r hash day subject; do
  printf '## %s.%s (%s)\n• %s\n\n' "$BASE" "$(git rev-list --count "$hash")" "$day" "${subject#*: }"
done)
NOTES=$(git log -1 --format=%s -- $APP)
set +f

rm -rf "$OUT"
mkdir -p "$OUT/res/drawable" "$OUT/res/raw" "$OUT/gen" "$OUT/classes" "$OUT/test"

# tes aturan catur di PC sebelum membangun
javac -nowarn -d "$OUT/test" android/src/Chess.java android/src/Version.java android/ChessTest.java
java -cp "$OUT/test" com.riyan.caturmaster.ChessTest

cp android/res/drawable/*.xml "$OUT/res/drawable/"
cp assets/icon-512.png "$OUT/res/drawable/icon.png"
cp *.mp3 *.wav android/res/raw/*.txt "$OUT/res/raw/"
rm "$OUT/res/raw/gerak.mp3"
{ [ -z "$HISTORY" ] || printf '%s\n\n' "$HISTORY"; cat android/res/raw/riwayat.txt; } > "$OUT/res/raw/riwayat.txt"
sed "s/android:versionCode=\"[0-9]*\"/android:versionCode=\"$((100 + COUNT))\"/; s/android:versionName=\"[0-9.]*\"/android:versionName=\"$VERSION\"/" android/AndroidManifest.xml > "$OUT/AndroidManifest.xml"
echo "$VERSION" > "$OUT/versi.txt"
echo "${NOTES#*: }" > "$OUT/catatan.txt"

"$BT/aapt2" compile --dir "$OUT/res" -o "$OUT/res.zip"
"$BT/aapt2" link -o "$OUT/base.apk" -I "$JAR" --manifest "$OUT/AndroidManifest.xml" --java "$OUT/gen" "$OUT/res.zip"
javac -nowarn -encoding UTF-8 --release 8 -classpath "$JAR" -d "$OUT/classes" android/src/*.java $(find "$OUT/gen" -name R.java)
java -cp "$BT/lib/d8.jar" com.android.tools.r8.D8 --release --min-api 24 --lib "$JAR" --output "$OUT" $(find "$OUT/classes" -name '*.class')
jar uf "$OUT/base.apk" -C "$OUT" classes.dex
"$BT/zipalign" -f -p 4 "$OUT/base.apk" "$OUT/aligned.apk"

if [ ! -f "$KEY" ] && [ -f "$OLD_KEY" ]; then cp "$OLD_KEY" "$KEY"; fi
if [ ! -f "$KEY" ] && [ -n "$CI" ]; then echo "Kunci tanda tangan tidak ada: batal." >&2; exit 1; fi
if [ ! -f "$KEY" ]; then
  keytool -genkeypair -keystore "$KEY" -storepass android -keypass android -alias androiddebugkey \
    -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US"
fi
java -jar "$BT/lib/apksigner.jar" sign --ks "$KEY" --ks-pass pass:android --out CaturMaster.apk "$OUT/aligned.apk"
echo "APK jadi: CaturMaster.apk (v$VERSION)"

# pasang ke semua HP yang tercolok USB (emulator tidak dihitung)
if [ -z "$NO_INSTALL" ]; then
  for serial in $(adb devices | tr -d '\r' | awk '$2 == "device" && $1 !~ /^emulator-/ {print $1}'); do
    adb -s "$serial" install -r CaturMaster.apk
    adb -s "$serial" shell am start -n com.riyan.caturmaster/.MainActivity
  done
fi
