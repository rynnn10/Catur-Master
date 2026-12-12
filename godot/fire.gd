extends RefCounted
# Satu sambungan HTTPS tetap ke Firebase Realtime Database (tanpa SDK).
# Dipakai dua cara: antrean permintaan tulis/baca (request), atau satu aliran perubahan (listen, SSE).
# Semua permintaan di sini aman diulang (GET/PUT/PATCH/DELETE), jadi sambungan putus cukup dicoba lagi.

# Disalin dari proyek Monopoli; alamat database dibaca dari data/firebase.txt (tidak masuk git).

var client := HTTPClient.new()
var host := address()
var queue: Array[Dictionary] = []  # {method, path, body, done}
var stream := ""  # path yang diikuti
var on_event := Callable()  # (jenis, data)
var sent := false
var buffer := PackedByteArray()
var idle := 0.0  # lama tanpa kabar
var rest := 0.0  # jeda sesudah gagal
var fails := 0


static func address() -> String:
	return FileAccess.get_file_as_string("res://data/firebase.txt").strip_edges()


func request(method: int, path: String, body := "", done := Callable()) -> void:
	queue.append({"method": method, "path": "/%s.json" % path, "body": body, "done": done})


func listen(path: String, callback: Callable) -> void:
	stream = "/%s.json" % path
	on_event = callback


func close() -> void:
	client.close()
	queue.clear()
	stream = ""
	sent = false


func poll(delta: float) -> void:
	if stream == "" and queue.is_empty():
		return
	rest -= delta
	idle += delta
	client.poll()
	match client.get_status():
		HTTPClient.STATUS_DISCONNECTED:
			if rest <= 0.0:
				sent = false
				idle = 0.0
				if client.connect_to_host(host, 443, TLSOptions.client()) != OK:
					_retry()
		HTTPClient.STATUS_RESOLVING, HTTPClient.STATUS_CONNECTING, HTTPClient.STATUS_REQUESTING:
			if idle > 12.0:
				_retry()
		HTTPClient.STATUS_CONNECTED:
			if not sent:
				_send()
			elif stream == "":
				_finish()
			else:
				_retry()  # server menutup aliran
		HTTPClient.STATUS_BODY:
			_read()
		_:  # gagal terhubung / sambungan putus
			_retry()


func _send() -> void:
	var headers := ["User-Agent: caturmaster"]
	var err: int
	if stream != "":
		headers.append("Accept: text/event-stream")
		err = client.request(HTTPClient.METHOD_GET, stream, headers)
	else:
		var q: Dictionary = queue[0]
		headers.append("Content-Type: application/json")
		err = client.request(q.method, q.path, headers, q.body)
	sent = err == OK
	idle = 0.0
	buffer = PackedByteArray()
	if not sent:
		_retry()


func _read() -> void:
	var code := client.get_response_code()
	if code == 307 or code == 302:  # Firebase memindahkan ke server lain
		var to: String = client.get_response_headers_as_dictionary().get("Location", "")
		if to != "":
			host = to.get_slice("/", 2)
		_retry()
		return
	if stream != "" and code != 200:
		on_event.call("error", code)
		_retry()
		return
	var chunk := client.read_response_body_chunk()
	if chunk.is_empty():
		if idle > (75.0 if stream != "" else 12.0):  # aliran sehat mengirim keep-alive tiap 30 detik
			_retry()
		return
	idle = 0.0
	buffer.append_array(chunk)
	if stream == "":
		return
	fails = 0
	var at := 0
	while true:  # satu peristiwa diakhiri baris kosong
		var end := buffer.find(10, at)
		while end >= 0 and end + 1 < buffer.size() and buffer[end + 1] != 10:
			end = buffer.find(10, end + 1)
		if end < 0 or end + 1 >= buffer.size():
			break
		_event(buffer.slice(at, end).get_string_from_utf8())
		if stream == "":
			return  # ditutup oleh penerima peristiwa
		at = end + 2
	buffer = buffer.slice(at)


func _event(text: String) -> void:
	var kind := ""
	var data = null
	for line in text.split("\n"):
		if line.begins_with("event: "):
			kind = line.substr(7)
		elif line.begins_with("data: "):
			data = JSON.parse_string(line.substr(6))
	if kind == "put" or kind == "patch":
		on_event.call(kind, data)


# Jawaban permintaan sudah lengkap.
func _finish() -> void:
	sent = false
	fails = 0
	var code := client.get_response_code()
	var q: Dictionary = queue.pop_front()
	var data = JSON.parse_string(buffer.get_string_from_utf8()) if not buffer.is_empty() else null
	buffer = PackedByteArray()
	if q.done.is_valid():
		q.done.call(code, data)


func _retry() -> void:
	client.close()
	sent = false
	buffer = PackedByteArray()
	fails += 1
	rest = 0.0 if fails == 1 else 1.0  # sambungan lama yang ditutup server: langsung ulangi
