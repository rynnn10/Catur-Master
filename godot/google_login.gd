extends RefCounted
# "Masuk dengan Google", cara yang sama dengan Momo Games dan Nusapoli: game membuka halaman login di browser,
# pemain mencocokkan kode 4 huruf, lalu game menanyai server game sampai login selesai.
# Game lain: salin berkas ini dan google.html, ganti GAME, dan salin googlePut/account_google dari server/Code.gs.

const PAGE := "https://rynnn10.github.io/Catur-Master/google.html"
const GAME := "catur"


# Rahasia sekali pakai: tetap di game. Yang dikirim ke halaman login hanya sidiknya (n).
static func secret() -> String:
	return Crypto.new().generate_random_bytes(16).hex_encode()


# Kode yang ditampilkan di game dan di halaman login (mencegah tautan login kiriman orang lain).
static func match_code(s: String) -> String:
	return s.sha256_text().left(4).to_upper()


static func url(s: String) -> String:
	return "%s#game=%s&n=%s" % [PAGE, GAME, s.sha256_text()]
