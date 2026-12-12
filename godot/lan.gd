extends Node
# Mabar satu WiFi tanpa internet: HP pembuat room menjadi server kecil dengan protokol yang sama
# dengan server/Code.gs, jadi online.gd dipakai apa adanya. Satu room per HP, tanpa skor.

const PORT := 8642
const IDLE_MS := 120000
const RESULTS := ["", "checkmate", "stalemate", "material", "fifty"]

var room := {} # {} = belum ada room
var _server := TCPServer.new()
var _clients: Array = [] # [peer, teks, waktu masuk]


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


func _process(_delta: float) -> void:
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
		room = {"status": "waiting", "ids": {"w": id}, "names": {"w": nick}, "seen": {}, "moves": [], "result": null, "winner": null}
		return _view("w")
	if room.is_empty():
		return _fail("room")
	if action == "watch":
		return _view("s")
	if action == "join" and room.ids.get("b") != id:
		if room.status != "waiting" or room.ids.w == id:
			return _fail("full")
		room.ids.b = id
		room.names.b = nick
		room.status = "playing"
		room.seen = {"w": Time.get_ticks_msec(), "b": Time.get_ticks_msec()}
	var me := "w" if room.ids.w == id else "b" if room.ids.get("b") == id else ""
	if me == "":
		return _fail("player")
	var foe := "b" if me == "w" else "w"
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


func _view(me: String) -> Dictionary:
	return {"ok": true, "room": "LAN", "color": me, "status": room.status, "moves": room.moves,
		"white": room.names.w, "black": room.names.get("b"), "result": room.result, "winner": room.winner}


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
