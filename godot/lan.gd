extends Node
# Mabar satu WiFi tanpa internet: HP pembuat room menjadi server kecil dengan protokol yang sama
# dengan server/Code.gs, jadi online.gd dipakai apa adanya. Satu room per HP, tanpa skor.

const PORT := 8642
const BEACON_PORT := 8643 # siaran "ada room" supaya HP lain menemukannya sendiri
const TAG := "CATURMASTER"
const IDLE_MS := 120000
# [detik per pemain, tambahan per langkah]; sama dengan CLOCKS di server/Code.gs
const CLOCKS := [[0, 0], [180, 2], [600, 0], [900, 10], [1800, 0]]
const RESULTS := ["", "checkmate", "stalemate", "material", "fifty"]

var room := {} # {} = belum ada room
var _server := TCPServer.new()
var _clients: Array = [] # [peer, teks, waktu masuk]
var _beacon := PacketPeerUDP.new()
var _next_beacon := 0


func start() -> bool:
	room = {}
	return _server.is_listening() or _server.listen(PORT) == OK


# alamat IPv4 jaringan rumah HP ini, 192.168.* lebih dulu
static func addresses() -> Array:
	var found: Array = []
	for ip in IP.get_local_addresses():
		var p: PackedStringArray = ip.split(".")
		if p.size() == 4 and (p[0] == "10" or (p[0] == "192" and p[1] == "168") or (p[0] == "172" and int(p[1]) >= 16 and int(p[1]) <= 31)):
			found.append(ip)
	found.sort_custom(func(a, b): return a.begins_with("192.168.") and not b.begins_with("192.168."))
	return found


# "192.168.1.5", atau cukup angka terakhirnya ("5") bila satu WiFi
static func resolve(text: String, mine: Array) -> String:
	text = text.strip_edges()
	if text.split(".").size() == 4 and text.is_valid_ip_address():
		return text
	if text.is_valid_int() and int(text) > 0 and int(text) < 255 and not mine.is_empty():
		return "%s.%d" % [mine[0].get_slice(".", 0) + "." + mine[0].get_slice(".", 1) + "." + mine[0].get_slice(".", 2), int(text)]
	return ""


func _announce() -> void:
	if room.is_empty() or room.status == "done" or Time.get_ticks_msec() < _next_beacon:
		return
	_next_beacon = Time.get_ticks_msec() + 1000
	_beacon.set_broadcast_enabled(true)
	var targets := ["255.255.255.255"]
	for ip in addresses():
		targets.append(ip.get_slice(".", 0) + "." + ip.get_slice(".", 1) + "." + ip.get_slice(".", 2) + ".255")
	for target in targets:
		_beacon.set_dest_address(target, BEACON_PORT)
		_beacon.put_packet(("%s|%s|%s" % [TAG, room.status, room.names.w]).to_utf8_buffer())


func _process(_delta: float) -> void:
	_announce()
	while _server.is_listening() and _server.is_connection_available():
		_clients.append([_server.take_connection(), "", Time.get_ticks_msec()])
	for c in _clients.duplicate():
		var peer: StreamPeerTCP = c[0]
		peer.poll()
		var waiting := peer.get_available_bytes() if peer.get_status() == StreamPeerTCP.STATUS_CONNECTED else 0
		if waiting > 0:
			c[1] += peer.get_utf8_string(mini(waiting, 4096))
		if "\r\n\r\n" in c[1]:
			_respond(peer, c[1].get_slice("\r\n", 0))
			_clients.erase(c)
		elif c[1].length() > 4096 or Time.get_ticks_msec() - c[2] > 5000:
			_clients.erase(c)


# "GET /?action=join&id=... HTTP/1.1"
func _respond(peer: StreamPeerTCP, line: String) -> void:
	var query := {}
	for pair in line.get_slice(" ", 1).get_slice("?", 1).split("&", false):
		query[pair.get_slice("=", 0)] = pair.get_slice("=", 1).uri_decode()
	var body := JSON.stringify(handle(query)).to_utf8_buffer()
	peer.put_data(("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % body.size()).to_utf8_buffer())
	peer.put_data(body)
	peer.disconnect_from_host()


static func _fail(code: String) -> Dictionary:
	return {"ok": false, "error": code}


func handle(q: Dictionary) -> Dictionary:
	var id := str(q.get("id", ""))
	if id.length() < 16 or id.length() > 64:
		return _fail("id")
	var nick := str(q.get("name", "")).replace("<", "").replace(">", "").strip_edges().left(16)
	if nick == "":
		nick = "Pemain"
	var action := str(q.get("action", ""))
	if action == "create":
		room = {"status": "waiting", "ids": {"w": id}, "names": {"w": nick}, "codes": {"w": str(q.get("code", "")).left(8)}, "chars": {"w": _char(q)}, "spin": false, "tc": clampi(int(str(q.get("clock", "0"))), 0, CLOCKS.size() - 1), "time": {}, "at": 0, "look": [clampi(int(str(q.get("theme", "0"))), 0, 99), clampi(int(str(q.get("venue", "0"))), 0, 3)], "chat": [], "watch": {}, "seen": {}, "moves": [], "result": null, "winner": null}
		return _view("w")
	if room.is_empty():
		return _fail("room")
	if action == "watch":
		if room.watch.has(id) or room.watch.size() < 30:
			room.watch[id] = {"n": nick, "c": str(q.get("code", "")).left(8), "t": Time.get_ticks_msec()}
		return _view("s")
	if action == "join" and room.ids.get("b") != id and not (room.status != "waiting" and room.ids.w == id):
		if room.status != "waiting" or room.ids.w == id:
			return _fail("full")
		room.ids.b = id
		room.names.b = nick
		room.codes.b = str(q.get("code", "")).left(8)
		room.chars.b = _char(q)
		if room.chars.b == room.chars.w: # dua pemain tidak boleh sama
			room.chars.b = (room.chars.w + 1) % 5
		if str(q.get("spin", "")) == "1": # undi siapa yang putih
			room.spin = true
			if randi() % 2 == 0:
				for key in ["ids", "names", "codes", "chars"]:
					var swap = room[key].w
					room[key].w = room[key].b
					room[key].b = swap
		room.status = "playing"
		room.time = {"w": CLOCKS[room.tc][0] * 1000, "b": CLOCKS[room.tc][0] * 1000}
		room.seen = {"w": Time.get_ticks_msec(), "b": Time.get_ticks_msec()}
	var me := "w" if room.ids.w == id else "b" if room.ids.get("b") == id else ""
	if me == "":
		return _fail("player")
	var foe := "b" if me == "w" else "w"
	if _flag(): # waktu habis diputuskan sebelum apa pun
		return _view(me)
	if action == "chat":
		room.chat.append({"k": str(q.get("k", "")).left(12), "c": me, "e": clampi(int(str(q.get("emo", "-1"))), -1, 5), "t": str(q.get("text", "")).left(60)})
		room.chat = room.chat.slice(-20)
		return _view(me)
	if action == "leave":
		if room.status == "waiting":
			room.status = "done"
		elif room.status == "playing":
			_finish(foe, "resign")
	elif room.status == "playing":
		var now := Time.get_ticks_msec()
		if now - room.seen[foe] > IDLE_MS:
			_finish(me, "timeout")
		else:
			room.seen[me] = now
			if action == "move":
				var error := _play(me, int(str(q.get("n", "-1"))), int(str(q.get("move", "-1"))))
				if error != "":
					return _fail(error)
	elif action == "move":
		return _fail("over")
	return _view(me)


static func _char(q: Dictionary) -> int:
	return clampi(int(str(q.get("char", "0"))), 0, 4)


# sisa waktu dalam milidetik; jam berjalan sesudah langkah pertama
func _left(color: String) -> int:
	if room.time.is_empty():
		return CLOCKS[room.tc][0] * 1000
	var running: bool = room.status == "playing" and not room.moves.is_empty() and color == ("b" if room.moves.size() % 2 else "w")
	return maxi(0, room.time[color] - (Time.get_ticks_msec() - room.at if running else 0))


func _flag() -> bool:
	var turn := "b" if room.moves.size() % 2 else "w"
	if room.tc == 0 or room.status != "playing" or room.moves.is_empty() or _left(turn) > 0:
		return false
	room.time[turn] = 0
	var winner := "w" if turn == "b" else "b"
	var position := Chess.start()
	for m in room.moves:
		position.make(m)
	var sign := 1 if winner == "w" else -1
	if Array(position.board).filter(func(v): return v * sign > 0).size() == 1:
		_finish("", "flagdraw")
	else:
		_finish(winner, "flag")
	return true


func _view(me: String) -> Dictionary:
	var watchers: Array = []
	for w in room.watch.values():
		if Time.get_ticks_msec() - w.t < 20000:
			watchers.append({"n": w.n, "c": w.c})
	return {"watchers": watchers, "tc": room.tc, "clock": [_left("w"), _left("b")], "theme": room.look[0], "venue": room.look[1], "ok": true, "room": "LAN", "color": me, "status": room.status, "moves": room.moves,
		"white": room.names.w, "black": room.names.get("b"), "result": room.result, "winner": room.winner, "chat": room.chat, "wc": room.codes.w, "bc": room.codes.get("b"), "wk": room.chars.w, "bk": room.chars.get("b"), "spin": room.spin}


func _play(me: String, n: int, m: int) -> String:
	if n != room.moves.size():
		return "sync"
	var position := Chess.start()
	var seen := {position.key(): 1}
	for old in room.moves:
		position.make(old)
		seen[position.key()] = seen.get(position.key(), 0) + 1
	if (position.turn == 1) != (me == "w"):
		return "turn"
	if m < 0 or not position.legal(Chess.from_of(m)).has(m):
		return "illegal"
	position.make(m)
	if room.tc > 0:
		if not room.moves.is_empty():
			room.time[me] = _left(me) + CLOCKS[room.tc][1] * 1000
		room.at = Time.get_ticks_msec()
	room.moves.append(m)
	var result := position.result()
	if result == Chess.PLAYING and seen.get(position.key(), 0) >= 2:
		_finish("", "repetition")
	elif result != Chess.PLAYING:
		_finish(me if result == Chess.MATE else "", RESULTS[result])
	return ""


func _finish(winner: String, result: String) -> void:
	room.status = "done"
	room.winner = winner if winner != "" else null
	room.result = result


# Daftar room yang sedang terbuka di WiFi yang sama; ketuk untuk bergabung.
class Scanner extends VBoxContainer:
	var _udp := PacketPeerUDP.new()
	var _rooms := {} # ip -> [tombol, terakhir terdengar]
	var _empty: Label
	var _lock = null
	var _chosen: Callable

	func _init(chosen: Callable) -> void:
		_chosen = chosen

	func _ready() -> void:
		_empty = UI.label(self, UI.s("Mencari…", "Searching…"), 13, UI.TEXT)
		if Engine.has_singleton("AndroidRuntime"): # sebagian HP membuang siaran tanpa kunci ini
			var activity = Engine.get_singleton("AndroidRuntime").getActivity()
			_lock = activity.getApplicationContext().getSystemService("wifi").createMulticastLock("catur")
			_lock.acquire()
		if _udp.bind(BEACON_PORT) != OK:
			_empty.text = UI.s("Tidak bisa mencari, ketik angkanya.", "Cannot search, type the number.")

	func _process(_delta: float) -> void:
		var now := Time.get_ticks_msec()
		while _udp.is_bound() and _udp.get_available_packet_count() > 0:
			var text := _udp.get_packet().get_string_from_utf8().left(80)
			var ip := _udp.get_packet_ip()
			if not text.begins_with(TAG + "|"):
				continue
			if not _rooms.has(ip):
				var button := UI.button(self, "", UI.SKY, _chosen.bind(ip))
				button.add_theme_font_size_override("font_size", 14)
				button.mouse_filter = Control.MOUSE_FILTER_PASS
				_rooms[ip] = [button, now]
			_rooms[ip][1] = now
			_rooms[ip][0].text = "%s  •  %s" % [text.get_slice("|", 2).left(16),
				UI.s("menunggu lawan", "waiting") if text.get_slice("|", 1) == "waiting" else UI.s("penuh, bisa nonton", "full, watch")]
		for ip in _rooms.keys():
			if now - _rooms[ip][1] > 4000:
				_rooms[ip][0].queue_free()
				_rooms.erase(ip)
		_empty.visible = _rooms.is_empty()

	func _exit_tree() -> void:
		_udp.close()
		if _lock != null:
			_lock.release()
