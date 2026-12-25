class_name Donasi
extends RefCounted
# Dukungan pengembang lewat Saweria, sama dengan Momo Games. Sukarela, tidak membuka fitur apa pun.
# Kode QR (ikon/qr-saweria.png) berisi URL ini; buat ulang bila URL diganti.

const URL := "https://saweria.co/rynnnn10"
const SHAPE := [" XX XX ", "XXXXXXX", "XXXXXXX", " XXXXX ", "  XXX  ", "   X   "]


# hati piksel berdenyut dengan hati-hati kecil beterbangan
class Hearts extends Control:
	var t := 0.0

	func _init() -> void:
		custom_minimum_size.y = 96
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		t += delta
		queue_redraw()

	func _draw() -> void:
		for i in 9:
			var f := fmod(t * 0.35 + i * 0.137, 1.0)
			_heart(Vector2(fmod(i * 67.0 + 23.0, size.x), size.y * (1.0 - f)), 2.0 + i % 3, Color(1, 0.55, 0.65, 0.8 * (1.0 - f)))
		_heart(size / 2.0, 8.0 * (1.0 + 0.12 * maxf(sin(t * 5.0), 0.0)), Color("ff4d6d"))

	func _heart(at: Vector2, px: float, color: Color) -> void:
		var corner := at - Vector2(7, 6) * px / 2.0
		for y in SHAPE.size():
			for x in 7:
				if SHAPE[y][x] == "X":
					draw_rect(Rect2(corner + Vector2(x, y) * px, Vector2(px, px)), color.lightened(0.45) if y == 1 and x == 1 else color)


static func popup(game, opened := false) -> void:
	var p := GamePopup.new(UI.s("Dukung Developer", "Support the Developer"), "heart", UI.PINK)
	p.instant = opened
	p.body.add_child(Hearts.new())
	p.message(UI.s("Terima kasih.", "Thank you.") if opened else UI.s("Dukung pengembangan game Catur Master", "Support the development of Catur Master"))
	var qr := TextureRect.new()
	qr.texture = load("res://ikon/qr-saweria.png")
	qr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	qr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	qr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	qr.custom_minimum_size.y = 150
	qr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.body.add_child(qr)
	UI.label(p.body, URL.trim_prefix("https://"), 12, UI.TEXT)
	p.add_button(UI.s("Dukung", "Support"), UI.AMBER, func():
		OS.shell_open(URL)
		popup(game, true))
	p.add_button(UI.s("Salin link", "Copy link"), UI.TEAL, func():
		DisplayServer.clipboard_set(URL)
		game.hint(UI.s("Link Saweria disalin.", "Saweria link copied.")))
	p.button(UI.s("Kembali", "Back"), UI.GREY)
	game.show_popup(p)
