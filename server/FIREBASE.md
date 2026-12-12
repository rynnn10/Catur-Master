# Pengantar kilat mabar: Firebase

Langkah dan pesan di room internet dikirim juga lewat Firebase Realtime Database yang sama dengan
Monopoli, di cabang terpisah `catur/`. Server Apps Script tetap penentu aturan, skor, dan teman.
Selama aturan di bawah belum dipasang, mabar berjalan seperti biasa lewat Apps Script saja.

## Memasang (sekali saja)

1. Buka <https://console.firebase.google.com>, pilih proyek yang dipakai Monopoli.
2. **Build > Realtime Database > Rules**.
3. **Salin dulu isi aturan yang sekarang** ke Notepad, sebagai cadangan.
4. Pastikan cadanganmu memang hanya berisi `rooms` seperti di bawah. Kalau ada cabang lain,
   jangan timpa: tambahkan saja blok `"catur"` di dalam `"rules"`.
5. Ganti dengan:

```json
{"rules": {
  "rooms": {"$code": {
    ".read": "$code.matches(/^[0-9]{6}$/)", ".write": "$code.matches(/^[0-9]{6}$/)",
    "host": {".validate": "newData.isString()"}, "ver": {".validate": "newData.isNumber()"},
    "state": {".validate": "newData.isString() && newData.val().length < 20000"},
    "acts": {"$id": {".validate": "newData.child('m').isString() && newData.child('m').val().length < 3000"}},
    "$other": {".validate": false}}},
  "catur": {"$code": {
    ".read": "$code.matches(/^[0-9]{5}$/)", ".write": "$code.matches(/^[0-9]{5}$/)",
    "m": {"$k": {".validate": "newData.isNumber()"}},
    "c": {"$k": {".validate": "newData.isString() && newData.val().length < 90"}},
    "$other": {".validate": false}}}
}}
```

6. Tekan **Publish**.
7. Uji Monopoli sebentar (buat room online), lalu uji mabar Catur.

Kalau Monopoli bermasalah: tempel lagi cadangan dari langkah 3, lalu Publish.

## Alamat database

Ada di `android/firebase.txt` (satu baris, tanpa `https://`), tidak masuk git. Laptop lain yang
ingin merilis harus membuat berkas ini. Menghapusnya mematikan pengantar kilat.

## Batas

- Kuota paket gratis dibagi dengan Monopoli: 100 sambungan bersamaan, 10 GB unduhan per bulan.
- Siapa pun yang tahu kode room bisa menulis di cabang room itu. Langkah tetap diperiksa di HP
  dan di server, tapi pesan palsu secara teknis mungkin.
