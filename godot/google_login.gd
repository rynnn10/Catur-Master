extends Node
# "Masuk dengan Google" lewat pusat login (login/Login.gs). Berdiri sendiri: game lain cukup menyalin berkas ini,
# panggil open_page(), minta pemain mengetik kode, lalu claim(kode) -> {"ok": true, "ticket": ...}.
# Tiket diperiksa di server game (lihat login/PANDUAN.md), jangan dipercaya di sisi HP.

const HUB := "https://script.google.com/macros/s/AKfycbwTsvT8q8z2nhjMuwmAtraa9ixeSGZa6xlFNjIC_QAuszrqKH_psbNaIOK7H4UCg4yx-A/exec"

var _state := ""


func open_page() -> void:
	if _state == "": # dibuka lagi: pakai nomor yang sama
		_state = Crypto.new().generate_random_bytes(16).hex_encode()
	OS.shell_open(HUB + "?start=" + _state)


func ready_check(done: Callable) -> void:
	_ask("?ready=1", func(reply): done.call(reply.get("ready", false)))


func claim(kode: String, done: Callable) -> void:
	_ask("?claim=%s&kode=%s" % [_state, kode.uri_encode()], func(reply):
		if reply.get("ok", false):
			_state = ""
		done.call(reply))


func _ask(query: String, done: Callable) -> void:
	var http := HTTPRequest.new()
	http.timeout = 25
	add_child(http)
	http.request_completed.connect(func(result, code, _headers, body):
		http.queue_free()
		var reply = JSON.parse_string(body.get_string_from_utf8()) if result == HTTPRequest.RESULT_SUCCESS and code == 200 else null
		done.call(reply if reply is Dictionary else {"ok": false, "error": "network"}))
	if http.request(HUB + query) != OK:
		http.queue_free()
		done.call({"ok": false, "error": "network"})
