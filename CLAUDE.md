# Catur Master

Aplikasi catur Android native (`android/`, Java + OpenGL ES, tanpa Gradle) plus versi web lama di root.

## Aturan kirim update (permintaan pemilik, wajib diikuti)

Setiap selesai mengubah aplikasi Android, langsung kirim ke HP tanpa menunggu diminta:

1. Jalankan tes (`node test-server.js`, `sh build-apk.sh` yang menjalankan tes aturan catur).
2. Commit di branch `aplikasi-android`.
3. Jalankan `.\rilis.ps1`:
   - **HP tercolok USB:** dibangun dan langsung dipasang ke HP.
   - **HP tidak tercolok:** di-push; GitHub Actions merilis dan aplikasi di HP menampilkan popup update.

Hati-hati:
- Push yang mengubah file aplikasi merilis ke **semua pengguna**. Jangan kirim kalau tes atau build gagal.
- Judul commit tampil sebagai catatan update di HP: tulis dalam bahasa pengguna (`feat: ...` / `fix: ...`).
- Jangan commit `android/catur.keystore`; kalau hilang atau diganti, HP lain tidak bisa update.

## Server mabar

Google Apps Script, lihat `server/PANDUAN.md`. Setelah mengubah `server/Code.gs` atau `rules.js`: `sh server/pasang.sh`.
