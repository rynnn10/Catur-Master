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

## Server mabar

Google Apps Script, lihat `server/PANDUAN.md`. Setelah mengubah `server/Code.gs` atau `rules.js`: `sh server/pasang.sh`.
