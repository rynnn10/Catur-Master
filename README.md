# Catur Master

Game catur 3D untuk Android, dibuat dengan **Godot 4.7** dan bahasa **GDScript**. Dua bahasa (Indonesia dan Inggris), layar potret.

Unduh APK terbaru: https://github.com/rynnn10/Catur-Master/releases/latest/download/CaturMaster.apk

Main di browser (termasuk iPhone): https://rynnn10.github.io/Catur-Master/ . Versinya selalu sama dengan APK. Yang hanya ada di Android: mabar satu WiFi, update dari dalam game, dan kirim file APK. Buat akun di Profil > Akun supaya data yang sama terbuka di aplikasi, web, dan HP lain.

## Fitur

- **Lawan komputer**, 6 tingkat dari Pemula sampai Grandmaster.
- **2 pemain** di satu HP.
- **Mabar lewat internet** dengan kode room 5 angka, skor, dan papan peringkat.
- **Mabar satu WiFi** atau hotspot, tanpa internet (tanpa skor); room yang terbuka ditemukan otomatis.
- **Putar ulang** 1-3 langkah terakhir dalam pratinjau, atau langkah penentu sesudah selesai; daftar penonton mabar beserta profilnya.
- **Donasi** sukarela lewat [Saweria](https://saweria.co/rynnnn10): tombol hati di halaman utama.
- **Jam catur** opsional: tanpa waktu, 3+2, 10 menit, 15+10, atau 30 menit per pemain; di mabar server yang menghitung.
- **Berteman** memakai ID 8 karakter, dengan permintaan yang harus diterima; profil teman dan pemain di papan skor bisa dikunjungi.
- **Pesan dan emot** ke lawan, tampil di meja pertandingan.
- **Suasana meja**: dua pemain 3D duduk di kursi, meraih, mengangkat, dan meletakkan bidak dengan tangan berjari.
- **5 karakter** yang dipilih sebelum bertanding, kedua pemain selalu berbeda.
- **4 tempat main**: angkasa, ruang tamu, aula turnamen, taman.
- **Undian warna** dengan roda putar sebelum permainan, termasuk mabar.
- **Halaman utama** bisa digeser dan dicubit untuk memutar dan memperbesar meja.
- **Menonton** mabar orang lain saat room sudah penuh.
- **Profil**: nama, 18 avatar atau foto sendiri, daerah (negara, provinsi, kabupaten/kota, atau lokasi saat ini), 12 pencapaian.
- 8 tema papan, 5 lagu latar, efek suara, getar, 3 sudut kamera, urungkan langkah.
- Aturan lengkap: rokade, en passant, promosi, skakmat, pat, bidak tidak cukup, posisi terulang, 50 langkah.
- Update dari dalam aplikasi, memuat catatan semua versi yang terlewat.

## Unduh dan promosi

Pindai untuk mengunduh APK versi terbaru, atau bagikan [video promosinya](promosi/CaturMaster-promo.mp4). Keduanya dibuat ulang dengan `python promosi/buat.py`.

<img src="promosi/poster-unduh.png" width="300" alt="Poster dan QR unduh Catur Master">

## Cara bermain

1. Pilih mode di halaman utama.
2. Ketuk bidak, lalu titik hijau untuk jalan. Cincin merah berarti bisa dimakan.
3. Geser untuk memutar papan, cubit untuk memperbesar.

**Mabar internet:** Mabar > Buat room > Lewat internet, lalu kirim kodenya. Teman memilih Gabung room, mengetik kode, lalu Gabung lewat internet.

**Mabar satu WiFi:** sambungkan kedua HP ke WiFi yang sama (boleh hotspot salah satu HP). Pembuat room memilih Buat room > Satu WiFi, lalu muncul alamat seperti `192.168.43.1`. Lawan memilih Gabung room lalu mengetuk room yang muncul. Kalau tidak muncul, ketik alamat itu (atau angka terakhirnya saja), lalu Gabung satu WiFi. HP pembuat room harus tetap membuka game.

## Bahasa pemrograman

| Bagian | Bahasa | Berkas |
|---|---|---|
| Game Android | GDScript (Godot 4.7) | `godot/*.gd` |
| Efek judul berkilau | Shader Godot (mirip GLSL) | `godot/ui.gd` |
| Server mabar | JavaScript (Google Apps Script) | `server/Code.gs`, `rules.js` |
| Tes server | JavaScript (Node.js) | `test-server.js` |
| Build dan rilis | Shell (sh), PowerShell, Batch | `godot/bangun.sh`, `rilis.ps1`, `*.bat` |
| Versi web lama | HTML, CSS, JavaScript | berkas di folder utama |
| Versi Android lama (tidak dirilis lagi) | Java | `android/` |

## Cara kerja

| Berkas | Tugas |
|---|---|
| `godot/main.gd` | Alur permainan dan semua layar. Permainan disimpan sebagai daftar langkah; posisi dibangun ulang darinya. |
| `godot/chess.gd` | Aturan catur dan kecerdasan komputer (minimax dengan alpha-beta, berjalan di thread terpisah). |
| `godot/board.gd` | Papan dan bidak 3D yang dibentuk lewat kode, kamera, animasi langkah, konfeti. |
| `godot/ui.gd`, `widgets.gd`, `game_popup.gd` | Tombol, judul 3D, animasi pembuka, popup. |
| `godot/sfx.gd` | Musik dan efek suara; sebagian disintesis langsung dari nada. |
| `godot/online.gd` | Klien mabar: buat, gabung, tonton, lalu menanyakan keadaan tiap 2 detik. |
| `godot/lan.gd` | Server kecil di HP pembuat room untuk mabar satu WiFi (port 8642), protokolnya sama dengan server internet. |
| `godot/profile.gd` | Profil, foto, daerah, dan pencapaian. |
| `godot/friends.gd` | ID pemain, daftar teman, kunjungan profil, salinan profil di server, kode cadangan. |
| `godot/table.gd` | Meja, kursi, dan dua pemain 3D, gerak lengan dan jari. |
| `godot/scenery.gd` | Tempat main. |
| `godot/setup.gd` | Pilih karakter dan tempat, undian warna. |
| `godot/sfx/` | Suara kayu dan lonceng dari [Kenney](https://kenney.nl), lisensi CC0. |
| `godot/models/` | Model orang karya [Quaternius](https://quaternius.com), lisensi CC0. |
| `godot/fire.gd` | Sambungan Firebase untuk mengantar langkah dan pesan lebih cepat, lihat `server/FIREBASE.md`. |
| `godot/update.gd` | Memeriksa rilis GitHub, mengunduh APK, membuka pemasang Android, membagikan aplikasi. |
| `server/Code.gs` | Server internet: memeriksa sahnya tiap langkah dan menghitung skor, jadi HP pemain tidak bisa mengubah hasil. |

**Data pribadi.** Nama, avatar, foto profil (diperkecil 80x80), daerah, dan pencapaian disimpan di server (Google Apps Script) saat profil disimpan. Pemain lain yang tahu ID-mu, termasuk dari papan skor, bisa melihat profil itu. Bila Android tidak bisa memberi nama daerah, koordinat yang dibulatkan sekitar 1 km dikirim ke OpenStreetMap. Daftar provinsi dan kabupaten diambil dari [wilayah.id](https://wilayah.id). Lokasi hanya dibaca saat tombol lokasi ditekan, lalu diterjemahkan menjadi nama daerah oleh layanan Geocoder Android.

## Untuk pengembang

```sh
sh godot/bangun.sh siapkan     # sekali setelah clone
godot/MAIN.bat                 # main di laptop (MAIN.bat -e untuk editor)
SIMULASI-HP.bat                # dua "HP" di laptop: coba mabar dan pertemanan
node test-server.js            # tes server
godot --headless --path godot res://alat/uji.tscn   # tes alur (butuh internet)
sh godot/bangun.sh             # bangun APK
.\rilis.ps1                    # tes, bangun, push, terbitkan rilis
```

Server mabar dijelaskan di `server/PANDUAN.md`.
