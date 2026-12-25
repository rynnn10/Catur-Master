#!/bin/sh
# Versi Godot: tes, lalu bangun APK ke godot/build/CaturMaster.apk (tidak memasang, tidak merilis).
#   sh godot/bangun.sh            siapkan berkas + tes + APK
#   sh godot/bangun.sh siapkan    hanya siapkan berkas (sekali setelah clone, sebelum buka di editor)
set -e
cd "$(dirname "$0")/.."
GODOT="${GODOT:-$HOME/Godot472/bin/Godot_v4.7.2-stable_win64_console.exe}"
mkdir -p godot/audio godot/build
cp *.mp3 *.wav godot/audio/
rm godot/audio/gerak.mp3
cp assets/icon-512.png godot/icon.png
cp android/res/raw/server.txt godot/data/
cp android/firebase.txt godot/data/ 2>/dev/null || true # opsional: pengantar kilat mabar
"$GODOT" --headless --path godot --import >godot/build/impor.log 2>&1
if grep "SCRIPT ERROR" godot/build/impor.log; then exit 1; fi # tes aturan tidak memuat skrip layar
[ "$1" = siapkan ] && exit 0
"$GODOT" --headless --path godot --script tests.gd | tee godot/build/tes.log
grep -q "^GAGAL: 0" godot/build/tes.log

# versi: <versionName manifest>.<jumlah commit sampai perubahan aplikasi terakhir>, versionCode 100+jumlah
BASE=$(sed -n 's/.*android:versionName="\([0-9.]*\)".*/\1/p' android/AndroidManifest.xml)
set -f # pola *.mp3 diteruskan ke git apa adanya
APP="godot android assets/icon-512.png *.mp3 *.wav"
LAST=$(git log -1 --format=%H -- $APP)
COUNT=$(git rev-list --count "$LAST")
VERSION="$BASE.$COUNT"
NOTES=$(git log -1 --format=%s "$LAST")
# sebelum 27570a0 yang dirilis aplikasi Java; commit Godot masa uji tidak masuk riwayat
HISTORY=$( { git log --format='%H|%ad|%s' --date=short 27570a0..HEAD -- $APP
  git log --format='%H|%ad|%s' --date=short fcd4bb6..27570a0 -- android assets/icon-512.png *.mp3 *.wav build-apk.sh; } |
  while IFS='|' read -r hash day subject; do
    printf '## %s.%s (%s)\n• %s\n\n' "$BASE" "$(git rev-list --count "$hash")" "$day" "${subject#*: }"
  done)
set +f

cp godot/project.godot godot/build/project.godot.asli
cp godot/export_presets.cfg godot/build/export_presets.cfg.asli
cp godot/data/riwayat.txt godot/build/riwayat.asli
trap 'cp godot/build/project.godot.asli godot/project.godot; cp godot/build/export_presets.cfg.asli godot/export_presets.cfg; cp godot/build/riwayat.asli godot/data/riwayat.txt' EXIT
NAME="${VERSI_UJI:-$VERSION}" # VERSI_UJI=2.2.7 untuk mencoba popup update
sed -i "s/^config\/version=.*/config\/version=\"$NAME\"/" godot/project.godot
sed -i "s/^version\/code=.*/version\/code=$((100 + COUNT))/; s/^version\/name=.*/version\/name=\"$NAME\"/" godot/export_presets.cfg
{ [ -z "$HISTORY" ] || printf '%s\n\n' "$HISTORY"; cat android/res/raw/riwayat.txt; } > godot/data/riwayat.txt
# ikut diunggah ke rilis
cp godot/data/riwayat.txt godot/build/riwayat.txt
echo "$VERSION" > godot/build/versi.txt
echo "${NOTES#*: }" > godot/build/catatan.txt

# kunci yang sama dengan aplikasi lama, supaya HP bisa update tanpa uninstall
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$(cygpath -m "$PWD/android/catur.keystore" 2>/dev/null || echo "$PWD/android/catur.keystore")"
export GODOT_ANDROID_KEYSTORE_RELEASE_USER=androiddebugkey
export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=android
rm -f godot/build/CaturMaster.apk
"$GODOT" --headless --path godot --export-release Android build/CaturMaster.apk
test -f godot/build/CaturMaster.apk
echo "APK jadi: godot/build/CaturMaster.apk (v$NAME)"

rm -rf godot/build/web
mkdir -p godot/build/web
"$GODOT" --headless --path godot --export-release Web build/web/index.html
test -f godot/build/web/index.pck
cp godot/privasi.html godot/google.html godot/build/web/
touch godot/build/web/.nojekyll
echo "Web jadi: godot/build/web (v$NAME)"

# Play Store: hanya di laptop yang punya kunci unggah
if [ -f android/play.keystore ]; then
  export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$(cygpath -m "$PWD/android/play.keystore" 2>/dev/null || echo "$PWD/android/play.keystore")"
  export GODOT_ANDROID_KEYSTORE_RELEASE_USER=upload
  export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$(cat android/play.keystore.sandi)"
  rm -f godot/build/CaturMaster-PlayStore.aab
  export GRADLE_OPTS="-Dorg.gradle.daemon=false" # daemon yang tertinggal menahan skrip ini
  "$GODOT" --headless --path godot --install-android-build-template --export-release Play build/CaturMaster-PlayStore.aab
  test -f godot/build/CaturMaster-PlayStore.aab
  rm -f CaturMaster-PlayStore-v*.aab
  cp godot/build/CaturMaster-PlayStore.aab "CaturMaster-PlayStore-v$NAME.aab"
  echo "Play jadi: CaturMaster-PlayStore-v$NAME.aab"
fi
