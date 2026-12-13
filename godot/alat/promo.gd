extends Node
# Rekaman video promosi: permainan biasa tanpa tulisan iklan. Dijalankan lewat promosi/buat.py.
#   godot --path godot --write-movie <keluaran.avi> --fixed-fps 30 res://alat/promo.tscn

# skakmat cendekia: e4 e5 Gc4 Kc6 Mh5 Kf6 Mxf7#
const MOVES := [[52, 36], [12, 28], [61, 34], [1, 18], [59, 31], [6, 21], [31, 13]]


func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _ready() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	main.config_path = "user://promo.cfg" # simpanan terpisah dari permainan asli
	DirAccess.remove_absolute(main.config_path)
	add_child(main)
	main.set_pref("suasana", 1)
	main.set_pref("karakter", 1)
	main.set_pref("karakter_lawan", 3)
	await wait(0.5)
	main.dismiss()
	for label: Label in main.find_children("*", "Label", true, false): # versi editor tidak ikut direkam
		label.text = label.text.replace("  •  v0.0.0", "")
	await wait(4.0) # halaman utama
	main.dismiss()
	main.player = 1
	main.new_game(main.PVP)
	await wait(2.0)
	for move in MOVES:
		main.tap_square(move[0])
		await wait(0.5)
		main.tap_square(move[1])
		await wait(2.2)
	await wait(4.0) # skakmat dan hujan kertas
	get_tree().quit()
