extends Node
# ID pemain, daftar teman, dan salinan profil di server (server/Code.gs).

var game # main.gd
var _last := {} # jawaban daftar teman terakhir


# Kirim profil ke server; jawabannya berisi ID teman, daftar teman, dan permintaan masuk.
func sync(action := "profile_save", friend := "", done := Callable()) -> void:
	var params := {"friend": friend, "avatar": game.pref("avatar", 1), "negara": game.pref("negara", "ID"),
		"provinsi": game.pref("provinsi", ""), "kota": game.pref("kota", ""), "stat": JSON.stringify(game.pref("stat", {}))}
	var photo: bool = FileAccess.file_exists(game.profile.PHOTO) and game.pref("avatar", 1) == -1 and game.pref("foto_kirim", true)
	if photo: # diperkecil: server hanya punya ruang sedikit per pemain
		var image := Image.load_from_file(game.profile.PHOTO)
		image.resize(80, 80, Image.INTERPOLATE_LANCZOS)
		params["foto"] = Marshalls.raw_to_base64(image.save_jpg_to_buffer(0.7))
	game.online.api(action, params,
		func(reply):
			if reply.get("ok", false):
				game.set_pref("id_teman", str(reply.get("code", "")))
				if photo:
					game.set_pref("foto_kirim", false)
			if done.is_valid():
				done.call(reply))


static func explain(code: String) -> String:
	match code:
		"nofriend":
			return UI.s("ID tidak ditemukan.", "No player with that ID.")
		"self":
			return UI.s("Itu ID kamu sendiri.", "That is your own ID.")
		"many":
			return UI.s("Daftar teman penuh (30).", "Friend list is full (30).")
		"network":
			return UI.s("Server tidak bisa dihubungi. Periksa internet.", "Cannot reach the server. Check your internet.")
	return UI.s("Server menolak: ", "Server refused: ") + code


func open() -> void:
	game.hint(UI.s("Memuat teman…", "Loading friends…"))
	_act("friends", "")


func _act(action: String, friend: String, then := Callable()) -> void:
	sync(action, friend, func(reply):
		if reply.get("ok", false):
			_last = reply
			(then if then.is_valid() else _show).call(reply)
		else:
			game.hint(explain(str(reply.get("error", "?")))))


# beri tahu sekali bila ada yang mengajak berteman
func check_requests() -> void:
	if str(game.pref("id_teman", "")) == "":
		return
	sync("friends", "", func(reply):
		var waiting: int = reply.get("requests", []).size()
		if waiting > 0:
			game.hint(UI.s("%d permintaan pertemanan menunggu. Buka Teman.", "%d friend request(s) waiting. Open Friends.") % waiting))


func _popup(title: String, color: Color, icon := "users") -> GamePopup:
	var p := GamePopup.new(title, icon, color)
	p.instant = is_instance_valid(game.popup)
	return p


func _show(reply: Dictionary) -> void:
	_last = reply
	var p := _popup(UI.s("Teman", "Friends"), UI.BLUE)
	var mine := str(reply.get("code", ""))
	var me := UI.section(p.body, "star", UI.s("ID kamu", "Your ID"), UI.AMBER)
	UI.shiny(me, mine, 30)
	_button(me, UI.s("Salin ID", "Copy ID"), UI.AMBER, func():
		DisplayServer.clipboard_set(mine)
		game.hint(UI.s("ID disalin. Kirim ke temanmu.", "ID copied. Send it to a friend.")))

	_button(p.body, UI.s("Daftar teman  (%d)", "Friend list  (%d)") % reply.get("friends", []).size(), UI.SKY, _list)
	var waiting: int = reply.get("requests", []).size()
	_button(p.body, UI.s("Permintaan masuk  (%d)", "Incoming requests  (%d)") % waiting, UI.PINK if waiting > 0 else UI.GREY, _requests)

	var add := UI.section(p.body, "handshake", UI.s("Tambah teman", "Add a friend"), UI.GREEN)
	var field: LineEdit = game.online._field(UI.s("ID teman (8 huruf/angka)", "Friend ID (8 characters)"), "", 8)
	field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	add.add_child(field)
	_button(add, UI.s("Cari & kirim permintaan", "Find and send request"), UI.GREEN, func():
		var code := field.text.strip_edges().to_upper()
		if code.length() != 8:
			game.hint(UI.s("ID teman 8 huruf/angka.", "A friend ID has 8 characters."))
		else:
			ask(code))

	_button(p.body, UI.s("Akun & cadangan", "Account & backup"), UI.TEAL, game.account.open)
	p.button(UI.s("Kembali", "Back"), UI.GREY)
	game.show_popup(p)


func _list() -> void:
	var friends: Array = _last.get("friends", [])
	var p := _popup(UI.s("Daftar Teman (%d)", "Friends (%d)") % friends.size(), UI.SKY)
	if friends.is_empty():
		UI.label(p.body, UI.s("Belum ada teman.\nBagikan ID kamu, lalu tunggu diterima.", "No friends yet.\nShare your ID and wait to be accepted."), 14, UI.TEXT)
	for person in friends:
		var code := str(person.get("c", ""))
		var box := _person(p.body, person, "%d %s  •  %d %s" % [int(person.get("s", 0)), UI.s("poin", "pts"), int(person.get("w", 0)), UI.s("menang", "wins")], UI.SKY)
		var row := UI.row(box, 8)
		_half(row, UI.s("Lihat profil", "View profile"), UI.SKY, visit.bind(code))
		_half(row, UI.s("Hapus", "Remove"), UI.GREY, _confirm.bind(person, UI.s("Hapus dari daftar teman?", "Remove from your friends?"),
			UI.s("Ya, hapus", "Yes, remove"), func(): _act("friend_remove", code), _list))
	p.button(UI.s("Kembali", "Back"), UI.GREY, func(): _show(_last))
	game.show_popup(p)


func _requests() -> void:
	var requests: Array = _last.get("requests", [])
	var p := _popup(UI.s("Permintaan Masuk", "Incoming Requests"), UI.PINK, "handshake")
	if requests.is_empty():
		UI.label(p.body, UI.s("Tidak ada permintaan.", "No requests."), 14, UI.TEXT)
	for person in requests:
		var code := str(person.get("c", ""))
		var box := _person(p.body, person, UI.s("Ingin berteman denganmu", "Wants to be your friend"), UI.PINK)
		var row := UI.row(box, 8)
		_half(row, UI.s("Terima", "Accept"), UI.GREEN, _accept.bind(person))
		_half(row, UI.s("Tolak", "Decline"), UI.GREY, func(): _act("friend_remove", code, func(_r): _requests()))
	p.button(UI.s("Kembali", "Back"), UI.GREY, func(): _show(_last))
	game.show_popup(p)


func _backup() -> void:
	var p := _popup(UI.s("Pindah HP", "New Phone"), UI.PURPLE, "box")
	UI.label(p.body, UI.s("Kode cadangan mengembalikan profil, skor, dan teman.\nJangan dibagikan ke orang lain.", "The backup code restores your profile, score and friends.\nKeep it private."), 13, UI.TEXT)
	_button(p.body, UI.s("Salin kode cadangan", "Copy backup code"), UI.PURPLE, func():
		DisplayServer.clipboard_set(game.player_id())
		game.hint(UI.s("Kode cadangan disalin. Simpan baik-baik.", "Backup code copied. Keep it safe.")))
	var old: LineEdit = game.online._field(UI.s("Tempel kode cadangan lama", "Paste an old backup code"), "", 36)
	p.body.add_child(old)
	_button(p.body, UI.s("Pulihkan", "Restore"), UI.GREEN, func(): restore(old.text.strip_edges()))
	p.button(UI.s("Kembali", "Back"), UI.GREY, game.account.open)
	game.show_popup(p)


func _confirm(person: Dictionary, question: String, yes: String, action: Callable, back: Callable) -> void:
	var p := _popup(str(person.get("n", "?")), UI.GREEN, "handshake")
	p.cancelable = false
	face(p.body, person, 104)
	UI.label(p.body, question, 16, Color.WHITE, true)
	p.add_button(yes, UI.GREEN, action)
	p.button(UI.s("Batal", "Cancel"), UI.GREY, back)
	game.show_popup(p)


# cari pemain lalu minta persetujuan sebelum apa pun dikirim
func ask(code: String) -> void:
	game.hint(UI.s("Mencari pemain…", "Looking up player…"))
	sync("view", code, func(reply):
		var person = reply.get("profile")
		if not person is Dictionary:
			game.hint(explain(str(reply.get("error", "?"))))
		elif code == game.pref("id_teman", ""):
			game.hint(explain("self"))
		elif reply.get("friend", false):
			game.hint(UI.s("Kalian sudah berteman.", "You are already friends."))
		elif reply.get("pending", false):
			game.hint(UI.s("Permintaanmu masih menunggu diterima.", "Your request is still waiting."))
		elif _last.get("requests", []).any(func(r): return r.get("c") == code):
			_accept(person)
		else:
			_confirm(person, UI.s("Kirim permintaan pertemanan?", "Send a friend request?"), UI.s("Kirim permintaan", "Send request"),
				func(): _act("friend_add", code, func(_r): _flight(person, false)), func(): _show(_last)))


func _accept(person: Dictionary) -> void:
	_confirm(person, UI.s("Terima sebagai temanmu?", "Accept as your friend?"), UI.s("Ya, terima", "Yes, accept"),
		func(): _act("friend_accept", str(person.get("c", "")), func(_r): _flight(person, true)), _requests)


# animasi surat terbang dari kamu ke dia
func _flight(person: Dictionary, accepted: bool) -> void:
	var p := _popup(UI.s("Berteman!", "Friends!") if accepted else UI.s("Mengirim…", "Sending…"), UI.GREEN, "handshake")
	p.cancelable = false
	var row := UI.row(p.body, 6)
	game.profile._avatar(row, game.pref("avatar", 1), 64)
	var flight := Widgets.Flight.new(accepted)
	flight.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(flight)
	face(row, person, 64)
	var note := UI.label(p.body, "", 15, UI.GOLD, true)
	var name := str(person.get("n", "?"))
	flight.landed.connect(func():
		game.sound.fx("friend")
		game.buzz(60)
		note.text = UI.s("Kamu dan %s sekarang berteman.", "You and %s are now friends.") % name if accepted \
			else UI.s("Terkirim! Menunggu %s menerima.", "Sent! Waiting for %s to accept.") % name)
	p.button("OK", UI.BLUE, func(): _show(_last))
	game.show_popup(p)
	game.sound.fx("send")


func _person(parent: Node, person: Dictionary, detail: String, color: Color) -> VBoxContainer:
	var box := UI.section(parent, "", str(person.get("n", "?")), color)
	var row := UI.row(box, 10)
	face(row, person, 52)
	var place: Array = [_clean(person.get("k")), _clean(person.get("v"))].filter(func(t): return t != "")
	var words := UI.label(row, detail + ("" if place.is_empty() else "\n" + ", ".join(PackedStringArray(place))), 13, UI.TEXT, false, HORIZONTAL_ALIGNMENT_LEFT)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return box


func _half(parent: Node, text: String, color: Color, action: Callable) -> void:
	_button(parent, text, color, action)
	parent.get_child(-1).size_flags_horizontal = Control.SIZE_EXPAND_FILL


static func _clean(value) -> String:
	var text := "" if value == null else str(value)
	return "" if text == "<null>" else text


# foto pemain bila ada, selain itu avatarnya
func face(parent: Node, person: Dictionary, size: float) -> void:
	var data := _clean(person.get("p"))
	var image := Image.new()
	if data != "" and data.length() < 9000 and image.load_jpg_from_buffer(Marshalls.base64_to_raw(data)) == OK:
		image.convert(Image.FORMAT_RGBA8)
		var half := image.get_width() / 2.0
		for y in image.get_height():
			for x in image.get_width():
				if Vector2(x + 0.5 - half, y + 0.5 - half).length() > half:
					image.set_pixel(x, y, Color.TRANSPARENT)
		var picture := TextureRect.new()
		picture.texture = ImageTexture.create_from_image(image)
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.custom_minimum_size = Vector2(size, size)
		picture.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(picture)
	else:
		var avatar = person.get("a")
		game.profile._avatar(parent, clampi(int(avatar) if avatar != null and int(avatar) >= 0 else 1, 0, 17), size)


# Mengunjungi profil pemain lain lewat ID-nya.
func visit(code: String) -> void:
	game.hint(UI.s("Membuka profil…", "Opening profile…"))
	sync("view", code, func(reply):
		var person = reply.get("profile")
		if not person is Dictionary:
			game.hint(explain(str(reply.get("error", "?"))))
			return
		var p := GamePopup.new(str(person.get("n", "?")), "users", UI.SKY)
		face(p.body, person, 120)
		var place: Array = [_clean(person.get("k")), _clean(person.get("v")), TranslationServer.get_country_name(_clean(person.get("g")))].filter(func(t): return t != "")
		UI.label(p.body, "ID " + code + ("" if place.is_empty() else "\n" + ", ".join(PackedStringArray(place))), 14, UI.TEXT)
		var numbers := UI.row(p.body, 8)
		game.profile._number(numbers, str(int(person.get("s", 0))), UI.s("Poin", "Points"))
		game.profile._number(numbers, str(int(person.get("w", 0))), UI.s("Menang", "Wins"))
		game.profile._number(numbers, str(int(person.get("d", 0))), UI.s("Seri", "Draws"))
		game.profile._number(numbers, str(int(person.get("l", 0))), UI.s("Kalah", "Losses"))
		var stats = JSON.parse_string(_clean(person.get("st")))
		var badges: Array = game.profile.ACHIEVEMENTS.filter(func(a): return stats is Dictionary and int(stats.get(a[0], 0)) >= a[1])
		var box := UI.section(p.body, "trophy", UI.s("Pencapaian", "Achievements") + "  %d/%d" % [badges.size(), game.profile.ACHIEVEMENTS.size()], UI.AMBER)
		var grid := GridContainer.new()
		grid.columns = 6
		grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		box.add_child(grid)
		for a in badges:
			UI.badge(grid, a[2], UI.AMBER, 40)
		if code != game.pref("id_teman", ""):
			if reply.get("friend", false):
				p.button(UI.s("Hapus teman", "Remove friend"), UI.GREY, _confirm.bind(person, UI.s("Hapus dari daftar teman?", "Remove from your friends?"),
					UI.s("Ya, hapus", "Yes, remove"), func(): _act("friend_remove", code), func(): visit(code)))
			elif reply.get("pending", false):
				UI.label(p.body, UI.s("Permintaan sudah dikirim.", "Request already sent."), 13, UI.GOLD)
			else:
				p.button(UI.s("Ajak berteman", "Add friend"), UI.GREEN, ask.bind(code))
		p.button(UI.s("Tutup", "Close"), UI.BLUE)
		game.show_popup(p))


func _button(parent: Node, text: String, color: Color, action: Callable) -> void:
	var b := UI.button(parent, text, color, action)
	b.add_theme_font_size_override("font_size", 14)
	b.mouse_filter = Control.MOUSE_FILTER_PASS


# Ambil alih profil lama memakai kode cadangan.
func restore(code: String) -> void:
	if code.length() < 16:
		game.hint(UI.s("Kode cadangan tidak lengkap.", "That backup code is incomplete."))
		return
	game.online.api("profile_get", {"id": code}, func(reply):
		var saved = reply.get("profile")
		if not saved is Dictionary:
			game.hint(UI.s("Profil dengan kode itu tidak ada.", "No profile for that code.") if reply.get("error") != "network" else explain("network"))
			return
		game.set_pref("pemain", code)
		game.set_pref("nama", str(saved.get("n", "")))
		game.set_pref("avatar", maxi(int(saved.get("a", 1)), 0))
		for pair in [["negara", "g"], ["provinsi", "v"], ["kota", "k"]]:
			game.set_pref(pair[0], str(saved.get(pair[1], "")))
		var stats = JSON.parse_string(str(saved.get("st", "")))
		if stats is Dictionary:
			game.set_pref("stat", stats)
		game.profile._fill_chip()
		game.profile.open()
		game.hint(UI.s("Profil dipulihkan.", "Profile restored.")))
