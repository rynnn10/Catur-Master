class_name UI
extends RefCounted
# Bahasa, warna, dan pembuat tampilan yang dipakai bersama.

const GOLD := Color("ffd67a")
const BLUE := Color("4f6be8")
const PINK := Color("db2777")
const ORANGE := Color("ea580c")
const GREEN := Color("059669")
const PURPLE := Color("7c3aed")
const SKY := Color("0284c7")
const RED := Color("e11d48")
const GREY := Color("565a78")
const TEAL := Color("0d9488")
const AMBER := Color("d97706")
const TEXT := Color("e8e4f8")

static var english := false
static var click := Callable() # bunyi klik
static var _bold: Font


# ponytail: dua bahasa ditulis berpasangan di tempat pakai; pindah ke berkas terjemahan bila jadi 3+
static func s(indonesia: String, inggris: String) -> String:
	return inggris if english else indonesia


static func bold() -> Font:
	if _bold == null:
		var f := FontVariation.new()
		f.base_font = ThemeDB.fallback_font
		f.variation_embolden = 0.8
		_bold = f
	return _bold


static func icon(name: String) -> Texture2D:
	return load("res://ikon/%s.svg" % name)


static func box(color: Color, radius := 16, border := Color.TRANSPARENT, width := 0, pad := 0) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.set_corner_radius_all(radius)
	b.border_color = border
	b.set_border_width_all(width)
	b.set_content_margin_all(pad)
	b.anti_aliasing = true
	return b


static func label(parent: Node, text: String, size: int, color := Color.WHITE, title := false, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if title:
		l.add_theme_font_override("font", bold())
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
		l.add_theme_constant_override("shadow_offset_y", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if parent:
		parent.add_child(l)
	return l


# Judul bergradasi emas yang berkilau bergerak.
static func shiny(parent: Node, text: String, size: int) -> Label:
	var l := label(parent, text, size, Color.WHITE, true)
	var shader := Shader.new()
	shader.code = """shader_type canvas_item;
varying vec2 at;
void vertex() { at = VERTEX; }
void fragment() {
	float x = fract((at.x + at.y / 3.0) / 220.0 - TIME / 3.2) * 5.0;
	vec3 c[6] = { vec3(1.0, .69, .18), vec3(1.0, .91, .66), vec3(1.0), vec3(1.0, .84, .48), vec3(1.0, .56, .69), vec3(1.0, .69, .18) };
	int i = int(x);
	if (COLOR.r > .5) COLOR.rgb = mix(c[i], c[min(i + 1, 5)], fract(x));
}
"""
	var m := ShaderMaterial.new()
	m.shader = shader
	l.material = m
	return l


static func style_button(b: Button, color: Color) -> void:
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var face := box(color, 14, color.darkened(0.5))
		face.border_width_bottom = 1 if state == "pressed" else 5
		face.content_margin_left = 12
		face.content_margin_right = 12
		face.content_margin_top = 13 if state == "pressed" else 11
		face.content_margin_bottom = 13 if state == "pressed" else 15
		if state == "hover":
			face.bg_color = color.lightened(0.12)
		if state == "focus":
			face = box(Color.TRANSPARENT, 14)
		b.add_theme_stylebox_override(state, face)


static func button(parent: Node, text: String, icon_name: String, color: Color, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	style_button(b, color)
	b.add_theme_font_override("font", bold())
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
	b.add_theme_constant_override("shadow_offset_y", 2)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if icon_name != "":
		b.icon = icon(icon_name)
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", 24)
		b.add_theme_constant_override("h_separation", 12)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(func():
		if click.is_valid():
			click.call()
		action.call())
	if parent:
		parent.add_child(b)
	return b


static func column(parent: Node, gap := 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", gap)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if parent:
		parent.add_child(v)
	return v


static func row(parent: Node, gap := 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", gap)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if parent:
		parent.add_child(h)
	return h


static func panel(parent: Node, style: StyleBox) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", style)
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	if parent:
		parent.add_child(p)
	return p


static func picture(parent: Node, name: String, size: float, tint := Color.WHITE) -> TextureRect:
	var t := TextureRect.new()
	t.texture = icon(name)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(size, size)
	t.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	t.modulate = tint
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if parent:
		parent.add_child(t)
	return t


# Ikon putih di atas lingkaran berbingkai emas.
static func badge(parent: Node, name: String, color: Color, size: float) -> PanelContainer:
	var p := panel(parent, box(color, int(size / 2), GOLD, 2, int(size * 0.18)))
	p.custom_minimum_size = Vector2(size, size)
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture(p, name, size * 0.6)
	return p


# Teks berbutir ("• satu" per baris) dibuat daftar menjorok; huruf awal dikapitalkan.
static func bullets(parent: Node, text: String, size: int) -> void:
	for line in text.split("\n"):
		var item := line.strip_edges().trim_prefix("•").trim_prefix("-").strip_edges()
		if item == "":
			continue
		var parts: PackedStringArray = item.split(", ") if not item.contains("(") and item.split(", ").size() > 2 else PackedStringArray([item])
		for part in parts:
			var h := row(parent, 7)
			var dot := label(h, "•", size, GOLD)
			dot.size_flags_horizontal = Control.SIZE_FILL
			dot.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			dot.autowrap_mode = TextServer.AUTOWRAP_OFF
			label(h, part.left(1).to_upper() + part.substr(1), size, TEXT, false, HORIZONTAL_ALIGNMENT_LEFT)


# Kartu isi: lencana ikon, judul berwarna, lalu teks.
static func section(parent: Node, icon_name: String, heading: String, color: Color, content := "") -> VBoxContainer:
	var p := panel(parent, box(Color(1, 1, 1, 0.13), 16, Color(color, 0.55), 1, 13))
	var v := column(p, 6)
	var h := row(v, 10)
	if icon_name != "":
		badge(h, icon_name, color, 34)
	label(h, heading, 17, color.lightened(0.45), true, HORIZONTAL_ALIGNMENT_LEFT).name = "heading"
	if content.begins_with("•"):
		bullets(v, content, 14)
	elif content != "":
		label(v, content, 14, TEXT, false, HORIZONTAL_ALIGNMENT_LEFT)
	return v


static func pop_in(c: Control, delay := 0.0) -> void:
	c.pivot_offset = c.size / 2
	c.scale = Vector2(0.8, 0.8)
	c.modulate.a = 0.0
	var t := c.create_tween().set_parallel()
	t.tween_property(c, "scale", Vector2.ONE, 0.4).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(c, "modulate:a", 1.0, 0.25).set_delay(delay)


# Panel bisa ditekan: tombol bening di atasnya, mengecil saat disentuh.
static func pressable(p: Control, action: Callable) -> Button:
	var b := Button.new()
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	p.add_child(b)
	var bounce := func(to: float):
		p.pivot_offset = p.size / 2
		p.create_tween().tween_property(p, "scale", Vector2(to, to), 0.1)
	b.button_down.connect(bounce.bind(0.93))
	b.button_up.connect(bounce.bind(1.0))
	b.pressed.connect(func():
		if click.is_valid():
			click.call()
		action.call())
	return b


# "2026-12-05" menjadi "5 Des 2026".
static func date(iso: String) -> String:
	var p := iso.split("-")
	var months := s("Jan Feb Mar Apr Mei Jun Jul Agu Sep Okt Nov Des", "Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec").split(" ")
	if p.size() != 3 or int(p[1]) < 1 or int(p[1]) > 12:
		return iso
	return "%d %s %s" % [int(p[2]), months[int(p[1]) - 1], p[0]]
