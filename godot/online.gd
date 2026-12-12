extends Node
# Mabar lewat server Google Apps Script (server/Code.gs): room, keadaan berkala, papan skor.

const POLL := 2.0

var game # main.gd
var room := "" # "" = tidak sedang mabar
var server := ""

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
			return UI.s("Server tidak bisa dihubungi. Periksa internet.", "Cannot reach the server. Check your internet.")
	return UI.s("Server menolak: ", "Server refused: ") + code


func _call(action: String, extra: String, done: Callable, failed: Callable) -> void:
	_queue.append({"url": "%s?action=%s&id=%s&name=%s%s" % [server, action, game.player_id(), str(game.pref("nama", "")).uri_encode(), extra],
		"ticket": _session, "done": done, "failed": failed})
	_next()


func _next() -> void:
	if _busy or _queue.is_empty():
		return
	_busy = true
	var job: Dictionary = _queue.pop_front()
	var http := HTTPRequest.new()
	http.timeout = 25
	add_child(http)
	http.request_completed.connect(func(result, code, _headers, body):
		http.queue_free()
		_busy = false
		var reply = JSON.parse_string(body.get_string_from_utf8()) if result == HTTPRequest.RESULT_SUCCESS and code == 200 else null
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


func _ready_server() -> bool:
	if server != "":
		return true
	game.show_popup(GamePopup.new(UI.s("Mabar Belum Aktif", "Online Not Set Up"), "online", UI.SKY)
		.message(UI.s("Server mabar belum dipasang pada versi ini.", "This build has no multiplayer server yet."))
		.button("OK", "", UI.GREY))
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
	if not _ready_server():
		return
	var popup := GamePopup.new(UI.s("Mabar Online", "Play Online"), "online", UI.SKY).message(UI.s("Tantang temanmu. Menang +30 skor.", "Challenge a friend. A win gives +30."))
	var nick := _field(UI.s("Nama pemain", "Player name"), str(game.pref("nama", "")), 16)
	var code := _field(UI.s("Kode room (5 angka)", "Room code (5 digits)"), "", 5)
	code.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	popup.body.add_child(nick)
	popup.body.add_child(code)
	popup.add_button(UI.s("Buat room baru", "Create a room"), "sparkle", UI.GREEN, func():
		game.set_pref("nama", nick.text.strip_edges())
		popup.close()
		_enter("create", ""))
	popup.add_button(UI.s("Gabung pakai kode", "Join with code"), "swords", UI.PURPLE, func():
		if code.text.length() != 5 or not code.text.is_valid_int():
			game.hint(UI.s("Isi 5 angka kode room.", "Enter the 5-digit room code."))
			return
		game.set_pref("nama", nick.text.strip_edges())
		popup.close()
		_enter("join", "&room=" + code.text))
	popup.button(UI.s("Batal", "Cancel"), "", UI.GREY)
	game.show_popup(popup)


func _enter(action: String, extra: String) -> void:
	_stop()
	game.hint(UI.s("Menghubungi server…", "Contacting server…"))
	_call(action, extra, func(reply):
		room = str(reply.get("room", ""))
		_errors = 0
		if reply.get("status") == "waiting":
			_show_waiting()
		_apply(reply)
		_schedule(), func(error): game.hint(explain(error)))


func _show_waiting() -> void:
	var code := room
	_waiting = GamePopup.new(UI.s("Menunggu Lawan", "Waiting for Opponent"), "online", UI.PURPLE).message(UI.s("Berikan kode ini ke temanmu:", "Give this code to your friend:"))
	UI.shiny(_waiting.body, code, 46)
	_waiting.add_button(UI.s("Kirim kode", "Send code"), "share", UI.GREEN, func():
		game.share_text(UI.s("Ayo mabar Catur Master! Kode room: ", "Play Catur Master with me! Room code: ") + code + "\n" + game.PAGE))
	_waiting.button(UI.s("Batalkan", "Cancel"), "", UI.GREY, leave)
	_waiting.cancelable = false
	game.show_popup(_waiting)


func _apply(reply: Dictionary) -> void:
	var status := str(reply.get("status", ""))
	if status == "waiting":
		return
	var me := 1 if reply.get("color") == "w" else -1
	if not _started:
		_started = true
		_waiting = null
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
	_call("state", "&room=" + room, func(reply):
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
	_stop()
	_call("leave", "&room=" + leaving, func(_r): pass, func(_e): pass)


func _stop() -> void:
	_session += 1
	room = ""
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
	_call("top", "", func(reply):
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
		popup.button(UI.s("Tutup", "Close"), "", UI.GREY)
		game.show_popup(popup), func(error): game.hint(explain(error)))
