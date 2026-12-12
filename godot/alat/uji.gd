extends Node
# Uji alur tanpa layar: akhir permainan, urungkan, bahasa, promosi, dan mabar dua pemain ke server asli.
#   godot --headless --path godot res://alat/uji.tscn      (butuh internet; harus "GAGAL: 0")

var failed := 0


func check(ok: bool, name: String) -> void:
	print("ok  " if ok else "GAGAL  ", name)
	if not ok:
		failed += 1


func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func until(done: Callable, limit := 40.0) -> bool:
	while not done.call() and limit > 0:
		await wait(0.5)
		limit -= 0.5
	return done.call()


func open_app(file: String) -> Node:
	var app: Node = load("res://main.tscn").instantiate()
	app.config_path = file
	DirAccess.remove_absolute(file)
	add_child(app)
	app.dismiss()
	return app


func play(app: Node, list: Array) -> void:
	for pair in list:
		app.tap_square(pair[0])
		app.tap_square(pair[1])


func _ready() -> void:
	var log_text := "## 2.3.0 (2026-12-20)\n• C\n\n## 2.2.10 (2026-12-14)\n• B\n\n## 2.2.9 (2026-12-13)\n• A\n"
	var list: Array = preload("res://update.gd").missed(log_text, "2.2.9")
	check(list.size() == 2 and list[0][0] == "2.3.0" and list[1][2] == "• B", "catatan semua versi yang terlewat")
	var a := open_app("user://uji-a.cfg")
	a.new_game(0)
	play(a, [[52, 36], [12, 28]])
	a.undo()
	check(a.moves.size() == 1 and a.pref("moves", "") != "", "urungkan dan simpan")
	a.show_menu()
	a.resume_game()
	check(a.moves.size() == 1, "lanjutkan permainan")
	a.new_game(0)
	play(a, [[53, 45], [12, 28], [54, 38], [3, 39]])
	check(a.over and a.pref("moves", null) == null, "skakmat mengakhiri permainan")
	await wait(3.0) # menang: popup menunggu konfeti
	check(is_instance_valid(a.popup), "popup hasil muncul")
	a.new_game(0)
	a.set_language(1)
	check(UI.english and a.playing, "ganti bahasa saat bermain")
	a.set_language(0)
	a.new_game(0)
	# h4 g5 hxg5 h6 gxh6 Bg7 hxg7 Nf6 gxh8=?
	play(a, [[55, 39], [14, 30], [39, 30], [15, 23], [30, 23], [5, 14], [23, 14], [6, 21], [14, 7]])
	check(is_instance_valid(a.popup) and a.moves.size() == 8, "popup promosi")
	a.dismiss()
	a.show_menu()

	var b := open_app("user://uji-b.cfg")
	a.set_pref("nama", "UjiA")
	b.set_pref("nama", "UjiB")
	a.online._enter("create", "")
	check(await until(func(): return a.online.room != ""), "buat room")
	b.online._enter("join", "&room=" + a.online.room)
	check(await until(func(): return b.playing and a.playing), "gabung room")
	play(a, [[52, 36]])
	check(await until(func(): return b.moves.size() == 1), "langkah sampai ke lawan")
	play(b, [[12, 28]])
	check(await until(func(): return a.moves.size() == 2), "balasan sampai")
	b.show_menu()
	check(await until(func(): return a.over), "lawan menyerah terdeteksi")
	a.online.leaderboard()
	check(await until(func(): return is_instance_valid(a.popup) and a.popup.body.get_child_count() > 0), "papan skor")
	print("GAGAL: ", failed)
	get_tree().quit(1 if failed else 0)
