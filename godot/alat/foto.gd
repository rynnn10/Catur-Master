extends Node
# Debug tanpa HP: jalankan game, mainkan beberapa adegan, simpan tangkapan layar, keluar.
#   godot --path godot res://alat/foto.tscn -- <folder keluaran>

var main: Node
var out := "user://foto"


func shot(name: String, wait := 1.6) -> void:
	await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(name + ".png"))


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	main = load("res://main.tscn").instantiate()
	main.config_path = "user://foto.cfg" # simpanan terpisah dari permainan asli
	DirAccess.remove_absolute(main.config_path)
	add_child(main)
	await shot("00-intro", 0.9)
	await shot("01-riwayat")
	main.dismiss()
	await shot("02-menu", 2.5)
	main.profile.open()
	await shot("02b-profil")
	main.profile.achievements()
	await shot("02c-capaian")
	main.online.lobby()
	await shot("02d-mabar")
	main.online.join_popup()
	await shot("02e-gabung")
	main.choose_level()
	await shot("03-level")
	main.new_game(0)
	await shot("04-papan", 2.0)
	for pair in [[52, 36], [11, 27], [36, 27]]: # e4 d5 exd5
		main.tap_square(pair[0])
		main.tap_square(pair[1])
		await get_tree().create_timer(0.6).timeout
	main.tap_square(3)
	await shot("05-main")
	main.show_themes()
	await shot("06-tema")
	main.show_settings()
	await shot("07-setelan")
	main.updater._offer("2.3.0", [["2.3.0", "2026-12-14", "• Ikon baru\n• Musik lebih keras"], ["2.2.9", "2026-12-13", "• Perbaikan suara"]])
	await shot("07b-update")
	main.show_settings()
	await shot("07c-animasi", 0.14)
	main.show_guide()
	await shot("08-panduan")
	main.dismiss()
	main.level = 2
	main.new_game(1)
	main.tap_square(52)
	main.tap_square(36)
	await shot("09-komputer", 3.0)
	print("komputer membalas: ", main.moves.size() == 2)
	get_tree().quit()
