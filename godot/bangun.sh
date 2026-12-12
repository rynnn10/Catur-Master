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
"$GODOT" --headless --path godot --import >/dev/null 2>&1
[ "$1" = siapkan ] && exit 0
"$GODOT" --headless --path godot --script tests.gd | tee godot/build/tes.log
grep -q "^GAGAL: 0" godot/build/tes.log

# versi sama dengan aplikasi Java: <versionName manifest>.<jumlah commit>, versionCode 100+jumlah
BASE=$(sed -n 's/.*android:versionName="\([0-9.]*\)".*/\1/p' android/AndroidManifest.xml)
set -f
APP="android assets/icon-512.png *.mp3 *.wav build-apk.sh"
COUNT=$(git rev-list --count "$(git log -1 --format=%H -- $APP)")
set +f
cp godot/project.godot godot/build/project.godot.asli
cp godot/export_presets.cfg godot/build/export_presets.cfg.asli
cp godot/data/riwayat.txt godot/build/riwayat.asli
trap 'cp godot/build/project.godot.asli godot/project.godot; cp godot/build/export_presets.cfg.asli godot/export_presets.cfg; cp godot/build/riwayat.asli godot/data/riwayat.txt' EXIT
sed -i "s/^config\/version=.*/config\/version=\"$BASE.$COUNT\"/" godot/project.godot
sed -i "s/^version\/code=.*/version\/code=$((100 + COUNT))/; s/^version\/name=.*/version\/name=\"$BASE.$COUNT\"/" godot/export_presets.cfg
HISTORY=$(set -f; git log --format='%H|%ad|%s' --date=short fcd4bb6..HEAD -- $APP | while IFS='|' read -r hash day subject; do
  printf '## %s.%s (%s)\n• %s\n\n' "$BASE" "$(git rev-list --count "$hash")" "$day" "${subject#*: }"
done)
{ [ -z "$HISTORY" ] || printf '%s\n\n' "$HISTORY"; cat android/res/raw/riwayat.txt; } > godot/data/riwayat.txt

# kunci yang sama dengan aplikasi lama, supaya HP bisa update tanpa uninstall
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$(cygpath -m "$PWD/android/catur.keystore" 2>/dev/null || echo "$PWD/android/catur.keystore")"
export GODOT_ANDROID_KEYSTORE_RELEASE_USER=androiddebugkey
export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=android
rm -f godot/build/CaturMaster.apk
"$GODOT" --headless --path godot --export-release Android build/CaturMaster.apk
test -f godot/build/CaturMaster.apk
echo "APK jadi: godot/build/CaturMaster.apk (v$BASE.$COUNT)"
