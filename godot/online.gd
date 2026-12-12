extends Node
# Mabar lewat server Google Apps Script (server/Code.gs): room, keadaan berkala, papan skor.

const POLL := 2.0
const Lan := preload("res://lan.gd")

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
	_queue.append({"url": "%s?action=%s&id=%s&name=%s%s" % [_base, action, game.player_id(), str(game.pref("nama", "")).uri_encode(), extra],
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
	var http := HTTPRequest.new()
	http.timeout = 25
	add_child(http)
	http.request_completed.connect(func(result, code, _headers, body):
		http.queue_free()
		var reply = JSON.parse_string(body.get_string_from_utf8()) if result == HTTPRequest.RESULT_SUCCESS and code == 200 else null
		if reply is Dictionary:
			done.call(reply)
		elif tries > 1:
			print("server: hasil=%d http=%d, diulang" % [result, code])
			get_tree().create_timer(1.0).timeout.connect(api.bind(action, params, done, tries - 1))
		else:
			done.call({"ok": false, "error": "network"}))
	if http.request(server + "?" + "&".join(parts)) != OK:
		http.queue_free()
		done.call({"ok": false, "error": "network"})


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
		.message(UI.s("Lewat internet, atau satu WiFi tanpa internet.", "Over the internet, or the same WiFi without it."))
		.button(UI.s("Buat room", "Create a room"), UI.GREEN, create_popup)
		.button(UI.s("Gabung room", "Join a room"), UI.PURPLE, join_popup)
		.button(UI.s("Batal", "Cancel"), UI.GREY))


func _nick_field(popup: GamePopup) -> void:
	var nick := _field(UI.s("Nama pemain", "Player name"), str(game.pref("nama", "")), 16)
	nick.text_changed.connect(func(text): game.set_pref("nama", text.strip_edges()))
	popup.body.add_child(nick)


func create_popup() -> void:
	var popup := GamePopup.new(UI.s("Buat Room", "Create a Room"), "star", UI.GREEN)
	_nick_field(popup)
	popup.button(UI.s("Lewat internet", "Over the internet"), UI.GREEN, func():
		if _ready_server():
			_enter(server, "create", ""))
	popup.button(UI.s("Satu WiFi", "Same WiFi"), UI.SKY, host_lan)
	popup.button(UI.s("Kembali", "Back"), UI.GREY, lobby)
	game.show_popup(popup)


func join_popup() -> void:
	var popup := GamePopup.new(UI.s("Gabung Room", "Join a Room"), "users", UI.PURPLE)
	_nick_field(popup)
	UI.label(popup.body, UI.s("Room di WiFi ini", "Rooms on this WiFi"), 14, UI.GOLD, true)
	popup.body.add_child(Lan.Scanner.new(func(ip: String):
		popup.close()
		_enter("http://%s:%d/" % [ip, Lan.PORT], "join", "&room=LAN")))
	var code := _field(UI.s("Kode room / angka WiFi", "Room code / WiFi number"), "", 15)
	code.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER_DECIMAL
	popup.body.add_child(code)
	popup.add_button(UI.s("Gabung lewat internet", "Join over the internet"), UI.PURPLE, func():
		if code.text.length() != 5 or not code.text.is_valid_int():
			game.hint(UI.s("Isi 5 angka kode room.", "Enter the 5-digit room code."))
		elif _ready_server():
			popup.close()
			_enter(server, "join", "&room=" + code.text))
	popup.add_button(UI.s("Gabung satu WiFi", "Join on the same WiFi"), UI.SKY, func():
		var ip: String = Lan.resolve(code.text, Lan.addresses())
		if ip == "":
			game.hint(UI.s("Isi angka WiFi dari HP pembuat room.", "Enter the WiFi number shown on the host phone."))
		else:
			popup.close()
			_enter("http://%s:%d/" % [ip, Lan.PORT], "join", "&room=LAN"))
	popup.button(UI.s("Kembali", "Back"), UI.GREY, lobby)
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
	game.hint(UI.s("Menghubungi server…", "Contacting server…"))
	_call(action, extra, func(reply):
		room = str(reply.get("room", ""))
		_errors = 0
		if reply.get("status") == "waiting":
			_show_waiting()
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
	var me := -1 if reply.get("color") == "b" else 1 # penonton melihat dari sisi putih
	if not _started:
		_started = true
		_waiting = null
		if watching:
			game.open_watch(str(reply.get("white", "")), str(reply.get("black", "")))
		else:
			game.open_online(me, str(reply.get("black" if me == 1 else "white", "")))
	var moves: Array = []
	for m in reply.get("moves", []):
		moves.append(int(m))
	if not _sending:
		game.sync_online(moves)
	if status == "done":
		var winner = reply.get("winner")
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
		_poll.start(POLL)


# Langkah sendiri sudah tampil di layar, tinggal dilaporkan. Ditolak = ikut keadaan server.
func send(index: int, move: int) -> void:
	if room == "":
		return
	_poll.stop()
	_sending = true
	_call("move", "&room=%s&n=%d&move=%d" % [room, index, move], func(reply):
		_sending = false
		_apply(reply)
		_schedule(), func(error):
		_sending = false
		if error == "network":
			get_tree().create_timer(POLL).timeout.connect(send.bind(index, move)) # ulangi
		else:
			game.hint(explain(error))
			_schedule())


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
			UI.section(popup.body, "crown" if rank <= 3 else "star",
				"#%d  %s%s" % [rank, p.get("n", ""), UI.s("  (kamu)", "  (you)") if p.get("me", false) else ""], color,
				UI.s("%d poin  •  menang %d  seri %d  kalah %d", "%d pts  •  wins %d  draws %d  losses %d") % [p.get("s", 0), p.get("w", 0), p.get("d", 0), p.get("l", 0)])
		popup.button(UI.s("Tutup", "Close"), UI.GREY)
		game.show_popup(popup))
