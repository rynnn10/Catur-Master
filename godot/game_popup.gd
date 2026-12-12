class_name GamePopup
extends Control
# Popup bergaya game: lencana, judul berkilau, isi bisa digulir, tombol di bawah.

var body: VBoxContainer
var actions: VBoxContainer
var card: PanelContainer
var scroll: ScrollContainer
var dim := 0.72
var cancelable := true
var on_close := Callable()


func _init(title: String, icon_name: String, accent: Color) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.name = "shade"
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.gui_input.connect(func(e):
		if cancelable and e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			close())
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	card = UI.panel(center, UI.box(accent.lerp(Color("1b1038"), 0.75), 26, accent.lightened(0.35), 2, 18))
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var v := UI.column(card, 10)
	UI.badge(v, icon_name, accent, 62)
	UI.shiny(v, title, 22)
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = 12
	v.add_child(scroll)
	body = UI.column(scroll, 10)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions = UI.column(v, 10)


func _ready() -> void:
	$shade.color = Color(0, 0, 0, dim)
	card.custom_minimum_size.x = get_viewport_rect().size.x * 0.9
	_fit()
	await get_tree().process_frame
	UI.pop_in(card)


func _process(_delta: float) -> void:
	_fit()


# tinggi isi mengikuti konten, menyusut bila layar penuh
func _fit() -> void:
	var rest := card.get_combined_minimum_size().y - scroll.custom_minimum_size.y
	var want := minf(body.get_combined_minimum_size().y, get_viewport_rect().size.y - rest - 40)
	if absf(want - scroll.custom_minimum_size.y) > 0.5:
		scroll.custom_minimum_size.y = want
		card.reset_size()


func message(text: String) -> GamePopup:
	UI.label(body, text, 16, UI.TEXT)
	return self


# Tombol di bawah popup; popup ditutup lalu aksi dijalankan.
func button(text: String, icon_name: String, color: Color, action := Callable()) -> GamePopup:
	UI.button(actions, text, icon_name, color, func():
		close()
		if action.is_valid():
			action.call())
	return self


# Tombol yang tidak menutup popup.
func add_button(text: String, icon_name: String, color: Color, action: Callable) -> Button:
	return UI.button(actions, text, icon_name, color, action)


func close() -> void:
	if is_queued_for_deletion():
		return
	queue_free()
	if on_close.is_valid():
		on_close.call()
