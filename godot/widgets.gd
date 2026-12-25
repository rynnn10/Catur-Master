class_name Widgets
extends RefCounted
# Keping bidak, papan hasil makan, dan contoh tema (digambar sendiri).


# Bagian-bagian siluet bidak dalam kotak -1..1 (y ke bawah). 1 pion .. 6 raja.
static func parts(type: int) -> Array:
	var p: Array = [_box(-.62, .62, .62, .86), _box(-.5, .46, .5, .66)]
	match type:
		1:
			p += [_shape([-.4, .5, -.16, -.08, .16, -.08, .4, .5]), _oval(0, -.04, .34, .1), _oval(0, -.4, .29, .29)]
		2: # menghadap kiri
			p += [_shape([.42, .5, -.4, .5, -.38, .22, -.14, -.06, -.2, -.16, -.54, -.04, -.72, -.18, -.68, -.36, -.34, -.62, -.18, -.68, -.14, -.9, .04, -.7, .28, -.62, .48, -.34, .54, -.02, .5, .28])]
		3:
			p += [_shape([-.34, .5, -.15, .1, .15, .1, .34, .5]), _oval(0, .1, .36, .09), _oval(0, -.28, .3, .4), _oval(0, -.76, .11, .11)]
		4:
			p += [_shape([-.36, .5, -.3, -.26, .3, -.26, .36, .5]), _box(-.46, -.46, .46, -.22), _box(-.46, -.72, -.22, -.4), _box(-.12, -.72, .12, -.4), _box(.22, -.72, .46, -.4)]
		5:
			p += [_shape([-.34, .5, -.26, .14, -.58, -.5, -.27, -.16, -.2, -.66, 0, -.2, .2, -.66, .27, -.16, .58, -.5, .26, .14, .34, .5]), _oval(-.6, -.56, .1, .1), _oval(-.21, -.72, .1, .1), _oval(.21, -.72, .1, .1), _oval(.6, -.56, .1, .1)]
		6:
			p += [_shape([-.34, .5, -.2, .08, -.52, -.28, -.3, -.46, 0, -.34, .3, -.46, .52, -.28, .2, .08, .34, .5]), _box(-.07, -.92, .07, -.38), _box(-.22, -.78, .22, -.64)]
	return p


static func _box(l: float, t: float, r: float, b: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(l, t), Vector2(r, t), Vector2(r, b), Vector2(l, b)])


static func _oval(x: float, y: float, rx: float, ry: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 20:
		var a := TAU * i / 20.0
		out.append(Vector2(x + cos(a) * rx, y + sin(a) * ry))
	return out


static func _shape(xy: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, xy.size(), 2):
		out.append(Vector2(xy[i], xy[i + 1]))
	return out


# Bidak putih di keping gelap, bidak hitam di keping terang.
static func coin(on: CanvasItem, type: int, white: bool, at: Vector2, r: float) -> void:
	on.draw_circle(at + Vector2(0, r * .14), r, Color(0, 0, 0, 0.4), true, -1.0, true)
	on.draw_circle(at, r, Color("4a3399") if white else Color("e3c58a"), true, -1.0, true)
	on.draw_circle(at, r * .94, UI.GOLD, false, r * .12, true)
	var shapes := parts(type)
	on.draw_set_transform(at, 0.0, Vector2.ONE * r * .66)
	for part in shapes: # garis tepi dulu; isinya menutupi bagian dalam
		var closed: PackedVector2Array = part.duplicate()
		closed.append(part[0])
		on.draw_polyline(closed, Color("3b2405") if white else Color("ede9fe"), .2)
	for part in shapes:
		var colors := PackedColorArray()
		for v in part:
			var k := clampf((v.y + 1) / 2, 0, 1)
			colors.append(Color.WHITE.lerp(Color("f0c56e"), k) if white else Color("7c69e6").lerp(Color("0e0a22"), k))
		on.draw_polygon(part, colors)
	on.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


class Coin extends Control:
	var type := 1
	var white := true

	func _init(t: int, w: bool, size_px: float) -> void:
		type = t
		white = w
		custom_minimum_size = Vector2(size_px, size_px)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		Widgets.coin(self, type, white, size / 2, minf(size.x, size.y) * .43)


# Hasil makan: satu baris per pemain berisi keping yang direbut, jumlahnya, dan keunggulan poin.
class Captured extends Control:
	var count := [[0, 0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0, 0]]
	var lead := 0
	var times := ["", ""] # sisa waktu putih, hitam; "" = tanpa jam
	var low := [false, false]
	var turn := 0
	var pop_row := -1
	var pop_type := 0
	var pop := 1.0

	func _init() -> void:
		custom_minimum_size.y = 92
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_taken(by_white: Array, by_black: Array, white_lead: int) -> void:
		var next := [by_white, by_black]
		pop_row = -1
		for r in 2:
			for t in range(1, 7):
				if next[r][t] > count[r][t]:
					pop_row = r
					pop_type = t
		count = next
		lead = white_lead
		if pop_row >= 0 and is_inside_tree():
			pop = 0.0
			create_tween().tween_property(self, "pop", 1.0, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		queue_redraw()

	func _process(_delta: float) -> void:
		if pop < 1.0:
			queue_redraw()

	func _write(at: Vector2, text: String, px: int, color: Color, centered := false) -> void:
		var f := UI.bold()
		if centered:
			at.x -= f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x / 2
		draw_string(f, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)

	func _draw() -> void:
		var h := size.y / 2
		for r in 2:
			var top := r * h + 2
			var mid := r * h + h / 2
			draw_style_box(UI.box(Color("b7791f", 0.85) if r == 0 else Color("4c3fb0", 0.85), 18), Rect2(0, top, size.x, h - 4))
			_write(Vector2(12, mid + 5), UI.s("Putih", "White") if r == 0 else UI.s("Hitam", "Black"), 13, Color.WHITE)
			var x := 76.0
			var any := false
			for t in range(5, 0, -1):
				var n: int = count[r][t]
				if n == 0:
					continue
				any = true
				var grow := 1 + (1 - pop) * 1.2 if r == pop_row and t == pop_type else 1.0
				Widgets.coin(self, t, r == 1, Vector2(x, mid), 15 * grow)
				if n > 1:
					draw_circle(Vector2(x + 13, mid + 9), 8, UI.RED, true, -1.0, true)
					_write(Vector2(x + 13, mid + 13), str(n), 11, Color.WHITE, true)
				x += 40
			if not any:
				_write(Vector2(64, mid + 4.5), UI.s("belum ada buruan", "no captures yet"), 12, Color(1, 1, 1, 0.6))
			var points := lead if r == 0 else -lead
			var edge := size.x
			if times[r] != "":
				edge -= 84
				draw_style_box(UI.box(UI.RED if low[r] else Color("140c2e") if turn == r else Color(0, 0, 0, 0.3), 13, UI.GOLD, 2 if turn == r else 0), Rect2(edge + 4, mid - 16, 74, 32))
				_write(Vector2(edge + 41, mid + 7), times[r], 19, Color.WHITE, true)
			if points > 0:
				draw_style_box(UI.box(UI.GOLD, 13), Rect2(edge - 52, mid - 13, 44, 26))
				_write(Vector2(edge - 30, mid + 5), "+%d" % points, 14, Color("3b2405"), true)


# Contoh tema: langit, papan miring kecil, dan cincin emas berdenyut bila terpilih.
class Swatch extends Control:
	var colors: Array
	var title: String
	var chosen := false

	func _init(theme_colors: Array, name_text: String) -> void:
		colors = theme_colors
		title = name_text
		custom_minimum_size.y = 104
		size_flags_horizontal = Control.SIZE_EXPAND_FILL

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var wave := sin(Time.get_ticks_msec() / 1400.0 * TAU)
		var area := Rect2(4, 4, size.x - 8, size.y - 8)
		draw_style_box(UI.box(Color(colors[3]).lerp(Color(colors[4]), 0.5), 16, UI.GOLD if chosen else Color(1, 1, 1, 0.4), int(3.5 + wave) if chosen else 1), area)
		var tilt := Transform2D(0.0, Vector2(size.x / 2, size.y * .42 + (wave * 3 if chosen else 0.0))) * Transform2D(0.0, Vector2(1, .62), 0.0, Vector2.ZERO) * Transform2D(PI / 4, Vector2.ZERO)
		draw_set_transform_matrix(tilt)
		var cell := 13.0
		draw_rect(Rect2(-cell * 2 - 4, -cell * 2 - 4, cell * 4 + 8, cell * 4 + 8), Color(colors[2]))
		for i in 16:
			@warning_ignore("integer_division")
			var y := i / 4
			draw_rect(Rect2((i % 4 - 2) * cell, (y - 2) * cell, cell, cell), Color(colors[(y + i % 4) % 2]))
		draw_set_transform_matrix(Transform2D.IDENTITY)
		var f := UI.bold()
		draw_string(f, Vector2(0, size.y - 14), title, HORIZONTAL_ALIGNMENT_CENTER, size.x, 13, Color.WHITE)


# Judul timbul 3D; huruf A pada CATUR diganti kuda catur.
class Title extends Control:
	const PX := 50
	var t := 0.0

	func _init() -> void:
		custom_minimum_size.y = PX * 2.25
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		t += delta
		queue_redraw()

	func _draw() -> void:
		var f := UI.bold()
		var words := ["C#TUR", "MASTER"]
		var n := 0
		for row in 2:
			var total := 0.0
			for ch in words[row]:
				total += _width(f, ch)
			var x := (size.x - total) / 2
			for ch in words[row]:
				var at := Vector2(x, PX * (0.92 + row * 1.08) + sin(t * 2.2 + n * 0.55) * 2.0)
				if ch == "#":
					_knight(at + Vector2(PX * .4, -PX * .36))
				else:
					draw_string_outline(f, at + Vector2(0, 7), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, PX, 10, Color("1a0f30"))
					for d in range(7, 0, -1): # sisi timbul
						draw_string(f, at + Vector2(0, d), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, PX, Color("5a2d0c"))
					draw_string(f, at, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, PX, Color.WHITE)
				x += _width(f, ch)
				n += 1

	func _width(f: Font, ch: String) -> float:
		return PX * .8 if ch == "#" else f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, PX).x + 2

	func _knight(center: Vector2) -> void:
		var shapes := Widgets.parts(Chess.N)
		for layer in [[7, Color("1a0f30"), 1.14], [4, Color("5a2d0c"), 1.0], [2, Color("5a2d0c"), 1.0], [0, Color.WHITE, 1.0]]:
			for part in shapes:
				var moved := PackedVector2Array()
				for v in part:
					moved.append(center + Vector2(0, layer[0]) + v * layer[2] * PX * .44)
				draw_colored_polygon(moved, layer[1])


# Animasi pembuka: keping kuda jatuh berputar, cincin emas melebar, lalu memudar. Ketuk untuk lewati.
class Intro extends Control:
	var ring := 0.0

	func _init() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func _ready() -> void:
		var view := get_viewport_rect().size
		var coin := Widgets.Coin.new(Chess.N, true, 150)
		add_child(coin)
		coin.size = Vector2(150, 150)
		coin.pivot_offset = coin.size / 2
		var home := (view - coin.size) / 2
		coin.position = Vector2(home.x, -200)
		coin.rotation = -TAU
		var title := UI.shiny(self, "CATUR MASTER", 34)
		title.autowrap_mode = TextServer.AUTOWRAP_OFF
		title.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		title.position = Vector2(0, home.y + 180)
		title.size = Vector2(view.x, 50)
		title.modulate.a = 0.0
		var t := create_tween()
		t.tween_property(coin, "position:y", home.y, 0.6).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		t.parallel().tween_property(coin, "rotation", 0.0, 0.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		t.tween_method(func(v: float):
			ring = v
			queue_redraw(), 0.0, 1.0, 0.45)
		t.parallel().tween_property(title, "modulate:a", 1.0, 0.3)
		t.parallel().tween_property(title, "position:y", home.y + 165, 0.3)
		t.tween_interval(0.35)
		t.tween_property(self, "modulate:a", 0.0, 0.3)
		t.tween_callback(queue_free)

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.086, 0.078, 0.22))
		if ring > 0 and ring < 1:
			for i in 2:
				draw_circle(size / 2, 80 + ring * (150 + i * 60), Color(UI.GOLD, (1 - ring) * (0.8 - i * 0.3)), false, 6 - i * 3, true)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			queue_free()


# Emot buatan sendiri: 0 senyum, 1 tertawa, 2 keren, 3 kaget, 4 sedih, 5 marah.
class Face extends Control:
	var kind := 0

	func _init(k: int, size_px: float) -> void:
		kind = k
		custom_minimum_size = Vector2(size_px, size_px)
		size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := minf(size.x, size.y) * 0.48
		var c := size / 2
		var at := func(x: float, y: float) -> Vector2: return c + Vector2(x, y) * r
		var ink := Color("3b2405")
		var thick := r * 0.11
		draw_circle(c, r, Color("ff7a5c") if kind == 5 else Color("ffd24a"), true, -1.0, true)
		draw_circle(c, r * 0.96, Color("9a5b00"), false, r * 0.08, true)
		for x in [-0.35, 0.35]:
			if kind == 2: # kacamata hitam
				draw_circle(at.call(x, -0.18), r * 0.27, ink, true, -1.0, true)
			elif kind == 1:
				draw_arc(at.call(x, -0.14), r * 0.17, PI, TAU, 10, ink, thick, true)
			else:
				draw_circle(at.call(x, -0.2), r * (0.17 if kind == 3 else 0.12), ink, true, -1.0, true)
		if kind == 2:
			draw_line(at.call(-0.7, -0.24), at.call(0.7, -0.24), ink, thick)
		if kind == 5:
			draw_line(at.call(-0.6, -0.58), at.call(-0.16, -0.38), ink, thick, true)
			draw_line(at.call(0.6, -0.58), at.call(0.16, -0.38), ink, thick, true)
		match kind:
			1:
				var mouth := PackedVector2Array()
				for i in 13:
					var a := PI * i / 12.0
					mouth.append(at.call(cos(a) * 0.55, 0.14 + sin(a) * 0.55))
				draw_colored_polygon(mouth, ink)
			3:
				draw_circle(at.call(0, 0.4), r * 0.22, ink, true, -1.0, true)
			4, 5:
				draw_arc(at.call(0, 0.72), r * 0.34, PI * 1.15, PI * 1.85, 16, ink, thick, true)
			_:
				draw_arc(at.call(0, 0.08), r * 0.52, PI * 0.15, PI * 0.85, 20, ink, thick, true)


# Radar pencari room: cincin, sapuan berputar, titik untuk tiap room yang ditemukan.
class Radar extends Control:
	var scanner: Node
	var t := 0.0

	func _init() -> void:
		custom_minimum_size.y = 190
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		t += delta
		queue_redraw()

	func _draw() -> void:
		var c := size / 2
		var r := minf(size.x, size.y) * 0.48
		draw_circle(c, r, Color(0.01, 0.52, 0.78, 0.18), true, -1.0, true)
		for i in range(1, 4):
			draw_circle(c, r * i / 3.0, Color(0.49, 0.83, 1.0, 0.35), false, 1.5, true)
		for i in 24:
			var a := t * 2.6 - i * 0.045
			draw_line(c, c + Vector2(cos(a), sin(a)) * r, Color(0.49, 0.83, 1.0, 0.5 * (1.0 - i / 24.0)), 3.0, true)
		draw_circle(c, 8, UI.GOLD, true, -1.0, true)
		var found: int = scanner._rooms.size() if scanner else 0
		for i in found:
			var a := 0.8 + i * 2.4
			var at := c + Vector2(cos(a), sin(a)) * r * (0.45 + 0.4 * (i % 2))
			draw_circle(at, 9 + 2 * sin(t * 5), Color("22e06b"), true, -1.0, true)
			draw_circle(at, 13, Color.WHITE, false, 1.5, true)


# Roda undian warna: 8 juring putih-hitam, jarum di atas.
class Wheel extends Control:
	var angle := 0.0:
		set(value):
			var step := int(floorf(value / (TAU / 8)))
			if step != _step:
				_step = step
				if tick.is_valid():
					tick.call()
			angle = value
			queue_redraw()
	var tick := Callable()
	var _step := 0

	func _init() -> void:
		custom_minimum_size.y = 210
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	# berhenti dengan juring warna yang diminta di bawah jarum
	func spin(white: bool, done: Callable) -> void:
		var index := (randi() % 4) * 2 + (0 if white else 1)
		var rest := -(index + 0.5) * TAU / 8 + randf_range(-0.3, 0.3)
		var goal := rest + TAU * (6 + ceilf((angle - rest) / TAU))
		var tween := create_tween()
		tween.tween_property(self, "angle", goal, 3.2).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
		tween.tween_callback(done)

	func _draw() -> void:
		var c := size / 2
		var r := minf(size.x, size.y) * 0.46
		draw_circle(c, r + 9, UI.GOLD, true, -1.0, true)
		for i in 8:
			var from := -PI / 2 + angle + i * TAU / 8
			var points := PackedVector2Array([c])
			for k in 9:
				points.append(c + Vector2.from_angle(from + k * TAU / 64) * r)
			var white := i % 2 == 0
			draw_colored_polygon(points, Color("f4ead0") if white else Color("2b2350"))
			var mid := c + Vector2.from_angle(from + TAU / 16) * r * 0.66
			Widgets.coin(self, 6, white, mid, r * 0.15)
		draw_circle(c, r * 0.2, UI.GOLD, true, -1.0, true)
		draw_circle(c, r * 0.11, Color("6b3f22"), true, -1.0, true)
		draw_colored_polygon(PackedVector2Array([c + Vector2(-13, -r - 17), c + Vector2(13, -r - 17), c + Vector2(0, -r + 14)]), Color("e11d48"))


# Surat terbang dari kiri ke kanan; setelah sampai muncul hati.
class Flight extends Control:
	signal landed
	var heart := false
	var t := 0.0

	func _init(accepted: bool) -> void:
		heart = accepted
		custom_minimum_size.y = 90
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		var before := t
		t += delta / 1.4
		if before < 1.0 and t >= 1.0:
			landed.emit()
		queue_redraw()

	func _at(u: float) -> Vector2:
		return Vector2(lerpf(12, size.x - 12, u), size.y * 0.65 - sin(PI * u) * size.y * 0.5)

	func _draw() -> void:
		for i in 17:
			draw_circle(_at(i / 16.0), 2.2, Color(1, 1, 1, 0.55 if i / 16.0 <= t else 0.18))
		if t < 1.0:
			var at := _at(t * t * (3 - 2 * t))
			draw_set_transform(at, sin(t * 14) * 0.18, Vector2.ONE)
			draw_rect(Rect2(-17, -12, 34, 24), Color("fff7e0"))
			draw_polyline(PackedVector2Array([Vector2(-17, -12), Vector2(0, 3), Vector2(17, -12)]), Color("b7791f"), 2.5, true)
			draw_rect(Rect2(-17, -12, 34, 24), Color("b7791f"), false, 2.0)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			return
		var pulse := 1.0 + 0.12 * sin(t * 9)
		var c := size / 2
		if heart:
			for side in [-1.0, 1.0]:
				draw_circle(c + Vector2(side * 9, -6) * pulse, 11 * pulse, Color("ff5c8a"))
			draw_colored_polygon(PackedVector2Array([c + Vector2(-19.5, -1) * pulse, c + Vector2(19.5, -1) * pulse, c + Vector2(0, 21) * pulse]), Color("ff5c8a"))
		else:
			draw_circle(c, 22 * pulse, Color("10b981"))
			draw_polyline(PackedVector2Array([c + Vector2(-11, 0), c + Vector2(-3, 9), c + Vector2(12, -8)]), Color.WHITE, 5.0, true)
		for i in 8:
			var dir := Vector2.from_angle(i * TAU / 8)
			var far := fmod(t - 1.0, 1.0)
			draw_circle(c + dir * (26 + far * 26), 3.0 * (1.0 - far), UI.GOLD)


# Cadangkan (ke awan) atau pulihkan (ke HP): titik data mengalir, lalu centang atau silang.
class Cloud extends Control:
	var up := true
	var t := 0.0
	var done := -1.0 # >= 0 sejak selesai
	var good := true

	func _init(upload: bool) -> void:
		up = upload
		custom_minimum_size.y = 150
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func finish(ok: bool) -> void:
		good = ok
		done = 0.0

	func _process(delta: float) -> void:
		t += delta
		if done >= 0.0:
			done += delta
		queue_redraw()

	func _draw() -> void:
		var bob := Vector2(0, sin(t * 3) * 3)
		var phone := Vector2(size.x * 0.18, size.y * 0.55)
		var cloud := Vector2(size.x * 0.78, size.y * 0.45) + bob
		draw_rect(Rect2(phone - Vector2(21, 36), Vector2(42, 72)), Color("fff7e0"))
		draw_rect(Rect2(phone - Vector2(16, 29), Vector2(32, 52)), Color("2a2760"))
		draw_circle(phone + Vector2(0, 30), 3.5, Color("2a2760"))
		for part in [[-24.0, 6.0, 18.0], [0.0, -8.0, 26.0], [26.0, 5.0, 19.0], [0.0, 12.0, 17.0]]:
			draw_circle(cloud + Vector2(part[0], part[1]), part[2], Color("8ee3ff"))
		var from := phone + Vector2(28, 0)
		var to := cloud - Vector2(48, 0)
		if not up:
			var swap := from
			from = to
			to = swap
		if done < 0.0:
			for i in 6:
				var u := fmod(t * 0.7 + i / 6.0, 1.0)
				var at := from.lerp(to, u) - Vector2(0, sin(PI * u) * 36)
				draw_circle(at, 3.0 + 3.5 * sin(PI * u), UI.GOLD)
			return
		var pop := minf(1.0, done * 4.0)
		var c := size / 2
		draw_circle(c, 24 * pop, Color("10b981") if good else Color("e11d48"))
		var mark := [[Vector2(-11, 0), Vector2(-3, 9), Vector2(12, -8)]] if good else [[Vector2(-9, -9), Vector2(9, 9)], [Vector2(9, -9), Vector2(-9, 9)]]
		for line in mark:
			draw_polyline(PackedVector2Array(line.map(func(v): return c + v * pop)), Color.WHITE, 5.0, true)
		if good:
			for i in 10:
				var far := fmod(done * 0.9, 1.0)
				draw_circle(c + Vector2.from_angle(i * TAU / 10) * (28 + far * 34), 3.5 * (1.0 - far), UI.GOLD)


# Pratinjau bergerak untuk panduan: papan kecil yang memainkan satu contoh berulang.
# pieces: {"c3": 5} (positif putih); steps: tiap langkah daftar [dari, ke, bidak dimakan di petak lain, jadi]
class Demo extends Control:
	const STEP := 0.8
	var cols := 5
	var rows := 5
	var pieces := {}
	var steps: Array = []
	var dots: Array = []
	var danger := "" # petak raja yang diserang di akhir
	var caption := ""
	var t := 0.0

	func _init(data: Dictionary) -> void:
		cols = data.get("cols", 5)
		rows = data.get("rows", 5)
		pieces = data.pieces
		steps = data.get("steps", [])
		dots = data.get("dots", [])
		danger = data.get("danger", "")
		caption = data.get("caption", "")
		custom_minimum_size = Vector2(cols, rows) * 34 + Vector2(0, 30 if caption != "" else 0)
		size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		t = fmod(t + delta, 1.0 + steps.size() * STEP + 1.6)
		if is_visible_in_tree():
			queue_redraw()

	func _cell(name: String) -> Vector2:
		return Vector2((name.unicode_at(0) - 97 + 0.5) * 34, (rows - int(name.substr(1)) + 0.5) * 34)

	func _draw() -> void:
		for x in cols:
			for y in rows:
				draw_rect(Rect2(x * 34, y * 34, 34, 34), Color("e8d6b0") if (x + y) % 2 == 0 else Color("8a6a48"))
		var now := pieces.duplicate()
		var moving := {} # petak asal -> posisi layar
		var done := int(floorf((t - 1.0) / STEP)) if t > 1.0 else -1
		var part := clampf(((t - 1.0) - done * STEP) / (STEP * 0.8), 0.0, 1.0) if done >= 0 else 0.0
		for i in mini(done + 1, steps.size()):
			for move in steps[i]:
				var type: int = now.get(move[0], 0)
				if i < done or part >= 1.0:
					now.erase(move[0])
					if move.size() > 2 and move[2] != "":
						now.erase(move[2])
					now[move[1]] = (move[3] * signi(type)) if move.size() > 3 else type
				else:
					var u := part * part * (3 - 2 * part)
					moving[move[0]] = _cell(move[0]).lerp(_cell(move[1]), u) + Vector2(0, -sin(PI * u) * 12)
		if danger != "" and done >= steps.size():
			draw_rect(Rect2(_cell(danger) - Vector2(17, 17), Vector2(34, 34)), Color(1, 0.15, 0.15, 0.5 + 0.35 * sin(t * 12)))
		if t < 1.0 + STEP * 0.5:
			for d in dots:
				draw_circle(_cell(d), 7 + sin(t * 8), Color("22e06b", 0.9))
		for key in now:
			if not moving.has(key):
				Widgets.coin(self, absi(now[key]), now[key] > 0, _cell(key), 14)
		for key in moving:
			Widgets.coin(self, absi(now[key]), now[key] > 0, moving[key], 15)
		if caption != "" and done >= steps.size():
			var font := UI.bold()
			var width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
			var at := Vector2((size.x - width) / 2, rows * 34 + 24)
			draw_rect(Rect2(at + Vector2(-10, -20), Vector2(width + 20, 28)), Color(0.1, 0.05, 0.25, 0.9))
			draw_string(font, at, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UI.GOLD)
