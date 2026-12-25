extends Node
# Akun: nama pengguna + sandi di server, supaya data yang sama bisa dipakai di APK, web, dan HP lain.

const GoogleLogin := preload("res://google_login.gd")
const SYNCED := ["nama", "avatar", "negara", "provinsi", "kode_provinsi", "kota", "theme", "karakter", "stat"]
const PRIVACY := "https://rynnn10.github.io/Catur-Master/privasi.html"

var game # main.gd
var google := GoogleLogin.new()
var applying := false # sedang menulis data dari server: jangan dianggap perubahan baru


func user() -> String:
	return str(game.pref("akun", ""))


static func explain(code: String) -> String:
	match code:
		"user":
			return UI.s("Nama pengguna 3-20 huruf kecil, angka, titik, atau garis bawah.", "Username: 3-20 lowercase letters, digits, dot or underscore.")
		"short":
			return UI.s("Sandi minimal 8 karakter.", "Password needs at least 8 characters.")
		"taken":
			return UI.s("Nama pengguna sudah dipakai.", "That username is taken.")
		"linked":
			return UI.s("Data HP ini sudah punya akun. Pakai Masuk.", "This data already has an account. Sign in instead.")
		"login":
			return UI.s("Nama pengguna atau sandi salah.", "Wrong username or password.")
		"wait":
			return UI.s("Terlalu banyak percobaan. Tunggu 15 menit.", "Too many attempts. Wait 15 minutes.")
		"kode":
			return UI.s("Kode salah. Lihat lagi halaman Google tadi.", "Wrong code. Check the Google page again.")
		"expired":
			return UI.s("Belum masuk di halaman Google, atau sudah lebih dari 10 menit.", "Not signed in on the Google page yet, or more than 10 minutes passed.")
		"ticket":
			return UI.s("Login Google tidak sah. Ulangi.", "Google sign-in was rejected. Try again.")
		"network":
			return UI.s("Server tidak bisa dihubungi. Periksa internet.", "Cannot reach the server. Check your internet.")
	return UI.s("Server menolak: ", "Server refused: ") + code


# data yang dikirim ke server
func data() -> Dictionary:
	var out := {"t": int(game.pref("akun_t", 0))}
	for key in SYNCED:
		var value = game.pref(key, null)
		if value != null:
			out[key] = value
	return out


# data gabungan dari server dipasang di perangkat ini
func apply(saved: Dictionary, photo := "") -> void:
	applying = true
	for key in SYNCED:
		if not saved.has(key):
			continue
		var value = saved[key]
		if key == "stat":
			var stats := {}
			for k in value:
				stats[k] = maxi(int(value[k]), game.profile.stat(k))
			value = stats
		elif key in ["avatar", "theme", "karakter"]:
			value = int(value)
		game.set_pref(key, value)
	game.set_pref("akun_t", int(saved.get("t", 0)))
	var bytes := Marshalls.base64_to_raw(photo) if photo != "" else PackedByteArray()
	if not bytes.is_empty() and not FileAccess.file_exists(game.profile.PHOTO):
		var image := Image.new()
		if image.load_jpg_from_buffer(bytes) == OK:
			image.save_png(game.profile.PHOTO)
	applying = false
	game.profile._fill_chip()


# gabungkan dengan server; done(kode_galat), "" berarti berhasil
func sync(done := Callable()) -> void:
	if user() == "":
		return
	var sent := data()
	game.online.api("account_sync", {"data": JSON.stringify(sent)}, func(reply):
		var error := "" if reply.get("ok", false) else str(reply.get("error", "network"))
		if error == "" and int(game.pref("akun_t", 0)) == sent.t: # diubah saat menunggu: kirim lagi lain kali
			game.set_pref("id_teman", str(reply.get("code", "")))
			apply(reply.get("data", {}), str(reply.get("foto", "")))
		elif error == "login": # akun sudah dihapus dari perangkat lain
			game.set_pref("akun", null)
		if done.is_valid():
			done.call(error))


func _ready() -> void:
	add_child(google)


# tombol Google hanya muncul kalau pusat login sudah disiapkan
func _google_button(parent: Node, text: String) -> void:
	var holder := UI.column(parent, 0)
	google.ready_check(func(ready: bool):
		if ready and is_instance_valid(holder):
			_button(holder, text, Color("1a73e8"), _google_start))


func _google_start() -> void:
	google.open_page()
	var p := GamePopup.new("Google", "globe", Color("1a73e8"))
	p.instant = true
	p.message(UI.s("Pilih akun Google di halaman yang terbuka, lalu ketik kode 6 angka yang tampil di sana.", "Pick your Google account on the page that opened, then type the 6-digit code shown there."))
	var field: LineEdit = game.online._field(UI.s("Kode 6 angka", "6-digit code"), "", 6)
	field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.body.add_child(field)
	p.add_button(UI.s("Lanjutkan", "Continue"), UI.GREEN, func():
		game.hint(UI.s("Memeriksa kode…", "Checking the code…"))
		google.claim(field.text.strip_edges(), func(reply):
			if reply.get("ok", false):
				_google_finish(str(reply.ticket))
			else:
				game.hint(explain(str(reply.get("error", "network"))))))
	p.button(UI.s("Buka halaman lagi", "Open the page again"), UI.SKY, _google_start)
	p.button(UI.s("Batal", "Cancel"), UI.GREY, open)
	game.show_popup(p)


func _google_finish(ticket: String) -> void:
	game.online.api("account_google", {"ticket": ticket}, func(reply):
		if not reply.get("ok", false):
			game.hint(explain(str(reply.get("error", "network"))))
			return
		var fresh: bool = reply.get("fresh", false)
		if fresh: # akun Google ini sudah punya data: perangkat ini memakai data itu
			_forget()
			game.set_pref("pemain", str(reply.id))
		else:
			game.set_pref("foto_kirim", true)
		game.set_pref("akun", str(reply.user))
		game.set_pref("akun_t", 0 if fresh else int(Time.get_unix_time_from_system()))
		_animate(not fresh))


func open() -> void:
	var p := GamePopup.new(UI.s("Akun", "Account"), "users", UI.TEAL)
	p.instant = is_instance_valid(game.popup)
	if user() == "":
		UI.label(p.body, UI.s("Cadangkan data permainan lalu buka di APK, web, atau HP lain: profil, pencapaian, skor, dan teman.", "Back up your data and use it in the app, on the web or another phone: profile, achievements, score and friends."), 13, UI.TEXT)
		_google_button(p.body, UI.s("Masuk dengan Google", "Sign in with Google"))
		var name: LineEdit = game.online._field(UI.s("Nama pengguna", "Username"), "", 20)
		var password: LineEdit = game.online._field(UI.s("Sandi (min. 8)", "Password (min. 8)"), "", 64)
		password.secret = true
		p.body.add_child(name)
		p.body.add_child(password)
		_button(p.body, UI.s("Daftar & cadangkan", "Register & back up"), UI.GREEN, func(): _enter("account_register", name.text, password.text))
		_button(p.body, UI.s("Masuk & pulihkan", "Sign in & restore"), UI.SKY, func(): _enter("account_login", name.text, password.text))
		UI.label(p.body, UI.s("Masuk akan memakai data akun di HP ini. Sandi yang lupa tidak bisa dikembalikan.", "Signing in uses the account's data on this device. A forgotten password cannot be recovered."), 12, UI.GOLD)
	else:
		var box := UI.section(p.body, "check", UI.s("Masuk sebagai", "Signed in as"), UI.GREEN)
		UI.shiny(box, UI.s("Akun Google", "Google account") if user().begins_with("g:") else user(), 26)
		UI.label(box, UI.s("Data disamakan otomatis antar perangkat.", "Your data is synced across devices automatically."), 12, UI.TEXT)
		_button(p.body, UI.s("Sinkronkan sekarang", "Sync now"), UI.GREEN, func(): _animate(true))
		if not user().begins_with("g:"):
			_google_button(p.body, UI.s("Sambungkan ke Google", "Link to Google"))
		_button(p.body, UI.s("Keluar", "Sign out"), UI.GREY, _sign_out)
		_button(p.body, UI.s("Hapus akun", "Delete account"), UI.RED, _delete)
	_button(p.body, UI.s("Kode cadangan lama", "Old backup code"), UI.PURPLE, game.friends._backup)
	_button(p.body, UI.s("Kebijakan privasi", "Privacy policy"), UI.GREY, func(): OS.shell_open(PRIVACY))
	p.button(UI.s("Kembali", "Back"), UI.GREY)
	game.show_popup(p)


func _enter(action: String, name: String, password: String) -> void:
	name = name.strip_edges().to_lower()
	if name.length() < 3 or password.length() < 8:
		game.hint(explain("user" if name.length() < 3 else "short"))
		return
	game.hint(UI.s("Menghubungi server…", "Contacting server…"))
	game.online.api(action, {"user": name, "pass": password}, func(reply):
		if not reply.get("ok", false):
			game.hint(explain(str(reply.get("error", "network"))))
			return
		var fresh := action == "account_login"
		if fresh: # data perangkat ini diganti data akun; t = 0 supaya server yang menang
			_forget()
			game.set_pref("pemain", str(reply.id))
		else:
			game.set_pref("foto_kirim", true)
		game.set_pref("akun", name)
		game.set_pref("akun_t", 0 if fresh else int(Time.get_unix_time_from_system()))
		_animate(not fresh))


# animasi awan selama data dikirim atau diambil
func _animate(upload: bool) -> void:
	var p := GamePopup.new(UI.s("Mencadangkan…", "Backing up…") if upload else UI.s("Memulihkan…", "Restoring…"), "update", UI.TEAL)
	p.instant = true
	p.cancelable = false
	var cloud := Widgets.Cloud.new(upload)
	p.body.add_child(cloud)
	var note := UI.label(p.body, "", 15, UI.GOLD, true)
	p.button("OK", UI.BLUE, open)
	game.show_popup(p)
	game.sound.fx("send")
	var started := Time.get_ticks_msec()
	var finish := func(error: String):
		# paling sedikit 1,5 detik supaya animasinya terlihat
		await get_tree().create_timer(maxf(0.0, 1.5 - (Time.get_ticks_msec() - started) / 1000.0)).timeout
		if not is_instance_valid(cloud):
			return
		cloud.finish(error == "")
		if error == "":
			game.sound.fx("friend")
			game.buzz(60)
			note.text = UI.s("Data tersimpan di akunmu.", "Your data is saved to your account.") if upload else UI.s("Data akunmu sudah dipulihkan.", "Your account data is restored.")
		else:
			note.text = explain(error)
	if upload: # foto dikirim lewat profil, baru kemudian data akun
		game.friends.sync("profile_save", "", func(_reply): sync(finish))
	else:
		sync(finish)


# hapus jejak pemain di perangkat ini
func _forget() -> void:
	applying = true
	for key in SYNCED + ["akun", "akun_t", "pemain", "id_teman"]:
		if key != "theme":
			game.set_pref(key, null)
	if FileAccess.file_exists(game.profile.PHOTO):
		DirAccess.remove_absolute(game.profile.PHOTO)
	applying = false
	game.profile._fill_chip()


func _sign_out() -> void:
	var p := GamePopup.new(UI.s("Keluar akun?", "Sign out?"), "exit", UI.GREY)
	p.instant = true
	p.message(UI.s("Data di HP ini dikosongkan. Datamu tetap ada di akun.", "Data on this device is cleared. It stays in your account."))
	p.button(UI.s("Ya, keluar", "Yes, sign out"), UI.RED, func():
		sync(func(error: String):
			if error != "":
				game.hint(explain(error)) # jangan kosongkan data yang belum tersimpan
				return
			_forget()
			open()))
	p.button(UI.s("Batal", "Cancel"), UI.GREY, open)
	game.show_popup(p)


func _delete() -> void:
	var p := GamePopup.new(UI.s("Hapus akun?", "Delete account?"), "exit", UI.RED)
	p.instant = true
	p.message(UI.s("Akun, skor, dan daftar teman dihapus dari server. Tidak bisa dibatalkan.", "Your account, score and friends are removed from the server. This cannot be undone."))
	var password: LineEdit = game.online._field(UI.s("Ketik sandi untuk menghapus", "Type your password to delete"), "", 64)
	password.secret = true
	password.visible = not user().begins_with("g:") # akun Google saja: tidak punya sandi
	p.body.add_child(password)
	p.add_button(UI.s("Hapus permanen", "Delete permanently"), UI.RED, func():
		game.online.api("account_delete", {"user": user(), "pass": password.text}, func(reply):
			if not reply.get("ok", false):
				game.hint(explain(str(reply.get("error", "network"))))
				return
			_forget()
			game.hint(UI.s("Akun dihapus.", "Account deleted."))
			open()))
	p.button(UI.s("Batal", "Cancel"), UI.GREY, open)
	game.show_popup(p)


func _button(parent: Node, text: String, color: Color, action: Callable) -> void:
	var b := UI.button(parent, text, color, action)
	b.add_theme_font_size_override("font_size", 14)
	b.mouse_filter = Control.MOUSE_FILTER_PASS
