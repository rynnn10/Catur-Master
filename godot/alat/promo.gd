extends Node
# Rekaman video promosi: cuplikan permainan tanpa tulisan iklan. Dijalankan lewat promosi/buat.py.
#   godot --path godot --write-movie <keluaran.avi> --fixed-fps 30 res://alat/promo.tscn

# skakmat cendekia: e4 e5 Gc4 Kc6 Mh5 Kf6 Mxf7#
const MOVES := [[52, 36], [12, 28], [61, 34], [1, 18], [59, 31], [6, 21], [31, 13]]
# cuplikan: [tempat, tema papan, karakter putih, karakter hitam, sudut awal]
const SHOWS := [[1, 1, 1, 3, 25.0], [2, 2, 4, 0, 140.0], [3, 3, 2, 1, 300.0]]


func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _ready() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	main.config_path = "user://promo.cfg" # simpanan terpisah dari permainan asli
	DirAccess.remove_absolute(main.config_path)
	add_child(main)
	main.set_pref("karakter", 1)
	main.set_pref("karakter_lawan", 3)
	await wait(0.5)
	main.dismiss()
	for label: Label in main.find_children("*", "Label", true, false): # versi editor tidak ikut direkam
		label.text = label.text.replace("  •  v0.0.0", "")
	await wait(5.0) # halaman utama
	main.dismiss()
	# papan berputar di tiap tempat, tanpa menu
	main.menu.visible = false
	var board = main.board
	for show in SHOWS:
		board.set_scenery(show[0])
		board.apply_theme(show[1])
		board.table.set_players(show[2], show[3])
		board.menu_yaw = show[4]
		board.menu_zoom = 0.78
		await wait(2.4)
	board.menu_zoom = 1.0
	# satu pertandingan dengan jam, sudut kamera berganti
	main.set_pref("suasana", 1)
	main.set_pref("theme", 0)
	main.set_pref("waktu", 3)
	main.player = 1
	main.new_game(main.PVP)
	await wait(1.5)
	for i in MOVES.size():
		if i == 2 or i == 4:
			main.next_camera()
		if i == 6:
			main.next_camera() # kembali ke sudut utama untuk skakmat
		main.tap_square(MOVES[i][0])
		await wait(0.5)
		main.tap_square(MOVES[i][1])
		await wait(2.0)
	await wait(3.5) # skakmat dan hujan kertas
	get_tree().quit()
