class_name GamePopup
extends Control
# Popup bergaya game: lencana, judul berkilau, isi bisa digulir, tombol di bawah.

var body: VBoxContainer
var actions: VBoxContainer
var card: PanelContainer
var scroll: ScrollContainer
var dim := 0.72
var cancelable := true
var instant := false # tampil tanpa animasi (saat tampilan disusun ulang)
var on_close := Callable()
var badge: Control


func _init(title: String, icon_name: String, accent: Color) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.name = "shade"
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.gui_input.connect(func(e):
		if cancelable and e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			close())
	add_child(shade)
	card = UI.panel(self, UI.box(accent.lerp(Color("1b1038"), 0.75), 26, accent.lightened(0.35), 2, 18))
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var v := UI.column(card, 10)
	badge = UI.badge(v, icon_name, accent, 62)
	UI.shiny(v, title, 22)
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = 12
	v.add_child(scroll)
	var pad := MarginContainer.new() # isi tidak tertimpa bilah geser, kiri kanan sama lebar
	pad.add_theme_constant_override("margin_left", 10)
	pad.add_theme_constant_override("margin_right", 10)
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll.add_child(pad)
	body = UI.column(pad, 10)
	actions = UI.column(v, 10)


func _ready() -> void:
	$shade.color = Color(0, 0, 0, dim)
	card.custom_minimum_size.x = get_viewport_rect().size.x * 0.9
	_fit()
	if instant:
		return
	card.modulate.a = 0.0
	await get_tree().process_frame
	await get_tree().process_frame # tata letak harus sudah tetap sebelum dianimasikan
	_animate()


func _process(_delta: float) -> void:
	_fit()
	card.position = ((size - card.size) / 2).floor()


# kartu memantul, lencana berputar, tombol meluncur bergantian
func _animate() -> void:
	card.pivot_offset = card.size / 2
	card.scale = Vector2(0.7, 0.7)
	var t := create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(card, "scale", Vector2.ONE, 0.32)
	t.tween_property(card, "modulate:a", 1.0, 0.2)
	badge.pivot_offset = badge.size / 2
	badge.scale = Vector2.ZERO
	badge.rotation = -PI
	t.tween_property(badge, "scale", Vector2.ONE, 0.5).set_delay(0.12)
	t.tween_property(badge, "rotation", 0.0, 0.5).set_delay(0.12)
	var i := 0
	for b in actions.get_children():
		var x: float = b.position.x
		b.position.x = x + 80
		b.modulate.a = 0.0
		t.tween_property(b, "position:x", x, 0.3).set_delay(0.16 + i * 0.08)
		t.tween_property(b, "modulate:a", 1.0, 0.25).set_delay(0.16 + i * 0.08)
		i += 1


# tinggi isi mengikuti konten, menyusut bila layar penuh
func _fit() -> void:
	var rest := card.get_combined_minimum_size().y - scroll.custom_minimum_size.y
	var want := minf(body.get_parent().get_combined_minimum_size().y, get_viewport_rect().size.y - rest - 40)
	if absf(want - scroll.custom_minimum_size.y) > 0.5:
		scroll.custom_minimum_size.y = want
		card.reset_size()
	elif card.size.y > card.get_combined_minimum_size().y + 1:
		card.reset_size()


func message(text: String) -> GamePopup:
	UI.label(body, text, 16, UI.TEXT)
	return self


# Tombol di bawah popup; popup ditutup lalu aksi dijalankan.
func button(text: String, color: Color, action := Callable()) -> GamePopup:
	UI.button(actions, text, color, func():
		close()
		if action.is_valid():
			action.call())
	return self


# Tombol yang tidak menutup popup.
func add_button(text: String, color: Color, action: Callable) -> Button:
	return UI.button(actions, text, color, action)


func close() -> void:
	if is_queued_for_deletion():
		return
	queue_free()
	if on_close.is_valid():
		on_close.call()
