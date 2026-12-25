# Masuk dengan Google untuk semua game

Satu web app Apps Script ("Login Game") dipakai semua game. Alamatnya ada di `alamat.js`.

## Sekali saja (pemilik)

1. Editor proyek "Login Game": pilih fungsi `izinkan`, tekan **Run**, lalu **Izinkan**.
2. [Google Cloud Console](https://console.cloud.google.com/): buat proyek, buka **Google Auth Platform**, isi nama aplikasi dan email, audiens **External**, lalu **Publish app**.
3. **Clients > Create client**, jenis **Web application**. Isi **Authorized redirect URIs** dengan alamat di `alamat.js`.
4. Editor proyek "Login Game": **Project Settings > Script Properties**, tambah `CLIENT_ID` dan `CLIENT_SECRET`. Jangan taruh di git atau chat.

## Menambahkan ke game lain

1. Salin `godot/google_login.gd`; panggil `open_page()`, minta pemain mengetik kode, lalu `claim(kode, ...)`.
2. Kirim `ticket` ke server game. Server memeriksanya seperti `googleUser()` di `server/Code.gs`, dengan `LOGIN_SECRET` yang sama (salin `rahasia.js` ke proyek server game itu).

Ubah pusat login: `clasp push --force`, lalu `clasp update-deployment <id> ` di folder ini. `rahasia.js` tidak ikut git; simpan cadangannya.
