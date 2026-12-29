# Catur Master

Game catur Godot 4.7 (`godot/`) untuk Android, plus versi web lama di root. `android/` (Java) sudah tidak dirilis; masih dipakai untuk kunci tanda tangan, nomor versi dasar, riwayat lama, dan alamat server.

## Aturan kirim update (permintaan pemilik, wajib diikuti)

Setiap selesai mengubah apa pun, **selalu commit dan push** tanpa menunggu diminta:

1. Jalankan tes (`node test-server.js`, `godot --headless --path godot res://alat/uji.tscn`; tes aturan catur jalan di dalam `bangun.sh`).
2. Commit di branch `aplikasi-android`.
3. Jalankan `.\rilis.ps1`:
   - Tes, bangun APK Godot, push, lalu terbitkan rilis GitHub dari laptop ini; aplikasi di HP lain menampilkan popup update berisi semua versi yang terlewat.
   - **HP tercolok USB:** juga langsung dipasang ke HP itu.

Hati-hati:
- Push yang mengubah file aplikasi merilis ke **semua pengguna**. Jangan kirim kalau tes atau build gagal.
- Judul commit tampil sebagai catatan update di HP: tulis dalam bahasa pengguna (`feat: ...` / `fix: ...`), beberapa hal dipisah koma, tanpa tanda kurung.
- Jangan commit `android/catur.keystore`; kalau hilang atau diganti, HP lain tidak bisa update.

## Versi web

`bangun.sh` juga mengekspor `godot/build/web` (perlu template ekspor web Godot), `rilis.ps1` menimpanya ke cabang `gh-pages`. Yang tidak ada di browser dijaga `OS.has_feature("web")`.

## Versi Play Store

`bangun.sh` juga membuat `CaturMaster-PlayStore-v<versi>.aab` di folder utama (hanya bila `android/play.keystore` ada; unggah ke Play Console dilakukan pemilik). Fitur `play`: tanpa donasi, update sendiri, dan izin pasang APK. Jangan commit `android/play.keystore*`. `rilis.ps1 -TanpaHP` bila tidak ingin memasang ke HP.

## Godot (`godot/`)

- Pertama kali setelah clone: `sh godot/bangun.sh siapkan`. Main: `godot/MAIN.bat` (editor: `MAIN.bat -e`).
- Coba mabar: `SIMULASI-HP.bat` (dua "HP" di laptop, server asli).
- Build saja: `sh godot/bangun.sh`. Coba popup update di HP: `VERSI_UJI=2.2.7 sh godot/bangun.sh` lalu `adb install -r`.
- Tangkapan layar: `godot --path godot res://alat/foto.tscn -- <folder>`.

## Server mabar

Google Apps Script, lihat `server/PANDUAN.md`. Setelah mengubah `server/Code.gs` atau `rules.js`: `sh server/pasang.sh`.

## Aturan global (berlaku di proyek ini)
Baca `C:\Users\ACER\.claude\CLAUDE.md`: antrean build, nomor versi + CHANGELOG, dan rilis APK.
Rilis: tanya sekali; sesudah disetujui (ya/acc) atau disuruh, langsung rilis tanpa tanya lagi.
