extends Node
# Mabar lewat server Google Apps Script (server/Code.gs): room, keadaan berkala, papan skor.

const POLL := 2.0
const Lan := preload("res://lan.gd")
const Fire := preload("res://fire.gd")
const LAN_POLL := 0.2 # satu WiFi: tanya sesering mungkin, jaringannya dekat

var game # main.gd
var room := "" # "" = tidak sedang mabar
var server := ""
var watching := false
var lan: Node

var _base := "" # server yang dipakai room sekarang: internet atau HP satu WiFi

var _session := 0 # jawaban dari sesi lama diabaikan
var _started := false
var _sending := false
var _paused := false
var opponent_id := "" # ID teman lawan, untuk mengunjungi profilnya
var _color := "w"
var chars := [0, 1] # karakter putih dan hitam
var fair := true # minta server mengundi warna
var _seen := {} # pesan yang sudah tampil
var _fire_in: Fire
var _fire_out: Fire
var _fire_moves := {} # nomor langkah -> langkah, dari Firebase
var _ahead_until := 0 # sampai kapan server boleh tertinggal dari Firebase
var _errors := 0
var _waiting: GamePopup
var _queue: Array = [] # satu antrean: urutan terjaga
var _busy := false
var _poll := Timer.new()


func _ready() -> void:
	var text := FileAccess.get_file_as_string("res://data/server.txt").strip_edges()
	server = text if text.begins_with("http") else ""
	lan = Lan.new()
	add_child(lan)
	_poll.one_shot = true
	_poll.timeout.connect(_ask_state)
	add_child(_poll)


static func explain(code: String) -> String:
	match code:
		"room":
			return UI.s("Room tidak ditemukan.", "Room not found.")
		"full":
			return UI.s("Room sudah penuh.", "Room is full.")
		"network":
			return UI.s("Tidak bisa terhubung. Periksa internet atau WiFi.", "Cannot connect. Check your internet or WiFi.")
	return UI.s("Server menolak: ", "Server refused: ") + code


func _call(action: String, extra: String, done: Callable, failed: Callable) -> void:
	_queue.append({"url": "%s?action=%s&id=%s&name=%s&code=%s&char=%d&spin=%d&theme=%d&venue=%d&clock=%d%s" % [_base, action, game.player_id(), str(game.pref("nama", "")).uri_encode(), str(game.pref("id_teman", "")), game.setup.mine(), int(fair), int(game.pref("theme", 0)), int(game.pref("suasana", 0)), int(game.pref("waktu", 0)), extra],
		"ticket": _session, "done": done, "failed": failed})
	_next()


func _next() -> void:
	if _busy or _queue.is_empty():
		return
	_busy = true
	var job: Dictionary = _queue.pop_front()
	_send(job, 3)


# jaringan yang sesaat gagal dicoba lagi sebelum dilaporkan ke pemain
func _send(job: Dictionary, tries: int) -> void:
	var http := HTTPRequest.new()
	http.timeout = 25
	add_child(http)
	http.request_completed.connect(func(result, code, _headers, body):
		http.queue_free()
		var reply = JSON.parse_string(body.get_string_from_utf8()) if result == HTTPRequest.RESULT_SUCCESS and code == 200 else null
		if not reply is Dictionary:
			print("mabar: hasil=%d http=%d sisa=%d" % [result, code, tries - 1])
			if tries > 1 and job.ticket == _session:
				get_tree().create_timer(1.0).timeout.connect(_send.bind(job, tries - 1))
				return
		_busy = false
		if job.ticket == _session:
			if reply is Dictionary and reply.get("ok", false):
				job.done.call(reply)
			else:
				job.failed.call(str(reply.get("error", "?")) if reply is Dictionary else "network")
		_next())
	if http.request(job.url) != OK:
		http.queue_free()
		_busy = false
		job.failed.call("network")


# Satu permintaan ke server internet, di luar antrean room (skor, profil, teman).
func api(action: String, params: Dictionary, done: Callable, tries := 3) -> void:
	if server == "":
		done.call({"ok": false, "error": "network"})
		return
	var query := {"action": action, "id": game.player_id(), "name": str(game.pref("nama", ""))}
	query.merge(params, true)
	var parts := PackedStringArray()
	for key in query:
		parts.append(key + "=" + str(query[key]).uri_encode())
	var post := params.has("foto") or params.has("pass") or params.has("data") or params.has("ticket") # terlalu panjang, atau sandi: jangan di alamat
	var finish := func(reply):
		if reply is Dictionary:
			done.call(reply)
		elif tries > 1:
			get_tree().create_timer(1.0).timeout.connect(api.bind(action, params, done, tries - 1))
		else:
			done.call({"ok": false, "error": "network"})
	_http(server if post else server + "?" + "&".join(parts), "&".join(parts) if post else "", finish)


# Jawaban POST Apps Script berupa pengalihan yang harus diambil dengan GET.
func _http(url: String, post: String, done: Callable) -> void:
	var http := HTTPRequest.new()
	http.timeout = 25
	http.max_redirects = 0 if post != "" else 8
	add_child(http)
	http.request_completed.connect(func(result, code, headers, body):
		http.queue_free()
		if post != "" and code in [301, 302, 303]:
			for header in headers:
				if header.to_lower().begins_with("location:"):
					_http(header.substr(9).strip_edges(), "", done)
					return
		var reply = JSON.parse_string(body.get_string_from_utf8()) if result == HTTPRequest.RESULT_SUCCESS and code == 200 else null
		if not reply is Dictionary:
			print("server: hasil=%d http=%d" % [result, code])
		done.call(reply))
	var error := http.request(url) if post == "" else http.request(url, ["Content-Type: application/x-www-form-urlencoded"], HTTPClient.METHOD_POST, post)
	if error != OK:
		http.queue_free()
		done.call(null)


func _ready_server() -> bool:
	if server != "":
		return true
	game.show_popup(GamePopup.new(UI.s("Mabar Belum Aktif", "Online Not Set Up"), "online", UI.SKY)
		.message(UI.s("Server mabar belum dipasang pada versi ini.", "This build has no multiplayer server yet."))
		.button("OK", UI.GREY))
	return false


static func _field(hint: String, value: String, limit: int) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = hint
	e.text = value
	e.max_length = limit
	for state in ["normal", "focus"]:
		e.add_theme_stylebox_override(state, UI.box(Color(1, 1, 1, 0.2), 14, UI.GOLD if state == "focus" else Color.TRANSPARENT, 1, 14))
	return e


func lobby() -> void:
	game.show_popup(GamePopup.new(UI.s("Mabar", "Play Together"), "online", UI.SKY)
		.message(UI.s("Mabar lewat internet. Satu WiFi hanya ada di aplikasi Android.", "Play over the internet. Same-WiFi play is Android only.") if OS.has_feature("web")
			else UI.s("Lewat internet, atau satu WiFi tanpa internet.", "Over the internet, or the same WiFi without it."))
		.button(UI.s("Buat room", "Create a room"), UI.GREEN, create_popup)
		.button(UI.s("Gabung room", "Join a room"), UI.PURPLE, join_popup)
		.button(UI.s("Karakter, tema & tempat", "Character, theme & venue"), UI.PINK, look_popup)
		.button(UI.s("Batal", "Cancel"), UI.GREY))


func _nick_field(popup: GamePopup) -> void:
	var nick := _field(UI.s("Nama pemain", "Player name"), str(game.pref("nama", "")), 16)
	nick.text_changed.connect(func(text): game.set_pref("nama", text.strip_edges()))
	popup.body.add_child(nick)


func create_popup() -> void:
	var popup := GamePopup.new(UI.s("Buat Room", "Create a Room"), "star", UI.GREEN)
	_nick_field(popup)
	UI.label(popup.body, UI.s("Tema dan tempat pilihanmu dipakai semua pemain dan penonton room ini.", "Your theme and venue apply to everyone in this room."), 13, UI.TEXT)
	game.clock_choices(popup.body)
	var look := UI.button(popup.body, UI.s("Pilih tema & tempat", "Choose theme & venue"), UI.PINK, look_popup)
	look.mouse_filter = Control.MOUSE_FILTER_PASS
	popup.button(UI.s("Lewat internet", "Over the internet"), UI.GREEN, func():
		if _ready_server():
			_enter(server, "create", ""))
	if not OS.has_feature("web"): # browser tidak bisa menjadi server atau mencari room WiFi
		popup.button(UI.s("Satu WiFi", "Same WiFi"), UI.SKY, host_lan)
	popup.button(UI.s("Kembali", "Back"), UI.GREY, lobby)
	game.show_popup(popup)


func look_popup(instant := false) -> void:
	var popup := GamePopup.new(UI.s("Karakter, Tema & Tempat", "Character, Theme & Venue"), "users", UI.PINK)
	popup.instant = instant
	game.setup.characters(popup.body, UI.s("Karaktermu", "Your character"), game.setup.mine(), -1, UI.SKY, func(i):
		game.set_pref("karakter", i)
		look_popup(true))
	UI.label(popup.body, UI.s("Bila lawan memilih karakter yang sama, ia diberi karakter lain. Tema dan tempat mengikuti pembuat room.", "If your rival picks the same character, they get another one. Theme and venue follow the room creator."), 13, UI.TEXT)
	game.theme_grid(popup.body)
	game.setup.scenery(popup.body, Callable())
	popup.button(UI.s("Kembali", "Back"), UI.GREY, lobby)
	game.show_popup(popup)


func join_popup() -> void:
	var popup := GamePopup.new(UI.s("Gabung Room", "Join a Room"), "users", UI.PURPLE)
	_nick_field(popup)
	var code := _field(UI.s("Kode room (5 angka)", "Room code (5 digits)"), "", 5)
	code.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	popup.body.add_child(code)
	popup.add_button(UI.s("Gabung lewat internet", "Join over the internet"), UI.PURPLE, func():
		if code.text.length() != 5 or not code.text.is_valid_int():
			game.hint(UI.s("Isi 5 angka kode room.", "Enter the 5-digit room code."))
		elif _ready_server():
			popup.close()
			_enter(server, "join", "&room=" + code.text))
	if not OS.has_feature("web"):
		popup.button(UI.s("Gabung satu WiFi", "Join on the same WiFi"), UI.SKY, scan_popup)
	popup.button(UI.s("Kembali", "Back"), UI.GREY, lobby)
	game.show_popup(popup)


func _join_lan(ip: String) -> void:
	game.dismiss()
	_enter("http://%s:%d/" % [ip, Lan.PORT], "join", "&room=LAN")


func scan_popup() -> void:
	var popup := GamePopup.new(UI.s("Cari Room WiFi", "Find WiFi Rooms"), "online", UI.SKY)
	var radar := Widgets.Radar.new()
	popup.body.add_child(radar)
	var scanner := Lan.Scanner.new(_join_lan)
	radar.scanner = scanner
	popup.body.add_child(scanner)
	UI.label(popup.body, UI.s("Tidak muncul? Ketik angka dari HP pembuat room.", "Not listed? Type the number shown on the host."), 13, UI.TEXT)
	var address := _field(UI.s("Angka WiFi", "WiFi number"), "", 15)
	address.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER_DECIMAL
	popup.body.add_child(address)
	popup.add_button(UI.s("Sambungkan", "Connect"), UI.SKY, func():
		var ip: String = Lan.resolve(address.text, Lan.addresses())
		if ip == "":
			game.hint(UI.s("Angkanya belum benar.", "That number is not valid."))
		else:
			_join_lan(ip))
	popup.button(UI.s("Kembali", "Back"), UI.GREY, join_popup)
	game.show_popup(popup)


func host_lan() -> void:
	if Lan.addresses().is_empty():
		game.hint(UI.s("Sambungkan ke WiFi atau hotspot dulu.", "Connect to WiFi or a hotspot first."))
	elif not lan.start():
		game.hint(UI.s("Room WiFi tidak bisa dibuat.", "Cannot host on this WiFi."))
	else:
		_enter("http://127.0.0.1:%d/" % Lan.PORT, "create", "")


func _enter(base: String, action: String, extra: String) -> void:
	_stop()
	_base = base
	watching = action == "watch"
	if base == server and str(game.pref("id_teman", "")) == "": # supaya profilmu bisa dikunjungi
		game.friends.sync()
	game.hint(UI.s("Menghubungi server…", "Contacting server…"))
	_call(action, extra, func(reply):
		room = str(reply.get("room", ""))
		_errors = 0
		if reply.get("status") == "waiting":
			_show_waiting()
		_fire_start(action == "create")
		_apply(reply)
		_schedule(), func(error):
		if error == "full" and action == "join":
			_offer_watch(base, extra)
		else:
			game.hint(explain(error)))


func _offer_watch(base: String, extra: String) -> void:
	game.show_popup(GamePopup.new(UI.s("Room Penuh", "Room Is Full"), "users", UI.AMBER)
		.message(UI.s("Dua pemain sudah duduk. Mau ikut menonton?", "Both seats are taken. Watch the game?"))
		.button(UI.s("Ya, nonton", "Yes, watch"), UI.GREEN, func(): _enter(base, "watch", extra))
		.button(UI.s("Batal", "Cancel"), UI.GREY))


func _show_waiting() -> void:
	var local := _base.begins_with("http://127.0.0.1")
	var code: String = " / ".join(PackedStringArray(Lan.addresses())) if local else room
	_waiting = GamePopup.new(UI.s("Menunggu Lawan", "Waiting for Opponent"), "online", UI.PURPLE).message(
		UI.s("Di HP lawan pilih Gabung room, ketik angka ini, lalu Gabung satu WiFi.", "On the other phone choose Join a room, type this, then Join on the same WiFi.") if local
		else UI.s("Berikan kode ini ke temanmu:", "Give this code to your friend:"))
	UI.shiny(_waiting.body, code, 30 if local else 46)
	if not local:
		_waiting.add_button(UI.s("Kirim kode", "Send code"), UI.GREEN, func():
			game.share_text(UI.s("Ayo mabar Catur Master! Kode room: ", "Play Catur Master with me! Room code: ") + code + "\n" + game.PAGE))
	_waiting.button(UI.s("Batalkan", "Cancel"), UI.GREY, leave)
	_waiting.cancelable = false
	game.show_popup(_waiting)


func _apply(reply: Dictionary) -> void:
	var status := str(reply.get("status", ""))
	if status == "waiting":
		return
	_color = str(reply.get("color", "w"))
	opponent_id = str(reply.get("bc" if _color == "w" else "wc", ""))
	var chat = reply.get("chat", [])
	if chat is Array:
		for c in chat:
			if c is Dictionary and not _seen.has(str(c.get("k"))):
				_seen[str(c.get("k"))] = true
				if _started:
					game.show_chat(str(c.get("c")) == "w", int(c.get("e", -1)), str(c.get("t", "")))
	var me := -1 if reply.get("color") == "b" else 1 # penonton melihat dari sisi putih
	var white_char := int(reply.get("wk", 0))
	chars = [white_char, int(reply.get("bk", (white_char + 1) % 5))]
	if not _started:
		_started = true
		game.clock_set(int(reply.get("tc", 0)))
		game.room_look = [int(reply.get("theme", 0)) % game.board.THEMES.size(), int(reply.get("venue", 0))]
		_waiting = null
		if watching:
			game.open_watch(str(reply.get("white", "")), str(reply.get("black", "")))
		else:
			game.open_online(me, str(reply.get("black" if me == 1 else "white", "")))
			if reply.get("spin", false) and reply.get("moves", []).is_empty():
				game.setup.spin(me == 1, UI.s("Kamu", "You"), Callable())
	var seen = reply.get("watchers", [])
	if seen is Array:
		game.set_watchers(seen)
	var moves: Array = []
	for m in reply.get("moves", []):
		moves.append(int(m))
	var lagging: bool = Time.get_ticks_msec() < _ahead_until and moves.size() < game.moves.size() and game.moves.slice(0, moves.size()) == moves
	if not _sending and not lagging:
		game.sync_online(moves)
	var left = reply.get("clock")
	if left is Array and moves.size() == game.moves.size():
		game.clock = [float(left[0]) / 1000.0, float(left[1]) / 1000.0]
	if status == "done":
		var winner = reply.get("winner")
		if _color == "w":
			_fire_clear()
		room = ""
		_session += 1
		game.finish_online(str(reply.get("result", "")), 0 if winner == null or winner == "" else 1 if winner == "w" else -1)


func _ask_state() -> void:
	if room == "" or _paused:
		return
	_call("watch" if watching else "state", "&room=" + room, func(reply):
		_errors = 0
		_apply(reply)
		_schedule(), func(error):
		if error == "room" or error == "player":
			_stop()
			game.hint(explain(error))
			game.show_menu()
			return
		_errors += 1
		if _errors == 3:
			game.hint(explain(error))
		_schedule())


func _schedule() -> void:
	_poll.stop()
	if room != "" and not _paused:
		_poll.start(POLL if _base == server else LAN_POLL)


# Langkah sendiri sudah tampil di layar, tinggal dilaporkan. Ditolak = ikut keadaan server.
func send(index: int, move: int, tries := 10) -> void:
	if room == "":
		return
	_poll.stop()
	_sending = true
	if tries == 10:
		_fire_put("m/k%d" % index, move)
	_call("move", "&room=%s&n=%d&move=%d" % [room, index, move], func(reply):
		_sending = false
		_apply(reply)
		_schedule(), func(error):
		# lewat Firebase bisa lebih cepat dari server: langkah lawan belum tercatat, coba lagi
		if error == "network" or (error in ["sync", "turn"] and tries > 1):
			get_tree().create_timer(0.7).timeout.connect(send.bind(index, move, tries - 1 if error != "network" else tries - 0))
		else:
			_sending = false
			game.hint(explain(error))
			_schedule())


func send_chat(emo: int, text: String) -> void:
	text = text.replace("|", " ").strip_edges().left(60)
	if room == "" or watching or (emo < 0 and text == ""):
		return
	var key := str(randi())
	_seen[key] = true
	game.show_chat(_color == "w", emo, text)
	_fire_put("c/k" + key, "%d|%s|%s" % [emo, _color, text])
	_call("chat", "&room=%s&k=%s&emo=%d&text=%s" % [room, key, emo, text.uri_encode()], func(_r): pass, func(_e): pass)


# ---------- Firebase: pengantar kilat untuk room internet ----------
# Server Apps Script tetap penentu. Tanpa alamat atau tanpa aturan database, semua berjalan seperti biasa.

func _fire_start(fresh: bool) -> void:
	_fire_stop()
	if OS.has_feature("web") or _base != server or not server.begins_with("https:") or Fire.address() == "" or room == "": # server tes lokal tidak ikut
		return
	_fire_out = Fire.new()
	_fire_in = Fire.new()
	if fresh:
		_fire_clear() # sisa room lama berkode sama
	_fire_in.listen("catur/" + room, _on_fire)


func _fire_stop() -> void:
	for f in [_fire_in, _fire_out]:
		if f:
			f.close()
	_fire_in = null
	_fire_out = null
	_fire_moves.clear()
	_ahead_until = 0


func _fire_put(path: String, value) -> void:
	if _fire_out:
		_fire_out.request(HTTPClient.METHOD_PUT, "catur/%s/%s" % [room, path], JSON.stringify(value))


func _fire_clear() -> void:
	if _fire_out:
		_fire_out.request(HTTPClient.METHOD_DELETE, "catur/" + room)


func _on_fire(kind: String, data) -> void:
	if kind == "error": # aturan database belum dipasang
		_fire_in.close()
		_fire_in = null
		_fire_out = null
		return
	if not data is Dictionary:
		return
	_fire_item(str(data.get("path", "")).trim_prefix("/"), data.get("data"))
	while _fire_moves.has(game.moves.size()) and game.fire_move(_fire_moves[game.moves.size()]):
		_ahead_until = Time.get_ticks_msec() + 15000


func _fire_item(path: String, value) -> void:
	if value is Dictionary:
		for key in value:
			_fire_item((path + "/" + str(key)).trim_prefix("/"), value[key])
		return
	var part := path.split("/")
	if part.size() != 2:
		return
	if part[0] == "m" and value is float:
		_fire_moves[int(part[1].trim_prefix("k"))] = int(value)
	elif part[0] == "c" and value is String:
		var key := part[1].trim_prefix("k")
		var text: PackedStringArray = value.split("|")
		if text.size() == 3 and not _seen.has(key):
			_seen[key] = true
			game.show_chat(text[1] == "w", int(text[0]), text[2].left(60))


func _process(delta: float) -> void:
	if _fire_out:
		_fire_out.poll(delta)
	if _fire_in:
		_fire_in.poll(delta)


# Keluar dari room; kalau permainan berjalan, dihitung menyerah.
func leave() -> void:
	if room == "":
		return
	var leaving := room
	var spectator := watching
	_stop()
	if not spectator:
		_call("leave", "&room=" + leaving, func(_r): pass, func(_e): pass)


func _stop() -> void:
	_session += 1
	room = ""
	watching = false
	_started = false
	_sending = false
	_waiting = null
	_poll.stop()
	_fire_stop()
	_seen.clear()
	opponent_id = ""


func pause(value: bool) -> void:
	_paused = value
	_schedule()


func leaderboard() -> void:
	if not _ready_server():
		return
	game.hint(UI.s("Memuat papan skor…", "Loading scores…"))
	api("top", {}, func(reply):
		if not reply.get("ok", false):
			game.hint(explain(str(reply.get("error", "?"))))
			return
		var popup := GamePopup.new(UI.s("Papan Skor", "Leaderboard"), "trophy", UI.AMBER)
		var top: Array = reply.get("top", [])
		if top.is_empty():
			popup.message(UI.s("Belum ada juara. Jadilah yang pertama!", "No champions yet. Be the first!"))
		for p in top:
			var rank := int(p.get("rank", 0))
			var color: Color = UI.AMBER if rank == 1 else Color("8a93b2") if rank == 2 else Color("b45309") if rank == 3 else UI.BLUE
			var box := UI.section(popup.body, "crown" if rank <= 3 else "star",
				"#%d  %s%s" % [rank, p.get("n", ""), UI.s("  (kamu)", "  (you)") if p.get("me", false) else ""], color,
				UI.s("%d poin  •  menang %d  seri %d  kalah %d", "%d pts  •  wins %d  draws %d  losses %d") % [p.get("s", 0), p.get("w", 0), p.get("d", 0), p.get("l", 0)])
			var id := str(p.get("c", ""))
			if id != "" and id != "<null>":
				var tap := UI.pressable(box.get_parent(), func(): game.friends.visit(id))
				tap.mouse_filter = Control.MOUSE_FILTER_PASS
		popup.button(UI.s("Tutup", "Close"), UI.GREY)
		game.show_popup(popup))
