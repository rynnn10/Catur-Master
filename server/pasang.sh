#!/bin/sh
# Kirim ulang server mabar ke Google Apps Script. Jalankan: sh server/pasang.sh
# URL web app tetap sama karena deployment lama yang diperbarui.
set -e
cd "$(dirname "$0")"
node ../test-server.js
cp ../rules.js Rules.js # aturan catur satu sumber: salinan ini tidak disimpan di git
cp ../login/rahasia.js Rahasia.js # kunci tiket login Google, tidak di git
clasp push --force
URL=$(tr -d '\r\n' < ../android/res/raw/server.txt)
ID=$(echo "$URL" | sed -n 's|.*/macros/s/\([^/]*\)/exec.*|\1|p')
if [ -n "$ID" ]; then
  clasp update-deployment "$ID" --description "Catur Master"
else
  clasp create-deployment --description "Catur Master"
fi
