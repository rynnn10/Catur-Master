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
	app.online.fair = false # warna tidak diundi: urutan langkah tes pasti
	app.dismiss()
	return app


func play(app: Node, list: Array) -> void:
	for pair in list:
		app.tap_square(pair[0])
		app.tap_square(pair[1])


# room satu WiFi lewat 127.0.0.1: tuan rumah, lawan, lalu penonton
func lan(a: Node, b: Node) -> void:
	var c := open_app("user://uji-c.cfg")
	a.show_menu()
	b.show_menu()
	check(not a.sound._music.stream_paused and a.sound._music.playing, "musik di halaman utama")
	a.online.host_lan()
	check(await until(func(): return a.online.room == "LAN", 10), "room WiFi dibuat")
	var address: String = "http://127.0.0.1:%d/" % a.online.Lan.PORT
	b.online._enter(address, "join", "&room=LAN")
	check(await until(func(): return b.playing and a.playing, 10), "gabung satu WiFi")
	play(a, [[52, 36]])
	check(await until(func(): return b.moves.size() == 1, 10), "langkah WiFi sampai")
	var sent := Time.get_ticks_msec()
	play(b, [[12, 28]])
	while a.moves.size() < 2 and Time.get_ticks_msec() - sent < 5000:
		await get_tree().process_frame
	var delay := Time.get_ticks_msec() - sent
	check(delay < 600, "balasan WiFi sampai dalam %d ms" % delay)
	b.online.send_chat(1, "halo")
	check(await until(func(): return is_instance_valid(a.bubbles[1]), 10), "pesan dan emot sampai")
	# langkah lewat Firebase diterapkan dulu, server yang tertinggal tidak memundurkannya
	b.online._on_fire("put", {"path": "/m/k2", "data": float(Chess.move(62, 45))})
	check(b.moves.size() == 3, "langkah dari Firebase diterapkan")
	b.online._on_fire("put", {"path": "/", "data": {"m": {"k9": 1.0}, "c": {"k77": "0|w|cepat"}}})
	check(b.moves.size() == 3 and is_instance_valid(b.bubbles[0]), "pesan dari Firebase tampil")
	await get_tree().create_timer(1.0).timeout
	check(b.moves.size() == 3, "server yang tertinggal tidak memundurkan")
	play(a, [[62, 45]])
	check(await until(func(): return a.moves == b.moves, 10), "langkah ketiga sampai")
	# bidak dibawa tangan: diam dulu, lalu diletakkan
	a.board.table.step(0.0)
	var players: Array = a.board.table.players()
	check(players[0].type != players[1].type, "karakter kedua pemain berbeda")
	a.board.anim_time = 0.0
	a.board.table._move = [-1, -1]
	a.board.table.step(0.1)
	check(a.board.table.carrying() and a.board.anim_time == 0.0, "bidak menunggu tangan")
	for player in players:
		player.t = a.board.table.MOVE_TIME
	a.board.anim_time = 0.0
	a.board.table._move = [-1, -1]
	a.board.table.step(a.board.table.MOVE_TIME * 0.5) # tengah perjalanan
	for i in 4:
		a.board.table._process(0.1)
	var mover: int = 0 if a.board.pieces[a.board.last_to] > 0 else 1
	check(players[mover].miss < 0.45, "jari menjepit bidak yang dibawa, selisih %.2f" % players[mover].miss)
	var Stats := preload("res://stats.gd")
	check(Stats.line(60, 0, -1, 0) == "FPS 60" and Stats.line(30, 200, 80, 34.5).contains("34.5"), "info performa melewati yang tidak terbaca")
	var parts: int = a.board.table.get_children().filter(func(n): return n is MeshInstance3D).size()
	check(parts > 0 and parts <= 8, "perabot digabung jadi %d gambar" % parts)
	a.board.table.step(2.0)
	check(not a.board.table.carrying() and a.board.anim_time == 1.0, "bidak diletakkan")
	# lengan pemain meja: pergelangan sampai ke tujuan yang terjangkau
	var table: Node3D = a.board.table
	var bones: Skeleton3D = table._players[1].bones
	var arm: Dictionary = table._players[1].arms[0]
	var goal: Vector3 = bones.global_transform * bones.get_bone_global_pose(arm.upper).origin + Vector3(0.4, -1.2, 1.4)
	table._solve(bones, arm, goal, Vector3.DOWN)
	var miss := (bones.global_transform * bones.get_bone_global_pose(arm.wrist).origin).distance_to(goal)
	check(miss < 0.1, "tangan pemain sampai ke tujuan, selisih %.2f" % miss)
	c.online._enter(address, "join", "&room=LAN")
	check(await until(func(): return is_instance_valid(c.popup), 10), "room penuh menawarkan nonton")
	c.online._enter(address, "watch", "&room=LAN")
	check(await until(func(): return c.playing and c.watching and c.moves.size() == 3, 10), "penonton melihat permainan")
	c.tap_square(62)
	check(c.selected == -1, "penonton tidak bisa jalan")
	check(await until(func(): return a.watchers.size() == 1 and a.watch_button.visible, 10), "pemain tahu ada penonton")
	b.show_menu()
	check(await until(func(): return a.over and c.over, 10), "akhir permainan sampai ke penonton")
	# putar ulang dan akhir permainan
	check(a.review_bar.visible and not a.play_bar.visible, "selesai: tombol bermain diganti")
	a.replay_popup(3)
	check(is_instance_valid(a.popup) and not a.popup.cancelable and a.popup.find_children("*", "Control", true, false).any(func(n): return n is Widgets.Demo and n.steps.size() == 1), "selesai: hanya langkah penentu")
	check(c.board.theme_index == a.board.theme_index and not c.theme_button.visible, "penonton ikut tema room")
	check(c.profile.stat("nonton") == 1 and c.profile.stat("main") == 0 and a.profile.stat("menang_online") == 2, "statistik pencapaian")
	check(a.online.Lan.resolve("7", ["192.168.43.1"]) == "192.168.43.7" and a.online.Lan.resolve("x", []) == "", "alamat WiFi")
	# bidak termakan menyingkir sendiri ke samping, tangan hanya membawa bidaknya
	a.new_game(a.PVP)
	play(a, [[52, 36], [11, 27], [36, 27]])
	a.replay_popup(3)
	check(a.popup.find_children("*", "Control", true, false).any(func(n): return n is Widgets.Demo and n.steps.size() == 3 and n.pieces.size() == 32), "putar ulang 3 langkah terakhir")
	a.dismiss()
	check(a.board.dead == [-1] and a.board.ghost_time == 0.0, "bidak termakan masih di petak")
	check(await until(func(): return a.board.ghost_time == 1.0 and a.board.anim_time == 1.0, 5), "lalu menyingkir")
	check(a.board.grave_position(0).x > 4.6, "tempatnya di samping papan")
	# jam catur
	a.set_pref("waktu", 1)
	a.new_game(a.PVP)
	check(a.tc == 1 and a.clock == [180.0, 180.0], "jam 3+2 terpasang")
	play(a, [[52, 36]])
	check(await until(func(): return a.clock[1] < 179.9, 5), "jam hitam berjalan sesudah langkah pertama")
	play(a, [[12, 28]])
	check(a.clock[0] == 180.0 + 0.0 or a.clock[0] > 179.0, "jam putih utuh")
	a.show_menu()
	a.resume_game()
	check(a.tc == 1 and a.clock[1] < 182.0, "sisa waktu tersimpan")
	a.clock[0] = 0.05
	check(await until(func(): return a.over, 5), "waktu habis mengakhiri permainan")
	a.set_pref("waktu", 0)
	Donasi.popup(a)
	check(is_instance_valid(a.popup) and load("res://ikon/qr-saweria.png") != null and Donasi.URL == "https://saweria.co/rynnnn10", "popup donasi")
	a.dismiss()
	c.show_menu()


func _ready() -> void:
	var log_text := "## 2.3.0 (2026-12-20)\n• C\n\n## 2.2.10 (2026-12-14)\n• B\n\n## 2.2.9 (2026-12-13)\n• A\n"
	for i in range(1, 5):
		var song: AudioStreamWAV = preload("res://sfx.gd")._compose(i)
		check(song.loop_end < song.data.size() / 2, "batas ulang lagu %d di dalam data" % i)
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
	await wait(0.3)
	check(UI.english and a.playing and a.root.modulate.a == 1.0 and is_instance_valid(a.popup), "ganti bahasa saat bermain")
	a.set_language(0)
	await wait(0.3)
	a.dismiss()
	a.profile.use_photo("res://icon.png")
	check(a.pref("avatar", 0) == -1 and FileAccess.file_exists(a.profile.PHOTO), "foto profil")
	a.dismiss()
	a.new_game(0)
	# h4 g5 hxg5 h6 gxh6 Bg7 hxg7 Nf6 gxh8=?
	play(a, [[55, 39], [14, 30], [39, 30], [15, 23], [30, 23], [5, 14], [23, 14], [6, 21], [14, 7]])
	check(is_instance_valid(a.popup) and a.moves.size() == 8, "popup promosi")
	a.dismiss()
	a.show_menu()

	var b := open_app("user://uji-b.cfg")
	a.online.leaderboard() # sebelum pernah masuk room: dulu selalu "tidak terhubung"
	check(await until(func(): return is_instance_valid(a.popup)), "papan skor sebelum masuk room")
	a.dismiss()
	a.set_pref("nama", "UjiA")
	b.set_pref("nama", "UjiB")
	a.online._enter(a.online.server, "create", "")
	check(await until(func(): return a.online.room != ""), "buat room")
	b.online._enter(b.online.server, "join", "&room=" + a.online.room)
	check(await until(func(): return b.playing and a.playing), "gabung room")
	play(a, [[52, 36]])
	check(await until(func(): return b.moves.size() == 1), "langkah sampai ke lawan")
	play(b, [[12, 28]])
	check(await until(func(): return a.moves.size() == 2), "balasan sampai")
	b.show_menu()
	check(await until(func(): return a.over), "lawan menyerah terdeteksi")
	await lan(a, b)
	a.show_menu()
	a.online.leaderboard()
	check(await until(func(): return is_instance_valid(a.popup) and a.popup.body.get_child_count() > 0), "papan skor")
	print("GAGAL: ", failed)
	get_tree().quit(1 if failed else 0)
