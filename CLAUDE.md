# Catur Master

Aplikasi catur Android native (`android/`, Java + OpenGL ES, tanpa Gradle) plus versi web lama di root.

## Aturan kirim update (permintaan pemilik, wajib diikuti)

Setiap selesai mengubah apa pun, **selalu commit dan push** tanpa menunggu diminta:

1. Jalankan tes (`node test-server.js`, `sh build-apk.sh` yang menjalankan tes aturan catur).
2. Commit di branch `aplikasi-android`.
3. Jalankan `.\rilis.ps1`:
   - **Selalu di-push**; kalau file aplikasi berubah, GitHub Actions merilis dan aplikasi di HP menampilkan popup update.
   - **HP tercolok USB:** selain di-push, juga dibangun dan langsung dipasang ke HP itu.

Hati-hati:
- Push yang mengubah file aplikasi merilis ke **semua pengguna**. Jangan kirim kalau tes atau build gagal.
- Judul commit tampil sebagai catatan update di HP: tulis dalam bahasa pengguna (`feat: ...` / `fix: ...`).
- Jangan commit `android/catur.keystore`; kalau hilang atau diganti, HP lain tidak bisa update.

## Versi Godot (`godot/`)

Port aplikasi ke Godot 4.7 supaya bisa dijalankan dan di-debug di laptop tanpa HP. **Belum dirilis**: yang sampai ke pengguna masih `android/`. Perubahan fitur perlu diterapkan di keduanya sampai pemilik memindahkan rilis.

- Pertama kali setelah clone: `sh godot/bangun.sh siapkan`. Main: `godot/MAIN.bat` (editor: `MAIN.bat -e`).
- Coba mabar: `godot/SIMULASI-HP.bat` (dua "HP" di laptop, server asli).
- Uji di HP: `sh godot/bangun.sh && adb install -r godot/build/CaturMaster.apk` (nomor versi sama dengan versi Java; `rilis.ps1` menimpanya lagi dengan versi Java).
- Tes: `sh godot/bangun.sh` (aturan + APK), `godot --headless --path godot res://alat/uji.tscn` (alur + mabar, butuh internet).
- Tangkapan layar: `godot --path godot res://alat/foto.tscn -- <folder>`.

## Server mabar

Google Apps Script, lihat `server/PANDUAN.md`. Setelah mengubah `server/Code.gs` atau `rules.js`: `sh server/pasang.sh`.
