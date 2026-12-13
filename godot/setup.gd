extends Node
# Sebelum bertanding: pilih karakter (tidak boleh sama), tempat main, lalu undian warna.

const Table := preload("res://table.gd")
const Scenery := preload("res://scenery.gd")

var game # main.gd


static func char_name(i: int) -> String:
	return UI.s(Table.CHAR_NAMES[i][0], Table.CHAR_NAMES[i][1])


func mine() -> int:
	return clampi(int(game.pref("karakter", 0)), 0, Table.CHARS.size() - 1)


# karakter lawan; bila kebetulan sama dengan punyamu, digeser
func rival() -> int:
	var other := clampi(int(game.pref("karakter_lawan", 1)), 0, Table.CHARS.size() - 1)
	return (other + 1) % Table.CHARS.size() if other == mine() else other


# deretan potret; "taken" tidak bisa dipilih
func characters(parent: Node, title: String, current: int, taken: int, color: Color, chosen: Callable) -> void:
	var box := UI.section(parent, "users", title + ": " + char_name(current), color)
	var row := UI.row(box, 4)
	for i in Table.CHARS.size():
		var on := i == current
		var cell := UI.panel(row, UI.box(Color(1, 1, 1, 0.28 if on else 0.08), 12, UI.GOLD, 2 if on else 0, 2))
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var picture := TextureRect.new()
		picture.texture = load("res://models/%s.png" % Table.CHARS[i])
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.custom_minimum_size = Vector2(48, 58)
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(picture)
		if i == taken:
			cell.modulate = Color(1, 1, 1, 0.25)
		else:
			UI.pressable(cell, chosen.bind(i)).mouse_filter = Control.MOUSE_FILTER_PASS


func scenery(parent: Node, again: Callable) -> void:
	var names: Array = Scenery.NAMES.map(func(n): return UI.s(n[0], n[1]))
	game._choices(parent, "globe", UI.s("Tempat main", "Venue"), UI.TEAL, names, game.pref("suasana", 0), 2, func(i):
		game.set_pref("suasana", i)
		game.board.set_scenery(i)
		if again.is_valid():
			again.call())


func open(mode: int, instant := false) -> void:
	var cpu: bool = mode == game.CPU
	var p := GamePopup.new(UI.s("Siapkan Pertandingan", "Match Setup"), "swords", UI.PURPLE)
	p.instant = instant
	p.dim = 0.35
	characters(p.body, UI.s("Kamu", "You") if cpu else UI.s("Pemain 1", "Player 1"), mine(), -1, UI.SKY, func(i):
		if i == rival(): # tukar tempat supaya tetap berbeda
			game.set_pref("karakter_lawan", mine())
		game.set_pref("karakter", i)
		open(mode, true))
	characters(p.body, UI.s("Komputer", "Computer") if cpu else UI.s("Pemain 2", "Player 2"), rival(), mine(), UI.PINK, func(i):
		game.set_pref("karakter_lawan", i)
		open(mode, true))
	game.clock_choices(p.body)
	scenery(p.body, Callable())
	p.button(UI.s("Undi warna & mulai", "Draw colours & start"), UI.GREEN, func():
		var white := randi() % 2 == 0 # pemain 1 dapat putih?
		spin(white, (UI.s("Kamu", "You") if cpu else UI.s("Pemain 1", "Player 1")), func():
			game._set_side(1 if white else -1)
			game.new_game(mode)))
	p.button(UI.s("Batal", "Cancel"), UI.GREY)
	game.show_popup(p)


# roda undian; hasilnya sudah ditentukan, roda hanya memperlihatkannya
func spin(white: bool, who: String, done: Callable) -> void:
	var p := GamePopup.new(UI.s("Undian Warna", "Colour Draw"), "swap", UI.AMBER)
	p.cancelable = false
	var wheel := Widgets.Wheel.new()
	wheel.tick = game.sound.fx.bind("tick")
	p.body.add_child(wheel)
	var result := UI.label(p.body, UI.s("Memutar…", "Spinning…"), 20, UI.GOLD, true)
	game.show_popup(p)
	wheel.spin(white, func():
		result.text = who + UI.s(" main ", " plays ") + (UI.s("PUTIH", "WHITE") if white else UI.s("HITAM", "BLACK")) + "!"
		game.sound.fx("start")
		game.buzz(60)
		await get_tree().create_timer(1.5).timeout
		if is_instance_valid(p) and game.popup == p:
			game.dismiss()
			if done.is_valid():
				done.call())
