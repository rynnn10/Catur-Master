# Server Mabar

Sudah terpasang sebagai proyek Google Apps Script **Catur Master Server**. URL-nya ada di
`android/res/raw/server.txt`.

## Mengubah server
Setelah mengubah `server/Code.gs` atau `rules.js`, jalankan di Git Bash:

    sh server/pasang.sh

Skrip itu menjalankan tes, mengirim kode, dan memperbarui deployment yang sama (URL tetap).
Butuh `clasp login` sekali per PC.

## Data
- Skor tersimpan di Script Properties proyek. Hapus properti `p:...` di Project Settings untuk mereset.
- Room hilang sendiri setelah 6 jam.

## Mematikan server
Buka proyek di https://script.google.com, lalu Deploy > Manage deployments > Archive.

## Memasang dari nol (akun lain)
Hapus `server/.clasp.json` dan kosongkan `android/res/raw/server.txt`, lalu:

    cd server && clasp create-script --type standalone --title "Catur Master Server"
    git checkout appsscript.json && cd .. && sh server/pasang.sh

Salin ID deployment yang tampil menjadi `https://script.google.com/macros/s/ID/exec` ke `server.txt`.
